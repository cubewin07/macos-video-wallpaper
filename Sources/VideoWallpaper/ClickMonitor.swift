import AppKit
import WallpaperCore

/// Listens for left mouse clicks anywhere on the screen and fires when the click hits the bare
/// desktop (no window, menu bar, Dock, or popover under the cursor).
@MainActor
final class ClickMonitor {
    var onBareDesktopClick: ((_ quartzPoint: CGPoint, _ displayID: String) -> Void)?
    nonisolated(unsafe) private var monitor: Any?

    var isRunning: Bool { monitor != nil }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleClick() }
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    private func handleClick() {
        let appKitPoint = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(appKitPoint) }),
              screen.visibleFrame.contains(appKitPoint),
              let displayNumber = screen.displayID,
              let displayID = screen.displayUUID else { return }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let quartzPoint = InteractiveWallpaper.quartzPoint(fromAppKit: appKitPoint, primaryHeight: primaryHeight)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let displayBounds = CGDisplayBounds(displayNumber)
        guard WindowSnapshot(windowList: list).isDesktopClick(quartzPoint, on: displayBounds) else { return }
        onBareDesktopClick?(quartzPoint, displayID)
    }
}
