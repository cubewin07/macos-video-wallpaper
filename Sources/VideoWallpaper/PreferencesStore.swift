import AppKit
import AVFoundation
import Observation
import ServiceManagement
import UniformTypeIdentifiers
import WallpaperCore

/// What the settings panes show, and what their buttons do.
@MainActor @Observable
final class PreferencesStore {
    struct Display: Identifiable {
        let id: String
        let name: String
        /// In screen coordinates, where y grows upward.
        let frame: CGRect
        let isMain: Bool
        let video: URL?
        let isMissing: Bool
    }

    struct LockVideo: Identifiable {
        let video: Library.Video
        let thumbnail: NSImage?
        var id: String { video.id }
    }

    private(set) var displays: [Display] = []
    var selection: String?
    private(set) var lockVideos: [LockVideo] = []
    private(set) var isCatalogUnreadable = false
    /// Describes the running catalog change. Only one runs at a time.
    private(set) var progress: String?
    private(set) var loginStatus = SMAppService.Status.notRegistered
    let isPackagedApp = Bundle.main.bundleURL.pathExtension == "app"

    @ObservationIgnored private let model: AppModel
    @ObservationIgnored weak var window: NSWindow?

    init(model: AppModel) { self.model = model }

    var selectedDisplay: Display? { displays.first { $0.id == selection } }

    func refresh() {
        displays = NSScreen.screens.compactMap { screen in
            guard let id = screen.displayUUID else { return nil }
            let video = model.settings.videos[id].map { URL(fileURLWithPath: $0) }
            return Display(id: id, name: screen.localizedName, frame: screen.frame,
                           isMain: screen == NSScreen.screens.first, video: video,
                           isMissing: video.map { !FileManager.default.fileExists(atPath: $0.path) } ?? false)
        }
        if selectedDisplay == nil { selection = displays.first?.id }

        do {
            let catalog = model.library.catalog
            lockVideos = try model.library.videos().map {
                LockVideo(video: $0, thumbnail: NSImage(contentsOf: catalog.thumbnail($0.id)))
            }
            isCatalogUnreadable = false
        } catch {
            lockVideos = []
            isCatalogUnreadable = true
        }
        if isPackagedApp { loginStatus = SMAppService.mainApp.status }
    }

    // MARK: - Desktop

    func chooseDesktopVideo(for display: String) {
        pickVideo { [weak self] url in
            Task { @MainActor in
                guard (try? await AVURLAsset(url: url).load(.isPlayable)) == true else {
                    self?.report("\(url.lastPathComponent) cannot be played. Use an MP4 or MOV (H.264 or HEVC).")
                    return
                }
                self?.setDesktopVideo(url, for: display)
            }
        }
    }

    func setDesktopVideo(_ url: URL?, for display: String) {
        do {
            try model.update { $0.videos[display] = url?.path }
        } catch {
            report("The choice could not be saved: \(error.localizedDescription)")
        }
        refresh()
    }

    // MARK: - Lock screen

    func addLockScreenVideo() {
        pickVideo { [weak self] url in
            guard let self else { return }
            let library = model.library
            change("Converting \(url.lastPathComponent)…", subject: url.lastPathComponent) { try library.add(url) }
        }
    }

    func removeLockScreenVideo(_ video: Library.Video) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Remove \"\(video.name)\" from the lock screen videos?"
        alert.informativeText = "If it is selected in System Settings, choose another wallpaper there."
        alert.addButton(withTitle: "Remove").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            let library = model.library
            change("Removing \(video.name)…", subject: video.name) { try library.remove(video.id) }
        }
    }

    func openWallpaperSettings() {
        let link = "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    /// Converting takes a while, so catalog changes run off the main thread.
    private func change<T>(_ description: String, subject: String, _ work: @escaping @Sendable () throws -> T) {
        progress = description
        Task {
            let failure = await Task.detached { () -> String? in
                do {
                    _ = try work()
                    return nil
                } catch {
                    return "\(error)"
                }
            }.value
            progress = nil
            refresh()
            if let failure {
                window?.makeKeyAndOrderFront(nil)
                report("\(subject): \(failure)")
            }
        }
    }

    // MARK: - General

    func setStartAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            report("Start at login could not be changed: \(error.localizedDescription)")
        }
        refresh()
    }

    // MARK: - Panels

    private func pickVideo(_ completion: @escaping @MainActor (URL) -> Void) {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { completion(url) }
        }
    }

    private func report(_ message: String) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.beginSheetModal(for: window)
    }
}
