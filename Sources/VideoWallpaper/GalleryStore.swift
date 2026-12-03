import AppKit
import AVFoundation
import Observation
import ServiceManagement
import UniformTypeIdentifiers
import WallpaperCore

/// What the gallery window and the menu bar popover show, and what their buttons do.
@MainActor @Observable
final class GalleryStore {
    struct Display: Identifiable {
        let id: String
        let name: String
        /// In screen coordinates, where y grows upward.
        let frame: CGRect
        let isMain: Bool
        let video: URL?
        let isMissing: Bool
        /// 1, 2, … from left to right (top first when stacked), shown on the monitor and on video badges.
        var number = 0
    }

    private(set) var displays: [Display] = []
    /// The monitor that "Set on …" applies to.
    var targetID: String?
    private(set) var items: [GalleryItem] = []
    var selectedID: String?
    private(set) var isCatalogUnreadable = false
    /// What each monitor has selected in Wallpaper Settings. Nil if that could not be read.
    private(set) var lockChoices: LockScreenChoices?
    /// Names of every aerial in the catalog, including ones this app did not add.
    private(set) var aerialNames: [String: String] = [:]
    /// Describes the running catalog change. Only one runs at a time.
    private(set) var progress: String?
    private(set) var loginStatus = SMAppService.Status.notRegistered
    private(set) var isPaused = false
    private(set) var pausedDisplays: Set<String> = []
    private(set) var showsInDock = false
    let isPackagedApp = Bundle.main.bundleURL.pathExtension == "app"

    @ObservationIgnored private let model: AppModel
    @ObservationIgnored weak var window: NSWindow?

    init(model: AppModel) { self.model = model }

    var target: Display? { displays.first { $0.id == targetID } }
    var selected: GalleryItem? { items.first { $0.id == selectedID } }

    func refresh() {
        displays = NSScreen.screens.compactMap { screen in
            guard let id = screen.displayUUID else { return nil }
            let video = model.settings.videos[id].map { URL(fileURLWithPath: $0) }
            return Display(id: id, name: screen.localizedName, frame: screen.frame,
                           isMain: screen == NSScreen.screens.first, video: video,
                           isMissing: video.map { !FileManager.default.fileExists(atPath: $0.path) } ?? false)
        }
        let order = displays.sorted { ($0.frame.minX, -$0.frame.minY) < ($1.frame.minX, -$1.frame.minY) }.map(\.id)
        for index in displays.indices { displays[index].number = (order.firstIndex(of: displays[index].id) ?? index) + 1 }
        if target == nil { targetID = displays.first?.id }

        var lockVideos: [Library.Video] = []
        do {
            lockVideos = try model.library.videos()
            isCatalogUnreadable = false
        } catch {
            isCatalogUnreadable = true
        }
        let connected = displays.map(\.id)
        let store = LockScreenChoices.store(besideAerials: model.library.catalog.root)
        let main = NSScreen.screens.first?.displayUUID ?? ""
        CFPreferencesAppSynchronize("com.apple.spaces" as CFString)
        let spaces = LockScreenChoices.spaces(
            configuration: CFPreferencesCopyAppValue("SpacesDisplayConfiguration" as CFString, "com.apple.spaces" as CFString),
            main: main, displays: connected)
        lockChoices = (try? Data(contentsOf: store)).flatMap {
            LockScreenChoices(plist: $0, displays: connected, spacesByDisplay: spaces)
        }
        aerialNames = (try? model.library.catalog.names()) ?? [:]
        items = model.settings.gallery(lockVideos: lockVideos)
        if selected == nil { selectedID = nil }
        if isPackagedApp { loginStatus = SMAppService.mainApp.status }
        isPaused = model.player.isPausedByUser
        pausedDisplays = model.player.pausedDisplays
        showsInDock = model.settings.showsInDock
        model.refreshPlayer()
    }

    /// Videos the user can put on a desktop: their own files that are still there.
    var desktopVideos: [GalleryItem] { items.filter { $0.path != nil && !isMissing($0) } }
    var lockVideos: [GalleryItem] { items.filter { $0.lockID != nil } }

    // MARK: - Playback

    func setPaused(_ paused: Bool) {
        model.player.set("user", paused: paused)
        refresh()
    }

    func setPaused(_ paused: Bool, display: String) {
        if paused { model.player.pausedDisplays.insert(display) } else { model.player.pausedDisplays.remove(display) }
        refresh()
    }

    func lockThumbnail(_ id: String) -> URL {
        model.library.catalog.thumbnail(id)
    }

    func isMissing(_ item: GalleryItem) -> Bool {
        item.path.map { !FileManager.default.fileExists(atPath: $0) } ?? false
    }

    // MARK: - Gallery

