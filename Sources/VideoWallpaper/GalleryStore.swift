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
        /// 1, 2, … from left to right (top first when stacked), the order monitors are listed in.
        var number = 0
    }

    private(set) var displays: [Display] = []
    /// The monitor that "Set on …" applies to.
    var targetID: String? { didSet { if targetID != oldValue { lockPreviewID = nil } } }
    private(set) var items: [GalleryItem] = []
    var selectedID: String?
    private(set) var isCatalogUnreadable = false
    /// What each monitor has selected in Wallpaper Settings. Nil if that could not be read.
    private(set) var lockChoices: LockScreenChoices?
    /// Which Spaces belong to which monitor, from the Spaces preferences.
    @ObservationIgnored private var spacesByDisplay: [String: [String]]?
    /// Names of every aerial in the catalog, including ones this app did not add.
    private(set) var aerialNames: [String: String] = [:]
    /// Describes the running catalog change. Only one runs at a time.
    private(set) var progress: String?
    private(set) var loginStatus = SMAppService.Status.notRegistered
    private(set) var isPaused = false
    private(set) var pausedDisplays: Set<String> = []
    private(set) var showsInDock = false
    private(set) var pausesOnBattery = true
    private(set) var pausesWhenHot = true
    /// Battery or heat pausing playback right now.
    private(set) var powerPauses: Set<PowerPause> = []
    private(set) var pausesWhenCovered = true
    /// Dev status along the screen edges (#15), and what it shows now.
    private(set) var edgeGlow = EdgeGlow.standard
    private(set) var edgeGlowState = EdgeGlowController.State.waitingForPulse
    /// The desktop reacts to the user's projects (#14), and how it stands.
    private(set) var devWeather = DevWeather.standard
    private(set) var devWeatherStatus = ""
    /// Dev weather changes the desktop right now, rather than waiting for something to happen.
    private(set) var showsDevWeather = false
    /// Scenes follow the sun and the rain (#10), and what they follow now.
    private(set) var dayScenes = DayScenes.standard
    private(set) var dayScenesStatus = ""
    /// The card at the end of the day (#20), and how reading the day went.
    private(set) var recap = DailyRecap.standard
    private(set) var recapState = RecapController.State.idle
    /// Warm and dim through the evening (#11), and what it is doing now.
    private(set) var evening = EveningLighting.standard
    private(set) var clock = SceneClock.state(atMinute: 0, lighting: .standard)
    /// Window-aware blur, dim and reveal (#12).
    private(set) var windowAwareness = WindowAwareness.standard
    private(set) var interactive = InteractiveWallpaper.standard
    private(set) var toys = DeskToys.standard
    private(set) var weather = DeskWeather.standard
    private(set) var powerConditions = PowerConditions(onBattery: false, thermalState: .nominal)
    /// Monitors paused because windows hide them.
    private(set) var coveredDisplays: Set<String> = []
    /// The video spread across monitors, if it shows on any now.
    private(set) var panorama: URL?
    var isSpanning: Bool { panorama != nil }
    /// Connected monitors the panorama covers, left to right as listed.
    private(set) var spannedIDs: [String] = []
    /// Short names from the arrangement: Left, Right, Top, Bottom.
    private(set) var labels: [String: String] = [:]
    /// Picture sizes of the user's videos, read in the background.
    private(set) var videoSizes: [String: CGSize] = [:]
    @ObservationIgnored private var sizesLoading: Set<String> = []
    let isPackagedApp = Bundle.main.bundleURL.pathExtension == "app"

    @ObservationIgnored private let model: AppModel
    @ObservationIgnored weak var window: NSWindow?

    init(model: AppModel) {
        self.model = model
        model.onPlaybackChange = { [weak self] in self?.refresh() }
        model.edgeGlow.onStateChange = { [weak self] in
            guard let self else { return }
            self.edgeGlowState = self.model.edgeGlow.state
        }
        model.onDevWeatherChange = { [weak self] in self?.readDevWeather() }
        model.recap.onStateChange = { [weak self] in
            guard let self else { return }
            self.recapState = self.model.recap.state
        }
    }

    var target: Display? { displays.first { $0.id == targetID } }
    var selected: GalleryItem? { items.first { $0.id == selectedID } }

    /// Which picture of the monitors the gallery shows and sets.
    enum Side { case desktop, lockScreen }
    var side = Side.desktop { didSet { if side != oldValue { lockPreviewID = nil } } }
    /// The gallery's settings popover, also opened by the Settings… menu item.
    var showsSettings = false
    /// The page open in the menu bar popover; nil is its home page.
    var popoverPage: MenuBarView.Page?

    /// Selects a video. In the Lock Screen view that also tries it on the selected monitor,
    /// which changes nothing until it is set.
    func select(_ item: GalleryItem) {
        selectedID = item.id
        guard side == .lockScreen, let target else { return }
        lockPreviewID = canPreviewOnLockScreen(item, on: target) ? item.id : nil
    }

    /// The inspector starts with what the selected monitor plays, not empty.
    func selectSomething() {
        guard selected == nil else { return }
        selectedID = (items.first { $0.displays.contains(targetID ?? "") } ?? items.first)?.id
    }

    /// Double-click or Return: puts the video on the selected monitor, or across the spanned ones.
    func place(_ item: GalleryItem) {
        guard side == .desktop else { return select(item) }
        guard item.path != nil, !isMissing(item) else { return NSSound.beep() }
        if targetIsSpanned { span(item) } else if let targetID { setOnDesktop(item, display: targetID) }
    }

    /// The selected monitor shows its part of the panorama, not a video of its own.
    var targetIsSpanned: Bool { spannedIDs.contains(targetID ?? "") }

    /// The one name used for a monitor everywhere: where it stands, or its own name when alone.
    func title(_ display: Display) -> String {
        displays.count > 1 ? labels[display.id] ?? display.name : display.name
    }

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
        spacesByDisplay = LockScreenChoices.spaces(
            configuration: CFPreferencesCopyAppValue("SpacesDisplayConfiguration" as CFString, "com.apple.spaces" as CFString),
            main: main, displays: connected)
        lockChoices = (try? Data(contentsOf: store)).flatMap {
            LockScreenChoices(plist: $0, displays: connected, spacesByDisplay: spacesByDisplay)
        }
        aerialNames = (try? model.library.catalog.names()) ?? [:]
        // As the player does: a panorama whose file is gone gives way to each monitor's own video
        var shown = model.settings
        if let path = shown.panorama, WallpaperScene.Playback.video(URL(fileURLWithPath: path)) == nil {
            shown.addToLibrary(path)
            shown.panorama = nil
        }
        items = shown.gallery(lockVideos: lockVideos, connected: connected)
        spannedIDs = shown.spannedDisplays(connected: connected)
        labels = Panorama.labels(displays.map { (id: $0.id, frame: $0.frame) })
        loadSizes()
        if selected == nil { selectedID = nil }
        if isPackagedApp { loginStatus = SMAppService.mainApp.status }
        isPaused = model.player.isPausedByUser
        pausedDisplays = model.player.pausedDisplays
        showsInDock = model.settings.showsInDock
        pausesOnBattery = model.settings.pausesOnBattery
        pausesWhenHot = model.settings.pausesWhenHot
        powerPauses = model.settings.powerPauses(model.power.conditions)
        pausesWhenCovered = model.settings.pausesWhenCovered
        edgeGlow = model.settings.edgeGlow
        edgeGlowState = model.edgeGlow.state
        devWeather = model.settings.devWeather
        readDevWeather()
        dayScenes = model.settings.dayScenes
        dayScenesStatus = dayScenes.isOn ? skyText() : ""
        recap = model.settings.recap
        evening = model.settings.evening
        clock = model.clock
        windowAwareness = model.settings.windowAwareness
        interactive = model.settings.interactive
        toys = model.settings.toys
        weather = model.settings.weather
        powerConditions = model.power.conditions
        coveredDisplays = model.player.coveredDisplays
        panorama = spannedIDs.isEmpty ? nil : shown.panorama.map { URL(fileURLWithPath: $0) }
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

    /// Desktops with a video to play, counting a panorama once.
    var playingCount: Int {
        (isSpanning ? 1 : 0) + displays.filter {
            !spannedIDs.contains($0.id) && $0.video != nil && !$0.isMissing
        }.count
    }

    /// Why the monitor's video stands still, or nil while it plays or has none.
    func pauseNote(_ display: Display) -> String? {
        let isSpanned = spannedIDs.contains(display.id)
        guard isSpanned || (display.video != nil && !display.isMissing) else { return nil }
        if isPaused || (!isSpanned && pausedDisplays.contains(display.id)) { return "Paused" }
        if powerPauses.contains(.heat) { return "Paused while your Mac is hot" }
        if powerPauses.contains(.battery) { return "Paused on battery power" }
        // A panorama plays on while any of its monitors can be seen
        let hidden = isSpanned ? spannedIDs.allSatisfy(coveredDisplays.contains) : coveredDisplays.contains(display.id)
        return hidden ? "Paused, hidden by a full-screen window" : nil
    }

    /// One line on what the desktops do now.
    var playbackSummary: String {
        if isPaused { return "Paused" }
        if playingCount == 0 { return "No desktop videos playing" }
        if powerPauses.contains(.heat) { return "Paused while your Mac is hot" }
        if powerPauses.contains(.battery) { return "Paused on battery power" }
        let playing = displays.filter {
            !spannedIDs.contains($0.id) && $0.video != nil && !$0.isMissing && pauseNote($0) == nil
        }
        // A hidden span falls through to the count of the other monitors.
        if isSpanning, !spannedIDs.isEmpty, !spannedIDs.allSatisfy(coveredDisplays.contains) {
            let rest = playing.isEmpty ? "" : " + \(playing.count) more"
            return "Spanning \(names(spannedIDs))\(rest)"
        }
        switch playing.count {
        case 0 where displays.contains { coveredDisplays.contains($0.id) && pauseNote($0) != nil }:
            return "Paused behind a full-screen app"
        case 0: return "Paused"
        case 1: return displays.count == 1 ? "Playing" : "Playing on 1 monitor"
        default: return "Playing on \(playing.count) monitors"
        }
    }

    func lockThumbnail(_ id: String) -> URL {
        model.library.catalog.thumbnail(id)
    }

    func isMissing(_ item: GalleryItem) -> Bool {
        // A scene whose folder is there but whose video is gone cannot play either.
        item.path.map { WallpaperScene.Playback.video(URL(fileURLWithPath: $0)) == nil } ?? false
    }

    // MARK: - Gallery

    func addVideos() {
        guard let window, window.attachedSheet == nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .wallpaperScene]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            let urls = panel.urls
            Task { @MainActor in await self?.add(urls) }
        }
    }

    /// Files dropped on the library, or on one monitor to show the last of them there.
    func drop(_ urls: [URL], on display: Display? = nil) -> Bool {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return false }
        Task {
            let known = Set(items.compactMap(\.path))
            let paths = files.allSatisfy { known.contains($0.path) } ? files.map(\.path) : await add(files)
            // Nothing playable: a nil here would match a lock screen video, which has no path
            guard let last = paths.last, let item = items.first(where: { $0.path == last }) else { return }
            if let display { targetID = display.id }
            select(item)
            guard let display, side == .desktop else { return }
            if spannedIDs.contains(display.id) { span(item) } else { setOnDesktop(item, display: display.id) }
        }
        return true
    }

    /// Asks where a moved file is now, and uses it everywhere the old one was.
    func locate(_ item: GalleryItem) {
        guard let window, window.attachedSheet == nil, let path = item.path else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .wallpaperScene]
        panel.prompt = "Use This File"
        panel.message = "Find where \(URL(fileURLWithPath: path).lastPathComponent) is now."
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                guard let self, await self.add([url]) == [url.path] else { return }
                self.save { $0.replace(path, with: url.path) }
                self.selectedID = url.path
            }
        }
    }

    func showInFinder(_ item: GalleryItem) {
        guard let path = item.path else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// Adds what can be played, reports the rest, and gives the paths added.
    @discardableResult
    private func add(_ urls: [URL]) async -> [String] {
        var playable: [String] = []
        var rejected: [String] = []
        var badScenes: [String] = []
        for url in urls {
            if WallpaperScene.isBundle(url) {
                // A scene plays only if it reads and has no errors; the reason goes to the user.
                do {
                    let scene = try WallpaperScene.load(from: url)
                    let problems = scene.validate(in: url) + (await SceneMedia.check(scene, in: url))
                    if let error = problems.first(where: \.isError) {
                        badScenes.append("\(url.lastPathComponent): \(error.message)")
                    } else {
                        playable.append(url.path)
                    }
                } catch {
                    badScenes.append("\(url.lastPathComponent): \(error)")
                }
            } else if (try? await AVURLAsset(url: url).load(.isPlayable)) == true {
                playable.append(url.path)
            } else {
                rejected.append(url.lastPathComponent)
            }
        }
        save { settings in playable.forEach { settings.addToLibrary($0) } }
        if let last = playable.last { selectedID = last }
        var reasons: [String] = []
        if !rejected.isEmpty {
            reasons.append("Could not add \(rejected.joined(separator: ", ")). Use an MP4 or MOV (H.264 or HEVC).")
        }
        if !badScenes.isEmpty {
            reasons.append("Could not add these scenes:\n" + badScenes.joined(separator: "\n"))
        }
        if !reasons.isEmpty { report(reasons.joined(separator: "\n\n")) }
        return playable
    }

    func remove(_ item: GalleryItem) {
        // The video being converted must not disappear under the conversion.
        guard progress == nil else { return }
        if let lockID = item.lockID, let places = lockPlaces(lockID) {
            return report("\"\(item.name)\" is the lock screen on \(places). Choose another video for that lock screen first.")
        }
        guard let path = item.path else { return removeFromLockScreen(item) }
        let isStudio = isStudioScene(item)
        var detail = isStudio ? "The scene was made in the studio, so it is moved to the Trash."
            : "The file itself is not deleted."
        if !item.displays.isEmpty {
            let names = displays.filter { item.displays.contains($0.id) }.map(title)
            detail += names.isEmpty ? " It also stops playing on a disconnected monitor."
                : " It also stops playing on \(ListFormatter.localizedString(byJoining: names))."
        }
        if item.lockID != nil { detail += " Its lock screen copy is deleted too." }
        confirm("Remove \"\(item.name)\" from My Videos?", detail) { [weak self] in
            guard let self else { return }
            // Only the studio's own copy goes, and to the Trash, so it can be put back.
            let forget = { [weak self] in
                self?.save { $0.forget(path) }
                if isStudio { try? FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil) }
            }
            guard let lockID = item.lockID else { return forget() }
            let library = model.library
            change("Removing \(item.name)…", subject: item.name, { try library.remove(lockID).video.id }) { [weak self] _ in
                self?.model.lockScreenRefresher.noteExternalReset()
                forget()
            }
        }
    }

    // MARK: - Desktop

    func setOnDesktop(_ item: GalleryItem, display: String) {
        guard let path = item.path, !isMissing(item) else { return }
        // A monitor given its own video leaves the panorama; the other spanned monitors keep it.
        let rest = spannedIDs.filter { $0 != display }
        let leavesSpan = spannedIDs.contains(display)
        save { settings in
            settings.addToLibrary(path)
            settings.videos[display] = path
            guard leavesSpan else { return }
            if rest.isEmpty {
                settings.panorama = nil
                settings.panoramaDisplays = nil
            } else {
                settings.panoramaDisplays = rest
            }
        }
    }

    func clearDesktop(_ display: String) {
        save { settings in
            if let path = settings.videos[display] { settings.addToLibrary(path) }
            settings.videos[display] = nil
        }
    }

    /// Puts the video on the spanned monitors, or starts a panorama across all of them.
    func span(_ item: GalleryItem) {
        guard let path = item.path, !isMissing(item) else { return }
        let isNew = !isSpanning
        save { settings in
            settings.addToLibrary(path)
            settings.panorama = path
            // Left from a panorama on monitors that are no longer connected
            if isNew { settings.panoramaDisplays = nil }
        }
    }

    /// Starts a panorama with the selected video, or else the selected monitor's, or the first one.
    func startSpanning() {
        let usable = desktopVideos
        let choice = usable.first { $0.id == selectedID }
            ?? usable.first { $0.path == target?.video?.path }
            ?? usable.first
        guard let choice, let path = choice.path else { return }
        // Start on the monitors the video fills best, when its size is known.
        let best = videoSizes[path].map { Panorama.bestSpan(video: $0, displays: arrangement) } ?? []
        save { settings in
            settings.addToLibrary(path)
            settings.panorama = path
            settings.panoramaDisplays = best.isEmpty ? nil : best
        }
    }

    /// Back to a video per monitor, as they were before the panorama.
    func stopSpanning() {
        save { settings in
            settings.panorama = nil
            settings.panoramaDisplays = nil
        }
    }

    /// Adds a monitor to the panorama or takes it out; taking out the last one ends it.
    func toggleSpan(_ display: String) {
        var chosen = spannedIDs
        if let index = chosen.firstIndex(of: display) { chosen.remove(at: index) } else { chosen.append(display) }
        guard !chosen.isEmpty else { return stopSpanning() }
        let ordered = displays.map(\.id).filter(chosen.contains)
        save { $0.panoramaDisplays = ordered.count == self.displays.count ? nil : ordered }
    }

    /// Spans the monitors the current panorama video fills best.
    func useBestFit() {
        guard let best = bestSpan, !best.isEmpty else { return }
        save { $0.panoramaDisplays = best.count == self.displays.count ? nil : best }
    }

    private var arrangement: [(id: String, frame: CGRect)] { displays.map { (id: $0.id, frame: $0.frame) } }

    /// How well a video fills the spanned monitors (or all of them before spanning starts).
    func fit(_ path: String) -> PanoramaFit? {
        guard let size = videoSizes[path] else { return nil }
        let ids = spannedIDs.isEmpty ? displays.map(\.id) : spannedIDs
        return Panorama.fit(video: size, displays: displays.filter { ids.contains($0.id) }.map(\.frame))
    }

    /// Better monitors for the current panorama video, if they would show clearly more of it.
    var bestSpan: [String]? {
        guard let path = panorama?.path, let size = videoSizes[path], let now = fit(path) else { return nil }
        let best = Panorama.bestSpan(video: size, displays: arrangement)
        guard !best.isEmpty, Set(best) != Set(spannedIDs),
              let then = Panorama.fit(video: size, displays: displays.filter { best.contains($0.id) }.map(\.frame)),
              then.visible > now.visible + 0.05 else { return nil }
        return best
    }

    /// "Left + Right" for a list of monitors.
    func names(_ ids: [String]) -> String {
        ids.map { labels[$0] ?? "Monitor" }.joined(separator: " + ")
    }

    /// The same in a few words, for a row.
    func fitShort(_ path: String) -> String? {
        fit(path).map { "\(Int(($0.visible * 100).rounded()))% of the picture shows" }
    }

    /// Plain words for how a video fits the spanned monitors.
    func fitText(_ path: String) -> String? {
        guard let fit = fit(path) else { return nil }
        let wide = fit.monitorsWide < 1.15 ? "about 1 monitor" : String(format: "about %.1f monitors", fit.monitorsWide)
        let span = names(spannedIDs.isEmpty ? displays.map(\.id) : spannedIDs)
        if fit.isGood { return "Fits \(span): \(Int((fit.visible * 100).rounded()))% of the picture shows." }
        let cut = Int(((1 - fit.visible) * 100).rounded())
        let edges = fit.cutsTopAndBottom ? "top and bottom" : "sides"
        return "This video is \(wide) wide. Across \(span), \(cut)% is cut off (\(edges))."
    }

    /// "3840 × 2160", once known.
    func sizeText(_ path: String) -> String? {
        videoSizes[path].map { "\(Int($0.width)) × \(Int($0.height))" }
    }

    private func loadSizes() {
        for item in items {
            guard let path = item.path, videoSizes[path] == nil, !sizesLoading.contains(path), !isMissing(item) else { continue }
            sizesLoading.insert(path)
            Task {
                let video = WallpaperScene.Playback.video(URL(fileURLWithPath: path))
                let size: CGSize? = if let video { await SceneMedia.pictureSize(video) } else { nil }
                sizesLoading.remove(path)
                if let size { videoSizes[path] = size }
            }
        }
    }

    // MARK: - Lock screen

    /// Monitors whose lock screen shows this video, and whether each does so on every Space.
    func lockUse(_ id: String) -> [(display: Display, everySpace: Bool)] {
        guard let lockChoices else { return [] }
        return displays.sorted { $0.number < $1.number }.filter { lockChoices.assets(on: $0.id).contains(id) }
            .map { ($0, lockChoices.isOnEverySpace(id, display: $0.id)) }
    }

    /// "Left" or "Left (some Spaces)" for each monitor showing the video; nil if none does.
    func lockPlaces(_ id: String) -> String? {
        let places = lockUse(id).map { use in
            let name = title(use.display)
            return use.everySpace ? name : "\(name) (some Spaces)"
        }
        return places.isEmpty ? nil : places.joined(separator: ", ")
    }

    /// What a monitor's lock screen looks like, for the gallery's Lock Screen view.
    struct LockLook {
        /// A still of what the lock screen plays; nil when there is none to show (not from this app).
        let picture: URL?
        let name: String
        /// Some of this monitor's Spaces show another video.
        let differsBySpace: Bool
    }

    /// What the monitor's lock screen shows now; nil when macOS's store cannot be read.
    func lockLook(_ display: Display) -> LockLook? {
        guard let assets = lockChoices?.assets(on: display.id), !assets.isEmpty else { return nil }
        let ours = Set(lockVideos.compactMap(\.lockID))
        // Ours first, as only ours have a picture here.
        let first = assets.sorted { (ours.contains($0) ? 0 : 1, $0) < (ours.contains($1) ? 0 : 1, $1) }[0]
        return LockLook(picture: lockPicture(first), name: aerialNames[first] ?? "Another wallpaper",
                        differsBySpace: Set(assets).count > 1)
    }

    /// The converted copy's still: exactly what the lock screen plays.
    private func lockPicture(_ id: String) -> URL? {
        let thumbnail = model.library.catalog.thumbnail(id)
        return FileManager.default.fileExists(atPath: thumbnail.path) ? thumbnail : nil
    }

    /// The gallery item being tried on the selected monitor's lock screen, without setting it.
    var lockPreviewID: String?
    var lockPreview: GalleryItem? { items.first { $0.id == lockPreviewID } }

    /// A still of how the item would look on a lock screen: its converted copy, else the video
    /// itself (the lock screen crops it to 16:9 first, so this is close, not exact).
    func lockPreviewPicture(_ item: GalleryItem) -> URL? {
        if let id = item.lockID, let picture = lockPicture(id) { return picture }
        guard let path = item.path, !isMissing(item) else { return nil }
        return URL(fileURLWithPath: path)
    }

    /// Whether the item could be previewed on the monitor: it is not already its lock screen.
    func canPreviewOnLockScreen(_ item: GalleryItem, on display: Display) -> Bool {
        guard !isMissing(item), lockPreviewPicture(item) != nil else { return false }
        guard let id = item.lockID, let assets = lockChoices?.assets(on: display.id) else { return true }
        return !(Set(assets).count == 1 && assets.contains(id))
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
            return (display.id, title(display), text)
        }
    }

    /// The share of the current step done, when known (converting); nil shows a spinner.
    private(set) var progressFraction: Double?

    /// Where setting a lock screen is, for the step tracker and the card's ring.
    struct StepProgress: Equatable {
        /// The gallery item being set.
        let itemID: String
        /// 1-based.
        let step: Int
        let total: Int
        let title: String
        let done: Double?
        /// Estimated seconds left of this step, while converting.
        var secondsLeft: Int?

        /// Short names under the tracker's dots.
        var names: [String] {
            switch total {
            case 5: ["Check", "Convert", "Loop", "Add", "Set"]
            case 3: ["Check", "Add", "Set"]
            default: ["Check", "Set"]
            }
        }
    }

    private(set) var steps: StepProgress?
    /// The item whose lock screen was just set, shown with a check for a moment.
    private(set) var finishedItemID: String?
    @ObservationIgnored private var stepsItemID: String?
    @ObservationIgnored private var timeLeft = TimeLeft()

    /// Shows "Step 2 of 5 · …" while a change runs. Late reports after it ended are ignored.
    private var stepReporter: @Sendable (_ step: Int, _ total: Int, _ text: String, _ done: Double?) -> Void {
        { [weak self] step, total, text, done in
            Task { @MainActor in
                guard let self, self.progress != nil else { return }
                self.progress = "Step \(step) of \(total) · \(text)"
                self.progressFraction = done
                if let item = self.stepsItemID {
                    if self.steps?.step != step { self.timeLeft = TimeLeft() }
                    let left = done.flatMap { self.timeLeft.update(done: $0) }
                    self.steps = StepProgress(itemID: item, step: step, total: total, title: text, done: done,
                                              secondsLeft: left ?? (done == nil ? nil : self.steps?.secondsLeft))
                }
            }
        }
    }

    private func showFinished(_ itemID: String) {
        finishedItemID = itemID
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if self?.finishedItemID == itemID { self?.finishedItemID = nil }
        }
    }

    /// A scene's own lock screen version, which needs no conversion.
    nonisolated private static func readyLockVideo(_ path: String) throws -> URL? {
        let source = URL(fileURLWithPath: path)
        guard WallpaperScene.isBundle(source), let ready = try WallpaperScene.load(from: source).lockScreenVideo else { return nil }
        return WallpaperScene.resolve(ready, in: source)
    }

    /// Why no lock screen can be chosen from the app, whichever video it is; nil when one can.
    var lockProblem: String? {
        if isCatalogUnreadable { return "Open Wallpaper Settings once, so macOS creates its video list." }
        return lockChoices == nil ? "macOS's lock screen settings could not be read." : nil
    }

    /// Whether the video is the monitor's lock screen on all of its Spaces.
    func isLockScreen(_ item: GalleryItem, on display: Display) -> Bool {
        guard let id = item.lockID else { return false }
        return lockUse(id).contains { $0.display.id == display.id && $0.everySpace }
    }

    /// Whether the lock screen can be chosen from the app now.
    func canChooseLockScreen(_ item: GalleryItem) -> Bool {
        progress == nil && !isCatalogUnreadable && lockChoices != nil && !isMissing(item)
            && (item.lockID != nil || item.path != nil)
    }

    /// Shows the video on the lock screen of each monitor in `ids`, on all of its Spaces. Converts
    /// it first if needed, then deletes converted copies no lock screen uses any more.
    func showOnLockScreen(_ item: GalleryItem, displays ids: [String]) {
        guard canChooseLockScreen(item), !ids.isEmpty else { return }
        let library = model.library, spaces = spacesByDisplay
        let path = item.path, existing = item.lockID, base = item.name
        let monitors = displays.filter { ids.contains($0.id) }.map(title)
        let places = ListFormatter.localizedString(byJoining: monitors)
        selectedID = item.id
        lockPreviewID = nil
        stepsItemID = item.id
        finishedItemID = nil
        let report = stepReporter
        change("Starting…", subject: base, {
            let ready = try path.flatMap { try Self.readyLockVideo($0) }
            // Checking, then converting, looping and adding (or only adding for a scene), then setting.
            let total = existing != nil ? 2 : ready != nil ? 3 : 5
            report(1, total, "Checking the wallpaper settings", nil)
            // Refuse before a long conversion rather than after it.
            try library.checkLockScreenChoice()
            var id = existing
            if id == nil, let path {
                let name = try Self.unusedLockName(base, in: library)
                id = try ready.map { ready in
                    try library.addPrepared(ready, name: name) { _ in
                        report(2, total, "Adding \(base) to macOS's wallpaper list", nil)
                    }.video.id
                } ?? library.add(WallpaperScene.Playback.of(URL(fileURLWithPath: path)).video, name: name) { stage in
                    switch stage {
                    case .converting(let done): report(2, total, "Converting \(base) for the lock screen", done)
                    case .looping: report(3, total, "Making it loop for an hour", nil)
                    case .adding: report(4, total, "Adding it to macOS's wallpaper list", nil)
                    }
                }.video.id
            }
            guard let id else { throw ToolError("nothing to show") }
            report(total, total, "Setting it on \(places) and restarting the wallpaper service", nil)
            try library.chooseLockScreen(id, displays: ids, spacesByDisplay: spaces)
            return id
        }) { [weak self] id in
            self?.model.lockScreenRefresher.noteExternalReset()
            if let path {
                self?.save { settings in
                    settings.addToLibrary(path)
                    settings.lockScreen[path] = id
                }
            }
            NSLog("lock screen of %@ set to %@", ListFormatter.localizedString(byJoining: monitors), base)
            self?.showFinished(item.id)
            self?.removeUnusedLockVideos()
        }
    }

    /// Deletes converted copies that no lock screen uses, so the wallpaper folder holds only what
    /// is shown. Only copies of files still in My Videos go, since those can be converted again.
    func removeUnusedLockVideos() {
        guard progress == nil else { return }
        let removable = Set(model.settings.lockScreen.filter { FileManager.default.fileExists(atPath: $0.key) }.values)
        guard !removable.isEmpty else { return }
        let library = model.library
        Task {
            let result = await Task.detached { Result { try library.removeUnused(removable) } }.value
            switch result {
            case .success(let removed) where !removed.isEmpty:
                model.lockScreenRefresher.noteExternalReset()
                let ids = Set(removed.map(\.id))
                for video in removed { NSLog("removed unused lock screen copy %@", video.name) }
                save { $0.lockScreen = $0.lockScreen.filter { !ids.contains($0.value) } }
            case .success:
                break
            case .failure(let error):
                NSLog("could not remove unused lock screen copies: %@", "\(error)")
            }
        }
    }

    /// For a lock screen video with no file in My Videos (added with vwall).
    private func removeFromLockScreen(_ item: GalleryItem) {
        guard let lockID = item.lockID, progress == nil else { return }
        confirm("Remove \"\(item.name)\"?",
                "It has no source file in My Videos, so it cannot be converted again.") { [weak self] in
            guard let self else { return }
            let library = model.library
            change("Removing \(item.name)…", subject: item.name, { try library.remove(lockID).video.id }) { _ in
                self.model.lockScreenRefresher.noteExternalReset()
                self.save { $0.lockScreen = $0.lockScreen.filter { $0.value != lockID } }
            }
        }
    }

    func openWallpaperSettings() {
        let link = "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    /// Two files can share a name; the catalog needs them apart.
    nonisolated private static func unusedLockName(_ base: String, in library: Library) throws -> String {
        let taken = Set(try library.videos().map(\.name))
        var name = base
        var number = 2
        while taken.contains(name) {
            name = "\(base) \(number)"
            number += 1
        }
        return name
    }

    // MARK: - Studio

    /// The clip the studio sheet is open for.
    var studio: StudioSource?

    /// Opens the studio for a clip, asking for one when none is given.
    func openStudio(_ source: URL? = nil) {
        guard let window, window.attachedSheet == nil else { return }
        if let source { return studio = StudioSource(url: source) }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.prompt = "Choose"
        panel.message = "Choose a clip to make into a looping scene."
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in self?.studio = StudioSource(url: url) }
        }
    }

    /// Scenes made in the studio live in the app's data folder.
    var scenesFolder: URL { model.library.support.appending(path: "scenes") }

    /// Whether removing the item should also move its scene folder to the Trash.
    func isStudioScene(_ item: GalleryItem) -> Bool {
        guard let path = item.path else { return false }
        return path.hasPrefix(scenesFolder.path + "/")
    }

    /// Runs the studio pipeline and adds the scene to My Videos. A lock screen version stays in the
    /// scene folder until the scene is shown on a lock screen. `done` gets true on success.
    func makeScene(from source: URL, options: Studio.Options, done: @escaping @MainActor (Bool) -> Void) {
        guard progress == nil else { return done(false) }
        let folder = scenesFolder
        change("Making \(options.name)…", subject: options.name, { [weak self] in
            try await Studio.make(source, in: folder, options: options) { line in
                // A line that arrives after the change has ended must not mark the store busy again.
                Task { @MainActor in if self?.progress != nil { self?.progress = line } }
            }.path
        }, then: { [weak self] path in
            self?.save { $0.addToLibrary(path) }
            self?.selectedID = path
            done(true)
        }, failed: { done(false) })
    }

    /// Converting takes a while, so catalog changes run off the main thread.
    private func change<T: Sendable>(_ description: String, subject: String,
                                     _ work: @escaping @Sendable () async throws -> T,
                                     then: @escaping @MainActor (T) -> Void,
                                     failed: @escaping @MainActor () -> Void = {}) {
        // Callers check too, but a confirmation sheet can outlive that check.
        guard progress == nil, !model.isChangingLockScreen else { return failed() }
        progress = description
        model.isChangingLockScreen = true
        Task {
            let result: Result<T, Error> = await Task.detached {
                do { return .success(try await work()) } catch { return .failure(error) }
            }.value
            progress = nil
            progressFraction = nil
            steps = nil
            stepsItemID = nil
            defer { model.isChangingLockScreen = false }
            switch result {
            case .success(let value):
                then(value)
                refresh()
            case .failure(let error):
                refresh()
                failed()
                // Quitting cancelled it on purpose; do not bring the window up as the app quits.
                guard !model.isQuitting else { return }
                window?.makeKeyAndOrderFront(nil)
                report("\(subject): \(error)")
            }
        }
    }

    // MARK: - General

    func setPausesOnBattery(_ pauses: Bool) { save { $0.pausesOnBattery = pauses } }
    func setPausesWhenHot(_ pauses: Bool) { save { $0.pausesWhenHot = pauses } }
    func setPausesWhenCovered(_ pauses: Bool) { save { $0.pausesWhenCovered = pauses } }

    // MARK: - Edge glow

    func setEdgeGlow(_ change: (inout EdgeGlow) -> Void) {
        save { change(&$0.edgeGlow) }
    }

    /// Updates the slider live without writing to disk on every drag tick.
    func previewEdgeGlow(_ change: (inout EdgeGlow) -> Void) {
        var next = edgeGlow
        change(&next)
        edgeGlow = next
        model.previewEdgeGlow(next)
    }

    func commitEdgeGlow() {
        let current = edgeGlow
        save { $0.edgeGlow = current }
    }

    func showGlowPreview(_ status: EdgeGlow.Status) {
        model.edgeGlow.preview(.init(status, pulses: status != .running))
    }

    func endGlowPreview() { model.edgeGlow.endPreview() }

    var edgeGlowStatus: String {
        switch edgeGlowState {
        case .waitingForPulse: "Waiting for Pulse"
        case .focusSession: "Off during your focus session"
        case .showing(.calm): "All calm"
        case .showing(.running): "Working"
        case .showing(.attention): "An agent needs you"
        case .showing(.failed): "Something failed"
        }
    }

    // MARK: - Dev weather

    func setDevWeather(_ isOn: Bool) { save { $0.devWeather.isOn = isOn } }

    func showDevWeather(_ example: DevWeatherController.Example) { model.devWeather.show(example) }

    func endDevWeatherExample() { model.devWeather.endPreview() }

    /// The look moves many times a second; views only follow the words.
    private func readDevWeather() {
        let (weather, look) = (model.devWeather, model.devWeather.look)
        let text = if let effectsProblem { effectsProblem }
            else if look.storm > 0 { "Stormy: something failed" }
            else if look.clear > 0 { "Clearing up" }
            else if !weather.isConnected { "Waiting for Pulse" }
            else if weather.isFocused { "Off during your focus session" }
            else if look.working > 0 { "A coding agent or CI is working" }
            else { "All calm" }
        if text != devWeatherStatus { devWeatherStatus = text }
        if (look != .calm) != showsDevWeather { showsDevWeather = look != .calm }
    }

    // MARK: - Time of day

    func setDayScenes(_ change: (inout DayScenes) -> Void) {
        save { change(&$0.dayScenes) }
    }

    /// "Dusk near Auckland · night from 21:12".
    private func skyText() -> String {
        guard let (name, place) = SkyWatch.place(dayScenes) else { return "Enter where you are below" }
        let part = Sun.part(at: .now, place: place)
        var text = "\(part.title) near \(name)"
        if dayScenes.followsRain && model.sky.isRaining { text += ", raining" }
        if let next = Sun.next(after: .now, place: place) {
            text += " · \(next.part.rawValue) from \(next.date.formatted(date: .omitted, time: .shortened))"
        }
        return text
    }

    var rainFailed: Bool { model.sky.rainFailed }

    /// The time zone's city, used until the user enters a place.
    var timeZoneCity: String? { Place.cityOfThisMac()?.name }

    // MARK: - Daily recap

    func setRecap(_ change: (inout DailyRecap) -> Void) {
        save { change(&$0.recap) }
    }

    /// Switching it on late in the day does not make it pop up at once.
    func switchRecap(on: Bool) {
        setRecap {
            $0.isOn = on
            $0.reschedule(at: .now)
        }
    }

    func setRecapTime(_ minute: Int) {
        setRecap {
            $0.minute = minute
            $0.reschedule(at: .now)
        }
    }

    func playRecap(otherwise: @escaping @MainActor () -> Void = {}) { model.recap.play(otherwise: otherwise) }

    // MARK: - Evening lighting

    func setEvening(_ change: (inout EveningLighting) -> Void) {
        save { change(&$0.evening) }
    }

    /// While true, the desktop shows the bedtime look instead of the look for now, until the
    /// user stops it or closes the panel.
    var previewsBedtime = false { didSet { model.previewsBedtime = previewsBedtime } }

    /// One line on what evening lighting does now and next.
    var eveningStatus: String {
        let text = EveningLighting.clockText
        switch clock.phase {
        case .day: return "Normal look now · warmer from \(text(evening.start))"
        case .evening: return "Warm now · starts dimming at \(text(evening.bedtime - EveningLighting.dimLead))"
        case .beforeBed: return "Getting darker · darkest at \(text(evening.bedtime))"
        case .windDown: return "Bedtime look until \(text(evening.wake))"
        case .morning: return "Fading back · normal by \(text(evening.wake + EveningLighting.fadeOut))"
        }
    }

    // MARK: - Window-aware wallpaper

    func setWindowAwareness(_ change: (inout WindowAwareness) -> Void) {
        save { change(&$0.windowAwareness) }
    }

    /// Updates sliders live without hammering disk or re-reading system plists on every drag tick.
    func previewWindowAwareness(_ change: (inout WindowAwareness) -> Void) {
        var next = windowAwareness
        change(&next)
        windowAwareness = next
        model.previewWindowAwareness(next)
    }

    func commitWindowAwareness() {
        let current = windowAwareness
        save { $0.windowAwareness = current }
    }

    var windowAwarenessStatus: String {
        effectsProblem ?? (windowAwareness.style == .backdrop ? "Backdrop on your desktop" : "Halo on your desktop")
    }

    /// Why window focus, companions, toys, weather and click effects stay off although switched on.
    var effectsProblem: String? {
        if !model.settings.hasDesktopVideo { return "Waiting for a desktop video" }
        if powerConditions.onBattery { return "Off on battery power" }
        if powerConditions.disablesHeavyEffects { return "Off while your Mac is hot" }
        return nil
    }

    // MARK: - Interactive desktop

    func setInteractive(_ change: (inout InteractiveWallpaper) -> Void) {
        save { change(&$0.interactive) }
    }

    /// Updates sliders live without hammering disk or re-reading system plists on every drag tick.
    func previewInteractive(_ change: (inout InteractiveWallpaper) -> Void) {
        var next = interactive
        change(&next)
        interactive = next
        model.previewInteractive(next)
    }

    func commitInteractive() {
        let current = interactive
        save { $0.interactive = current }
    }

    var interactiveStatus: String {
        effectsProblem ?? "On your desktop"
    }

    func isUsing(_ style: InteractiveWallpaper.Style) -> Bool { interactive.isOn && interactive.style == style }

    /// Puts a companion or click effect on the desktop (one runs at a time), or takes it off.
    func use(_ style: InteractiveWallpaper.Style, on: Bool = true) {
        setInteractive { $0.use(style, on: on) }
    }

    // MARK: - Toys

    func setToys(_ change: (inout DeskToys) -> Void) {
        save { change(&$0.toys) }
    }

    func switchToys(on: Bool) {
        setToys {
            // Nothing out would look like a switch that does nothing
            if on && $0.kinds.isEmpty { $0.kinds = DeskToy.Kind.allCases }
            $0.isOn = on
        }
    }

    func previewToys(_ change: (inout DeskToys) -> Void) {
        change(&toys)
        model.previewToys(toys)
    }

    func commitToys() {
        let current = toys
        save { $0.toys = current }
    }

    // MARK: - Weather

    func setWeather(_ change: (inout DeskWeather) -> Void) {
        save { change(&$0.weather) }
    }

    func previewWeather(_ change: (inout DeskWeather) -> Void) {
        change(&weather)
        model.previewWeather(weather)
    }

    func commitWeather() {
        let current = weather
        save { $0.weather = current }
    }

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

extension UTType {
    /// Declared in Info.plist as a package, so Finder and the open panel treat it as one file.
    static let wallpaperScene = UTType(exportedAs: "io.github.cubewin07.wallpaperscene", conformingTo: .package)
}
