import AppKit
import WallpaperCore

/// Knows where windows are and which one is focused, by reading the window list on a timer.
/// Needs no Screen Recording permission: it never reads window titles or contents.
@MainActor
final class WindowGeometry {
    private(set) var snapshot = WindowSnapshot(windows: [])
    /// Called when any window moved, opened or closed since the last read.
    var onChange: (() -> Void)?
    /// Seconds between reads. Lower it while something needs quicker answers.
    var interval: TimeInterval = 1 {
        didSet { if timer != nil { start() } }
    }
    private var timer: Timer?

    var isRunning: Bool { timer != nil }

    func start() {
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.read() }
        }
        timer.tolerance = interval / 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        read()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func read() {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        let now = WindowSnapshot(windowList: list as? [[String: Any]] ?? [])
        guard now != snapshot else { return }
        snapshot = now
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
