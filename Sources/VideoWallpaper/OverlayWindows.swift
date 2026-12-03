import AppKit
import QuartzCore

/// One transparent, click-through window per monitor, above app windows (including full-screen
/// apps) and the menu bar, for effects that must stay visible: edge glow, desktop pet.
/// Nothing exists until `show()`, so an unused overlay costs nothing.
@MainActor
final class OverlayWindows {
    /// Level 25: above app windows, the Dock (20) and the menu bar (24); below menus (101),
    /// alerts and the screen saver (1000), so it never hides what the user must answer.
    static let level = NSWindow.Level.statusBar

    /// Called with each monitor's root layer when its window is made or resized, so the owner
    /// can add or lay out sublayers. Layers do not animate on their own; idle overlays do no work.
    var onLayout: ((_ display: String, _ root: CALayer) -> Void)?
    private(set) var isShown = false
    private var windows: [String: NSWindow] = [:]
    private var observer: NSObjectProtocol?

    func root(for display: String) -> CALayer? { windows[display]?.contentView?.layer }

    func show() {
        guard !isShown else { return }
        isShown = true
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.rebuild() } }
        rebuild()
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        windows.values.forEach { $0.close() }
        windows = [:]
    }

    /// Matches the windows to the connected monitors.
    private func rebuild() {
        var seen: Set<String> = []
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID else { continue }
            seen.insert(id)
            let window = windows[id] ?? makeWindow()
            windows[id] = window
            window.setFrame(screen.frame, display: false)
            window.orderFrontRegardless()
            if let root = window.contentView?.layer { onLayout?(id, root) }
        }
        for (id, window) in windows where !seen.contains(id) {
            window.close()
            windows[id] = nil
        }
    }

    private func makeWindow() -> NSWindow {
        // A non-activating panel can join full-screen Spaces and never takes focus.
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = Self.level
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true

        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = .clear
        panel.contentView = view
        return panel
    }
}
