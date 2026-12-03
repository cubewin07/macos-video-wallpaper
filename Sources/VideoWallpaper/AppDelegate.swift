import AppKit

/// Menu bar item with pause, preferences and quit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private lazy var preferences = PreferencesWindow(model: model)
    private var statusItem: NSStatusItem?
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
    private var pausedByUser = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildStatusItem()
        model.start()
        // Nothing to show yet, so start at the settings.
        if model.settings.videos.isEmpty { preferences.show() }
        restoreLockScreenVideos()
    }

    /// Opening the app again while it runs shows the preferences.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        preferences.show()
        return false
    }

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "play.rectangle", accessibilityDescription: "Video Wallpaper")
        let menu = NSMenu()
        let settings = NSMenuItem(title: "Preferences…", action: #selector(showPreferences), keyEquivalent: ",")
        let quit = NSMenuItem(title: "Quit Video Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        pauseItem.target = self
        settings.target = self
        for entry in [pauseItem, settings, .separator(), quit] { menu.addItem(entry) }
        item.menu = menu
        statusItem = item
    }

    /// Not visible for a menu bar app, but it gives the preferences window its shortcuts.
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

    @objc private func showPreferences() {
        preferences.show()
    }
}
