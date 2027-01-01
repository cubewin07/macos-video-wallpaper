import AppKit
import SwiftUI
import WallpaperCore

/// Plays the daily recap (#20): at its time, once the user is there to see it, or when asked.
/// Off, it has no timer. It reads the day only when it plays, so it needs no connection to Pulse.
@MainActor
final class RecapController {
    enum State: Equatable {
        case idle, reading, nothing, failed(String)
    }

    /// Called when `state` changes.
    var onStateChange: (() -> Void)?
    /// Called when today's moment was used, with the day to remember.
    var onPlayed: ((String) -> Void)?
    /// Whether a full-screen app has the main monitor, such as a film or a presentation.
    var isScreenTaken: () -> Bool = { false }
    private(set) var state = State.idle { didSet { if state != oldValue { onStateChange?() } } }

    private static let showTime: TimeInterval = 25
    private var settings = DailyRecap.standard
    private var timer: Timer?
    private var isLocked = false
    private var panel: NSPanel?
    private var closing: Task<Void, Never>?

    init() {
        let center = DistributedNotificationCenter.default()
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isLocked = locked }
            }
        }
    }

    func sync(_ settings: DailyRecap) {
        self.settings = settings
        if settings.isOn, timer == nil {
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            timer.tolerance = 10
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !settings.isOn {
            timer?.invalidate()
            timer = nil
        }
    }

    /// Shows the day so far now, whether or not it is switched on. `otherwise` runs when there is
    /// nothing to show; `state` then says why.
    func play(otherwise: @escaping @MainActor () -> Void = {}) { read(isAsked: true, otherwise: otherwise) }

    /// A due recap waits while nobody is at the Mac, during a focus session and behind full-screen apps.
    private func check() {
        guard settings.isDue(at: .now), !isLocked, state != .reading, panel == nil,
              // Any key, click or movement in the last minute
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 60,
              !isScreenTaken() else { return }
        read(isAsked: false)
    }

    private func read(isAsked: Bool, otherwise: @escaping @MainActor () -> Void = {}) {
        guard state != .reading else { return }
        state = .reading
        let now = Date.now
        // Its own time is always about today; at night the day before is meant.
        let subject = isAsked ? DailyRecap.subject(at: now) : now
        let (day, settings) = (DailyRecap.day(subject), settings)
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<RecapContent?, Error> in
                Result {
                    if !isAsked, DayHistory.focusEnd(on: day, now: now) != nil { return nil }
                    let summary = try DayHistory.summary(of: day)
                    let pulls = settings.countsPullRequests ? DayHistory.pullRequests(on: subject) : nil
                    return RecapContent(summary, pullRequests: pulls, showsProjects: settings.showsProjects)
                }
            }.value
            switch result {
            case .success(nil):
                state = .idle
                return // The focus session ends first; the next check asks again.
            case .success(let content?):
                state = content.isEmpty ? .nothing : .idle
                if content.isEmpty { otherwise() } else { show(content, of: subject) }
            case .failure(let error):
                state = .failed(error.localizedDescription)
                otherwise()
            }
            // A day without a recap is not tried again every minute.
            guard !isAsked else { return }
            // Kept here too: if it cannot be saved, the card must not come back every minute
            self.settings.playedOn = day
            onPlayed?(day)
        }
    }

    // MARK: - The card

    private func show(_ content: RecapContent, of day: Date) {
        guard !Snapshots.isActive, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        close(animated: false)
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let host = ClickThroughHost(rootView: RecapCard(content: content, day: day, isStill: isStill) { [weak self] in
            self?.close(animated: true)
        })
        // Takes clicks but not the keyboard, so typing goes on in the app below.
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = OverlayWindows.level
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true
        panel.title = "Daily recap"
        panel.contentView = host
        let size = host.fittingSize
        panel.setFrame(CGRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        fade(panel, to: 1)
        self.panel = panel
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: content.spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.showTime))
            if !Task.isCancelled { self?.close(animated: true) }
        }
    }

    private func close(animated: Bool) {
        closing?.cancel()
        guard let panel else { return }
        self.panel = nil
        guard animated else { return panel.close() }
        fade(panel, to: 0)
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            panel.close()
        }
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            panel.animator().alphaValue = alpha
        }
    }
}

/// Takes the first click, although the card's window is never the active one.
private final class ClickThroughHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
