import Foundation
import PulseKit
import WallpaperCore

/// Listens to Pulse for dev weather (#14) and says when the desktop's look has to change.
/// Off, it has no connection; calm, it only has the connection and no timer.
@MainActor
final class DevWeatherController {
    /// Called when `look` or `isConnected` changes.
    var onChange: (() -> Void)?
    private(set) var look = DevWeather.Look.calm
    private(set) var isConnected = false
    var isFocused: Bool { climate.isFocused }

    private var climate = DevClimate()
    /// Plays an example instead of the real events.
    private var preview: DevClimate?
    private var previewEnd: Task<Void, Never>?
    private var listener: Task<Void, Never>?
    private var timer: Timer?

    func sync(isOn: Bool) {
        if isOn && listener == nil { connect() }
        guard !isOn, listener != nil else { return }
        listener?.cancel()
        listener = nil
        isConnected = false
        climate.reset()
        endPreview()
        update()
    }

    private func connect() {
        listener = Task { [weak self] in
            do {
                // Waits for Pulse if it is not running, and reconnects by itself.
                for try await event in Pulse(client: "video-wallpaper/0.1").subscribe(DevClimate.topics) {
                    guard let self, !Task.isCancelled else { return }
                    self.receive(event)
                }
            } catch {
                NSLog("dev weather: Pulse refused the subscription: %@", "\(error)")
            }
        }
    }

    private func receive(_ event: PulseEvent) {
        let wasConnected = isConnected
        switch event.kind {
        case .reset:
            isConnected = false
            climate.reset()
        case .ready:
            isConnected = true
            climate.ready()
        case .event:
            climate.apply(DevEvent(event))
        }
        update(always: isConnected != wasConnected)
    }

    /// The three moods, shown without waiting for them to happen.
    enum Example: CaseIterable { case working, storm, clear }

    func show(_ example: Example) {
        var climate = DevClimate()
        climate.ready()
        let now = Date.now
        let end: DevEvent
        switch example {
        case .working:
            climate.apply(DevEvent("state/dev/agents", at: now, running: 1))
            end = DevEvent("state/dev/agents", at: now + 10)
        case .storm:
            climate.apply(DevEvent("dev/test/fail", at: now))
            end = DevEvent("dev/test/pass", at: now + 10)
        case .clear:
            climate.apply(DevEvent("state/repo/example/example/ci", at: now, status: "pass"))
            end = DevEvent("state/user/focus", at: now + 10, active: true)
        }
        preview = climate
        previewEnd?.cancel()
        previewEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.preview?.apply(end)
            self?.update()
            try? await Task.sleep(for: .seconds(25))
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

    private func update(always: Bool = false) {
        let now = Date.now
        let climate = preview ?? climate
        timer?.invalidate()
        timer = climate.nextLook(after: now).map { wait in
            let timer = Timer(timeInterval: max(wait, 0.05), repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
            RunLoop.main.add(timer, forMode: .common)
            return timer
        }
        let new = climate.look(at: now)
        guard new != look || always else { return }
        look = new
        onChange?()
    }
}
