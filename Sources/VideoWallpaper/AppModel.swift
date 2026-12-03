import AppKit
import WallpaperCore

/// The remembered choices and the player that follows them.
@MainActor
final class AppModel {
    let player = Player()
    let library = Library.standard()
    private let file: URL
    private(set) var settings: DesktopSettings

    init() {
        file = DesktopSettings.file(in: library.support)
        settings = DesktopSettings.load(from: file)
    }

    func start() {
        player.observeSystem()
        applySettings()
    }

    func video(for display: String) -> URL? {
        settings.videos[display].map { URL(fileURLWithPath: $0) }
    }

    /// Passing nil clears the monitor, so the system wallpaper shows again.
    func setVideo(_ url: URL?, for display: String) throws {
        var changed = settings
        changed.videos[display] = url?.path
        try changed.save(to: file)
        settings = changed
        applySettings()
    }

    private func applySettings() {
        player.videos = settings.videos.mapValues { URL(fileURLWithPath: $0) }
    }
}
