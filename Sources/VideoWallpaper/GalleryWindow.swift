import AppKit
import SwiftUI

/// The app's one window: monitors on top, the library and its inspector below.
@MainActor
final class GalleryWindow {
    private let store: GalleryStore
    private let window: NSWindow

    init(store: GalleryStore) {
        self.store = store
        let host = NSHostingController(rootView: GalleryView(store: store))
        // Keeps the window from shrinking below what the view can lay out.
        host.sizingOptions = [.minSize]

        window = NSWindow(contentViewController: host)
        window.title = "Video Wallpaper"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 980, height: 760))
        window.isReleasedWhenClosed = false
        store.window = window

        // Monitors change, and vwall or Login Items may change things while we are in the background.
        for (name, object) in [(NSApplication.didChangeScreenParametersNotification, nil),
                               (NSWindow.didBecomeKeyNotification, window as AnyObject?)] {
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [store] _ in
                MainActor.assumeIsolated { store.refresh() }
            }
        }
        // Its views stay when it closes, so what they were trying on the desktop has to end here.
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [store] _ in
            MainActor.assumeIsolated {
                store.previewsBedtime = false
                store.showsSettings = false
            }
        }
        // A lock screen may have been changed in System Settings meanwhile.
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [store] _ in
            MainActor.assumeIsolated { store.removeUnusedLockVideos() }
        }
    }

    func show() {
        store.refresh()
        store.selectSomething()
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
