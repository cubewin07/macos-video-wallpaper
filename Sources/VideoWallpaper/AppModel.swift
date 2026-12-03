import AppKit
import WallpaperCore

/// The remembered choices and the player that follows them.
@MainActor
final class AppModel {
    let player = Player()
    let library = Library.standard()
    private let file: URL
    private(set) var settings: AppSettings
    /// True while a lock screen video is being added or removed. Quitting waits for it.
    var isChangingLockScreen = false {
        didSet {
            guard !isChangingLockScreen else { return }
            let waiting = whenIdle
            whenIdle = []
            waiting.forEach { $0() }
        }
    }
    var whenIdle: [@MainActor () -> Void] = []
    /// Set once the user chose to quit during a change, so its cancellation is not shown as an error.
    var isQuitting = false

    init() {
        file = AppSettings.file(in: library.support)
        settings = AppSettings.load(from: file)
    }

    func start() {
        player.observeSystem()
        applySettings()
        applyDockPolicy()
    }

    func applyDockPolicy() {
        NSApp.setActivationPolicy(settings.showsInDock ? .regular : .accessory)
    }

    /// Saves the change before it takes effect.
    func update(_ change: (inout AppSettings) -> Void) throws {
        var changed = settings
        change(&changed)
        try changed.save(to: file)
        let desktopsChanged = changed.videos != settings.videos
        settings = changed
        if desktopsChanged { applySettings() }
    }

    /// Picks up video files that were missing and are back.
    func refreshPlayer() { applySettings() }

    private func applySettings() {
        player.videos = settings.videos.mapValues { URL(fileURLWithPath: $0) }
    }
}
