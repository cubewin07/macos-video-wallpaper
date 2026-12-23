import AppKit
import PulseKit
import WallpaperCore

/// Listens to Pulse, the local event bus (https://github.com/cubewin07/pulse), and shows what goes
/// on as a glow along the screen edges (#15). Off, it neither connects nor has windows; calm, it
/// only has the connection.
@MainActor
final class EdgeGlowController {
    /// What the interface says about it.
    enum State: Equatable {
        case waitingForPulse, focusSession, showing(EdgeGlow.Status)
    }

    /// Called when `state` changes.
    var onStateChange: (() -> Void)?
    private(set) var state = State.waitingForPulse {
        didSet { if state != oldValue { onStateChange?() } }
    }

    private let overlays: OverlayWindows
    private var frames: [String: EdgeGlowFrame] = [:]
    private var settings = EdgeGlow.standard
    private var savesPower = false
    private var activity = DevActivity()
    private var isConnected = false
    private var preview: EdgeGlow.Look?
    private var listener: Task<Void, Never>?
    private var previewEnd: Task<Void, Never>?
    private var hiding: Task<Void, Never>?
    /// Fires when a failure has been shown for long enough.
    private var changeTimer: Timer?
    /// macOS does not tell when the user moves on to another monitor.
    private var displayTimer: Timer?

    init(overlays: OverlayWindows) {
        self.overlays = overlays
        overlays.onLayout = { [weak self] display, root in self?.layOut(display, in: root) }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
    }

    func sync(_ settings: EdgeGlow, savesPower: Bool) {
        let resized = settings.thickness != self.settings.thickness
        (self.settings, self.savesPower) = (settings, savesPower)
        if settings.isOn && listener == nil { connect() }
        if !settings.isOn && listener != nil { disconnect() }
        if resized { for id in frames.keys { overlays.root(for: id).map { layOut(id, in: $0) } } }
        update()
    }

    /// Shows a look for a moment, so the user can see it without waiting for it to happen.
    func preview(_ look: EdgeGlow.Look) {
        preview = look
        previewEnd?.cancel()
        previewEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.endPreview() }
        }
        update()
    }

    func endPreview() {
        previewEnd?.cancel()
        guard preview != nil else { return }
        preview = nil
        update()
    }

    // MARK: - Pulse

    private func connect() {
        listener = Task { [weak self] in
            do {
                // Waits for Pulse if it is not running, and reconnects by itself.
                for try await event in Pulse(client: "video-wallpaper/0.1").subscribe(DevActivity.topics) {
                    guard let self, !Task.isCancelled else { return }
                    self.receive(event)
                }
            } catch {
                NSLog("edge glow: Pulse refused the subscription: %@", "\(error)")
            }
        }
    }

    private func disconnect() {
        listener?.cancel()
        listener = nil
        isConnected = false
        activity.reset()
    }

    private func receive(_ event: PulseEvent) {
        switch event.kind {
        case .reset:
            isConnected = false
            activity.reset()
        case .ready:
            isConnected = true
            activity.ready()
        case .event:
            activity.apply(DevEvent(event))
        }
        update()
    }

    // MARK: - Showing

    private func update() {
        let now = Date.now
        let look = preview ?? activity.look(at: now)
        state = !isConnected ? .waitingForPulse : activity.isFocused ? .focusSession : .showing(activity.look(at: now).status)

        changeTimer?.invalidate()
        changeTimer = activity.nextChange(after: now).map { date in
            timer(after: date.timeIntervalSince(now), repeats: false) { $0.update() }
        }
        show(look)
    }

    private func show(_ look: EdgeGlow.Look) {
        // Drawing the interface to files must not put windows on the desktop.
        guard !Snapshots.isActive else { return }
        if look.status == .calm {
            displayTimer?.invalidate()
            displayTimer = nil
            draw(look)
            guard overlays.isShown, hiding == nil else { return }
            hiding = Task { [weak self] in
                try? await Task.sleep(for: .seconds(EdgeGlowFrame.fadeTime + 0.1))
                guard let self, !Task.isCancelled else { return }
                self.hiding = nil
                self.overlays.hide()
                self.frames = [:]
            }
            return
        }
        hiding?.cancel()
        hiding = nil
        overlays.show()
        draw(look)
        if !settings.activeDisplayOnly {
            displayTimer?.invalidate()
            displayTimer = nil
        } else if displayTimer == nil {
            displayTimer = timer(after: 1, repeats: true) { $0.draw($0.shownLook) }
        }
    }

    private var shownLook: EdgeGlow.Look { preview ?? activity.look(at: .now) }

    private func draw(_ look: EdgeGlow.Look) {
        // The screen with the active app's front window
        let active = settings.activeDisplayOnly ? NSScreen.main?.displayUUID : nil
        for (id, frame) in frames {
            frame.show(active == nil || active == id ? look : .calm,
                       isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, savesPower: savesPower)
        }
    }

    /// A monitor's window was made or resized, or the thickness changed.
    private func layOut(_ display: String, in root: CALayer) {
        let known = frames[display]
        let frame = known ?? EdgeGlowFrame()
        frames[display] = frame
        if frame.layer.superlayer !== root { root.addSublayer(frame.layer) }
        frame.layOut(in: root.bounds, thickness: settings.thickness)
        if known == nil, overlays.isShown, hiding == nil { draw(shownLook) }
    }

    private func timer(after interval: TimeInterval, repeats: Bool,
                       _ action: @escaping @MainActor (EdgeGlowController) -> Void) -> Timer {
        let timer = Timer(timeInterval: max(interval, 0.01), repeats: repeats) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        if repeats { timer.tolerance = interval / 4 }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

extension DevEvent {
    init(_ event: PulseEvent) {
        let date = try? Date(event.ts, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        self.init(event.topic, at: date ?? .now, isReplay: event.isReplay, status: event.data["status"]?.stringValue,
                  running: event.data["running"]?.intValue ?? 0, waiting: event.data["waiting"]?.intValue ?? 0,
                  active: event.data["active"]?.boolValue ?? false)
    }
}
