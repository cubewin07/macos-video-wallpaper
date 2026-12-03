import AppKit
import WallpaperCore

/// The remembered choices and the player that follows them.
@MainActor
final class AppModel {
    let player = Player()
    let library = Library.standard()
    private let file: URL
    private(set) var settings: AppSettings

    init() {
        file = AppSettings.file(in: library.support)
        settings = AppSettings.load(from: file)
    }

    func start() {
        player.observeSystem()
        applySettings()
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

    private func applySettings() {
        player.videos = settings.videos.mapValues { URL(fileURLWithPath: $0) }
    }
}
