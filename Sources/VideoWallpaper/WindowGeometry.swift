import AppKit
import WallpaperCore

/// Knows where windows are and which one is focused, by reading the window list on a timer.
/// Needs no Screen Recording permission: it never reads window titles or contents.
@MainActor
final class WindowGeometry {
    private(set) var snapshot = WindowSnapshot(windows: [])
    /// Incremented on Space changes and fresh starts so callers don't treat Space switches
    /// or unlock transitions as windows being closed.
    private(set) var spaceGeneration = 0
    private var frontmostPID: pid_t?
    /// Called when any window moved, opened or closed since the last read, or the active app changed.
    var onChange: (() -> Void)?
    /// Seconds between reads. Lower it while something needs quicker answers.
    var interval: TimeInterval = 1 {
        didSet { if timer != nil, interval != oldValue { start() } }
    }
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    var isRunning: Bool { timer != nil }

    func start() {
        let startingFresh = timer == nil
        timer?.invalidate()
        if startingFresh { spaceGeneration += 1 }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.read() }
        }
        timer.tolerance = interval / 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        if observers.isEmpty {
            let center = NSWorkspace.shared.notificationCenter
            let names: [Notification.Name] = [
                NSWorkspace.didActivateApplicationNotification,
                NSWorkspace.didHideApplicationNotification,
                NSWorkspace.didUnhideApplicationNotification,
                NSWorkspace.activeSpaceDidChangeNotification,
            ]
            observers = names.map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        if name == NSWorkspace.activeSpaceDidChangeNotification {
                            self?.spaceGeneration += 1
                        }
                        self?.read()
                    }
                }
            }
        }
        read()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach { center.removeObserver($0) }
        observers = []
    }

    func read() {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        let now = WindowSnapshot(windowList: list as? [[String: Any]] ?? [])
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard now != snapshot || pid != frontmostPID else { return }
        snapshot = now
        frontmostPID = pid
        onChange?()
    }

    /// Display UUIDs whose whole screen is hidden by other apps' windows, as with a full-screen app.
    func coveredDisplays() -> Set<String> {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return Set(NSScreen.screens.compactMap { screen in
            guard let id = screen.displayUUID, let number = screen.displayID,
                  snapshot.isCovered(CGDisplayBounds(number), ignoring: ownPID) else { return nil }
            return id
        })
    }

    /// The active app's front window.
    var focusedWindow: WindowInfo? {
        NSWorkspace.shared.frontmostApplication.flatMap { snapshot.frontWindow(of: $0.processIdentifier) }
    }

    /// `point` in global display coordinates (top-left origin), as `CGEvent.location` gives.
    func isBareDesktop(_ point: CGPoint) -> Bool { snapshot.isBareDesktop(point) }
}
