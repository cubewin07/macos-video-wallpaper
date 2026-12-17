import AppKit
import SwiftUI
import WallpaperCore

/// Menu bar item with pause, the gallery and quit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private lazy var store = GalleryStore(model: model)
    private lazy var gallery = GalleryWindow(store: store)
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildStatusItem()
        model.start()
        // Nothing added yet, so open the gallery. Later launches, such as at login, stay quiet.
        if model.settings.library.isEmpty && !model.settings.hasDesktopVideo { gallery.show() }
        restoreLockScreenVideos()
    }

    /// Opening the app again while it runs (or clicking its Dock icon) shows the gallery.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        gallery.show()
        return false
    }

    /// A conversion stopped halfway leaves ffmpeg running and its files behind, so ask, then stop it.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.isChangingLockScreen else { return .terminateNow }
        popover.performClose(nil)
        let alert = NSAlert()
        alert.messageText = "Lock screen videos are still being changed."
        alert.informativeText = "Quitting stops a conversion, and that video is not added."
        alert.addButton(withTitle: "Keep Running")
        alert.addButton(withTitle: "Quit Anyway")
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        model.isQuitting = true
        Encode.cancelConversions()
        // The conversion cleans up its files once ffmpeg has stopped.
        model.whenIdle.append { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    /// Left click opens the popover; right click shows a short menu.
    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = MenuBarIcon.image
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item

        let host = NSHostingController(rootView: MenuBarView(store: store) { [weak self] in
            self?.popover.performClose(nil)
            self?.gallery.show()
        })
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            menu.addItem(withTitle: "Open Gallery…", action: #selector(showGallery), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Video Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            store.refresh()
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    /// Hidden while the app stays out of the Dock, but it gives the gallery window its shortcuts.
    private func buildMainMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: "Quit Video Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let top = NSMenuItem()
        top.submenu = menu
        let main = NSMenu()
        main.addItem(top)
        NSApp.mainMenu = main
    }

    /// A catalog refresh may have dropped lock screen videos since the last run. Then copies that
    /// no lock screen uses any more (changed in System Settings meanwhile) are deleted.
    private func restoreLockScreenVideos() {
        let library = model.library
        Task {
            let restoredCount = await Task.detached {
                do {
                    let restored = try library.restore()
                    for video in restored { NSLog("restored lock screen video %@", video.name) }
                    return restored.count
                } catch {
                    NSLog("could not check lock screen videos: %@", "\(error)")
                    return 0
                }
            }.value
            if restoredCount > 0 {
                model.lockScreenRefresher.noteExternalReset()
            }
            store.removeUnusedLockVideos()
        }
    }

    @objc private func showGallery() {
        gallery.show()
    }
}
