import AppKit
import SwiftUI
import WallpaperCore

/// Menu bar item with pause, the gallery and quit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSMenuItemValidation {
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
        popover.delegate = self
    }

    /// It opens on its home page next time, and nothing on a page keeps running unseen.
    func popoverDidClose(_ notification: Notification) {
        if store.popoverPage == .evening { store.previewsBedtime = false }
        store.popoverPage = nil
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            let pause = menu.addItem(withTitle: store.isPaused ? "Resume All Monitors" : "Pause All Monitors",
                                     action: #selector(togglePause), keyEquivalent: "")
            pause.target = self
            menu.addItem(withTitle: "Play Daily Recap", action: #selector(playRecap), keyEquivalent: "").target = self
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

    /// Hidden while the app stays out of the Dock, but it gives the gallery window its shortcuts,
    /// and text fields their copy and paste.
    private func buildMainMenu() {
        let main = NSMenu()
        func add(_ title: String, _ build: (NSMenu) -> Void) {
            let menu = NSMenu(title: title)
            build(menu)
            let top = NSMenuItem()
            top.submenu = menu
            main.addItem(top)
        }
        add("Video Wallpaper") { menu in
            menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Hide Video Wallpaper", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Video Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        }
        add("File") { menu in
            menu.addItem(withTitle: "Add Videos…", action: #selector(addVideos), keyEquivalent: "o").target = self
            menu.addItem(withTitle: "New Scene…", action: #selector(newScene), keyEquivalent: "n").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        }
        add("Edit") { menu in
            menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
            menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
            menu.addItem(.separator())
            menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
            menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
            menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
            menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        }
        add("Playback") { menu in
            menu.addItem(withTitle: "Pause All Monitors", action: #selector(togglePause), keyEquivalent: "p").target = self
        }
        add("Window") { menu in
            menu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
            menu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
            NSApp.windowsMenu = menu
        }
        NSApp.mainMenu = main
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(togglePause):
            item.title = store.isPaused ? "Resume All Monitors" : "Pause All Monitors"
            return store.isPaused || store.playingCount > 0
        case #selector(addVideos), #selector(newScene), #selector(showSettings):
            // One sheet at a time
            return store.window?.attachedSheet == nil
        default:
            return true
        }
    }

    @objc private func togglePause() { store.setPaused(!store.isPaused) }

    @objc private func showSettings() {
        gallery.show()
        store.showsSettings = true
    }

    @objc private func addVideos() {
        gallery.show()
        store.addVideos()
    }

    @objc private func newScene() {
        gallery.show()
        store.openStudio()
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

    /// Nothing pops up when there is no day to show, so its page opens to say why.
    @objc private func playRecap() {
        store.playRecap { [weak self] in
            guard let self, let button = self.statusItem?.button, !self.popover.isShown else { return }
            self.store.refresh()
            self.store.popoverPage = .recap
            NSApp.activate()
            self.popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    @objc private func showGallery() {
        gallery.show()
    }
}
