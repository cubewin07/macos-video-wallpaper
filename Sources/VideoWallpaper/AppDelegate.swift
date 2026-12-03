import AppKit
import WallpaperCore

/// Menu bar item with pause, the gallery and quit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private lazy var gallery = GalleryWindow(model: model)
    private var statusItem: NSStatusItem?
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
    private var pausedByUser = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildStatusItem()
        model.start()
        // Nothing added yet, so open the gallery. Later launches, such as at login, stay quiet.
        if model.settings.library.isEmpty && model.settings.videos.isEmpty { gallery.show() }
        restoreLockScreenVideos()
    }

    /// Opening the app again while it runs shows the gallery.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        gallery.show()
        return false
    }

    /// A conversion stopped halfway leaves ffmpeg running and its files behind, so ask, then stop it.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.isChangingLockScreen else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Lock screen videos are still being changed."
        alert.informativeText = "Quitting stops a conversion, and that video is not added."
        alert.addButton(withTitle: "Keep Running")
        alert.addButton(withTitle: "Quit Anyway")
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        Encode.cancelConversions()
        // The conversion cleans up its files once ffmpeg has stopped.
        model.whenIdle.append { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "play.rectangle", accessibilityDescription: "Video Wallpaper")
        let menu = NSMenu()
        let settings = NSMenuItem(title: "Open Video Wallpaper…", action: #selector(showGallery), keyEquivalent: ",")
        let quit = NSMenuItem(title: "Quit Video Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        pauseItem.target = self
        settings.target = self
        for entry in [pauseItem, settings, .separator(), quit] { menu.addItem(entry) }
        item.menu = menu
        statusItem = item
    }

    /// Not visible for a menu bar app, but it gives the gallery window its shortcuts.
    private func buildMainMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let top = NSMenuItem()
        top.submenu = menu
        let main = NSMenu()
        main.addItem(top)
        NSApp.mainMenu = main
    }

    /// A catalog refresh may have dropped lock screen videos since the last run.
    private func restoreLockScreenVideos() {
        let library = model.library
        Task.detached {
            do {
                for video in try library.restore() { NSLog("restored lock screen video %@", video.name) }
            } catch {
                NSLog("could not check lock screen videos: %@", "\(error)")
            }
        }
    }

    @objc private func togglePause() {
        pausedByUser.toggle()
        pauseItem.title = pausedByUser ? "Resume" : "Pause"
        model.player.set("user", paused: pausedByUser)
    }

    @objc private func showGallery() {
        gallery.show()
    }
}
