import AppKit
import SwiftUI

/// A standard macOS settings window with a toolbar tab per area.
@MainActor
final class PreferencesWindow {
    private let store: PreferencesStore
    private let window: NSWindow

    init(model: AppModel) {
        store = PreferencesStore(model: model)
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar

        func addTab(_ title: String, _ symbol: String, _ view: some View) {
            let size = PreferencesWindow.paneSize
            let host = NSHostingController(rootView: view.frame(width: size.width, height: size.height))
            host.title = title
            host.sizingOptions = []
            host.preferredContentSize = size
            let item = NSTabViewItem(viewController: host)
            item.label = title
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        addTab("Desktop", "display.2", DesktopPane(store: store))
        addTab("Lock Screen", "lock.display", LockScreenPane(store: store))
        addTab("General", "gearshape", GeneralPane(store: store))

        window = NSWindow(contentViewController: tabs)
        window.setContentSize(PreferencesWindow.paneSize)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        store.window = window

        // Monitors change, and vwall or Login Items may change things while we are in the background.
        for (name, object) in [(NSApplication.didChangeScreenParametersNotification, nil),
                               (NSWindow.didBecomeKeyNotification, window as AnyObject?)] {
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [store] _ in
                MainActor.assumeIsolated { store.refresh() }
            }
        }
    }

    private static let paneSize = CGSize(width: 640, height: 440)

    func show() {
        store.refresh()
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