    func addVideos() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            let urls = panel.urls
            Task { @MainActor in await self?.add(urls) }
        }
    }

    private func add(_ urls: [URL]) async {
        var playable: [String] = []
        var rejected: [String] = []
        for url in urls {
            if (try? await AVURLAsset(url: url).load(.isPlayable)) == true {
                playable.append(url.path)
            } else {
                rejected.append(url.lastPathComponent)
            }
        }
        save { settings in playable.forEach { settings.addToLibrary($0) } }
        if let last = playable.last { selectedID = last }
        if !rejected.isEmpty {
            report("Could not add \(rejected.joined(separator: ", ")). Use an MP4 or MOV (H.264 or HEVC).")
        }
    }

    func remove(_ item: GalleryItem) {
        // The video being converted must not disappear under the conversion.
        guard progress == nil else { return }
        guard let path = item.path else { return removeFromLockScreen(item) }
        var detail = "The file itself is not deleted."
        if !item.displays.isEmpty {
            let names = displays.filter { item.displays.contains($0.id) }.map(\.name)
            detail += names.isEmpty ? " It also stops playing on a disconnected monitor."
                : " It also stops playing on \(ListFormatter.localizedString(byJoining: names))."
        }
        if item.lockID != nil { detail += " It is also removed from the lock screen videos." }
        confirm("Remove \"\(item.name)\" from My Videos?", detail) { [weak self] in
            guard let self else { return }
            guard let lockID = item.lockID else { return save { $0.forget(path) } }
            let library = model.library
            change("Removing \(item.name)…", subject: item.name, { try library.remove(lockID).video.id }) { _ in
                self.save { $0.forget(path) }
            }
        }
    }

    // MARK: - Desktop

    func setOnDesktop(_ item: GalleryItem, display: String) {
        guard let path = item.path, !isMissing(item) else { return }
        save { settings in
            settings.addToLibrary(path)
            settings.videos[display] = path
        }
    }

    func clearDesktop(_ display: String) {
        save { settings in
            if let path = settings.videos[display] { settings.addToLibrary(path) }
            settings.videos[display] = nil
        }
    }

    // MARK: - Lock screen

    /// Monitors whose lock screen shows this video, and whether each does so on every Space.
    func lockUse(_ id: String) -> [(display: Display, everySpace: Bool)] {
        guard let lockChoices else { return [] }
        return displays.sorted { $0.number < $1.number }.filter { lockChoices.assets(on: $0.id).contains(id) }
            .map { ($0, lockChoices.isOnEverySpace(id, display: $0.id)) }
    }

    /// "monitor 1" or "monitor 1 (some Spaces)" for each monitor showing the video; nil if none does.
    func lockPlaces(_ id: String) -> String? {
        let places = lockUse(id).map { use in
            let name = "monitor \(use.display.number)"
            return use.everySpace ? name : "\(name) (some Spaces)"
        }
        return places.isEmpty ? nil : places.joined(separator: ", ")
    }

    /// One line per monitor: what its lock screen shows now.
    var lockSummary: [(id: String, monitor: String, video: String)] {
        guard let lockChoices else { return [] }
        let ours = Set(lockVideos.compactMap(\.lockID))
        return displays.sorted { $0.number < $1.number }.map { display in
            let names = lockChoices.assets(on: display.id).map { asset in
                let name = aerialNames[asset] ?? "Another wallpaper"
                return ours.contains(asset) || aerialNames[asset] == nil ? name : "\(name) (not from this app)"
            }.sorted()
            let text = names.count > 1 ? "Differs by Space: " + names.joined(separator: ", ") : names.first ?? "Unknown"
            return (display.id, "Monitor \(display.number)", text)
        }
    }

    func addToLockScreen(_ item: GalleryItem) {
        guard let path = item.path, progress == nil else { return }
        let library = model.library
        let base = item.name
        change("Converting \(base) for the lock screen…", subject: base, {
            // Two files can share a name; the catalog needs them apart.
            let taken = Set(try library.videos().map(\.name))
            var name = base
            var number = 2
            while taken.contains(name) {
                name = "\(base) \(number)"
                number += 1
            }
            return try library.add(URL(fileURLWithPath: path), name: name).video.id
        }) { [weak self] id in
            self?.save { settings in
                settings.addToLibrary(path)
                settings.lockScreen[path] = id
            }
        }
    }

    func removeFromLockScreen(_ item: GalleryItem) {
        guard let lockID = item.lockID, progress == nil else { return }
        let inUse = lockPlaces(lockID).map { "It is the lock screen on \($0) now, so choose another wallpaper there afterwards. " }
        confirm("Remove \"\(item.name)\" from the lock screen list?",
                (inUse ?? "") + "This deletes the converted copy. Your video file and desktop choices are kept.") { [weak self] in
            guard let self else { return }
            let library = model.library
            change("Removing \(item.name)…", subject: item.name, { try library.remove(lockID).video.id }) { _ in
                self.save { $0.lockScreen = $0.lockScreen.filter { $0.value != lockID } }
            }
        }
    }

    func openWallpaperSettings() {
        let link = "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    /// Converting takes a while, so catalog changes run off the main thread.
    private func change<T: Sendable>(_ description: String, subject: String,
                                     _ work: @escaping @Sendable () throws -> T,
                                     then: @escaping @MainActor (T) -> Void) {
        // Callers check too, but a confirmation sheet can outlive that check.
        guard progress == nil, !model.isChangingLockScreen else { return }
        progress = description
        model.isChangingLockScreen = true
        Task {
            let result = await Task.detached { Result { try work() } }.value
            progress = nil
            defer { model.isChangingLockScreen = false }
            switch result {
            case .success(let value):
                then(value)
                refresh()
            case .failure(let error):
                refresh()
                // Quitting cancelled it on purpose; do not bring the window up as the app quits.
                guard !model.isQuitting else { return }
                window?.makeKeyAndOrderFront(nil)
                report("\(subject): \(error)")
            }
        }
    }

    // MARK: - General

    func setShowsInDock(_ shows: Bool) {
        save { $0.showsInDock = shows }
        model.applyDockPolicy()
    }

    /// Settings, kept copies of lock screen videos and catalog backups.
    func openDataFolder() {
        let folder = model.library.support
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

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

    // MARK: - Helpers

    private func save(_ change: (inout AppSettings) -> Void) {
        do {
            try model.update(change)
        } catch {
            report("The change could not be saved: \(error.localizedDescription)")
        }
        refresh()
    }

    private func confirm(_ message: String, _ detail: String, then: @escaping @MainActor () -> Void) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: "Remove").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn { then() }
        }
    }

    private func report(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        // From the menu bar popover the window may be closed.
        guard let window, window.isVisible else {
            NSApp.activate()
            alert.runModal()
            return
        }
        alert.beginSheetModal(for: window)
    }
}
