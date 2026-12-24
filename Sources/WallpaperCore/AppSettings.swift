import Foundation

/// The user's videos and where each one is used. Monitors are identified by their display
/// UUID, so a choice is kept while a monitor is unplugged.
public struct AppSettings: Codable, Equatable, Sendable {
    /// Display UUID to the video file playing on that desktop.
    public var videos: [String: String]
    /// Video files shown in the gallery, in the order they were added.
    public var library: [String]
    /// Video file to the lock screen catalog ID made from it.
    public var lockScreen: [String: String]
    /// Shows the app in the Dock and the app switcher, not only in the menu bar.
    public var showsInDock: Bool
    /// Desktop videos stop while the Mac runs on battery.
    public var pausesOnBattery: Bool
    /// Desktop videos stop while macOS reports the Mac is hot.
    public var pausesWhenHot: Bool
    /// A monitor's video stops while windows hide all of it, as a full-screen app does.
    public var pausesWhenCovered: Bool
    /// One video spread across all monitors as they are arranged. While set, it replaces
    /// `videos`, which are kept for switching back to a video per monitor.
    public var panorama: String?
    /// Monitors the panorama covers; nil means all. The others keep their own `videos`.
    public var panoramaDisplays: [String]?
    /// Shows dev status along the screen edges, above all windows (issue #15).
    public var edgeGlow: EdgeGlow = .standard
    /// Lets the desktop react to tests, builds, CI and coding agents (issue #14).
    public var devWeather: DevWeather = .standard
    /// Scenes play their dawn, day, dusk, night or rain version with the real sky (issue #10).
    public var dayScenes: DayScenes = .standard
    /// Warms and dims desktop videos through the evening (issue #11).
    public var evening: EveningLighting = .standard
    /// Blurs and dims behind the focused window and subtly reveals uncovered regions (issue #12).
    public var windowAwareness: WindowAwareness = .standard
    /// Reacts to bare-desktop clicks with ripples, bloom pulses, or sparks (issue #17).
    public var interactive: InteractiveWallpaper = .standard
    /// Loose toys on the desktop, with or without a companion.
    public var toys: DeskToys = .standard
    /// Snow, rain or leaves over the desktop.
    public var weather: DeskWeather = .standard
    /// A card at the end of the workday that says what the day held (issue #20).
    public var recap: DailyRecap = .standard

    public init(videos: [String: String] = [:], library: [String] = [], lockScreen: [String: String] = [:],
                showsInDock: Bool = false, pausesOnBattery: Bool = true, pausesWhenHot: Bool = true,
                pausesWhenCovered: Bool = true, panorama: String? = nil) {
        self.videos = videos
        self.library = library
        self.lockScreen = lockScreen
        self.showsInDock = showsInDock
        self.pausesOnBattery = pausesOnBattery
        self.pausesWhenHot = pausesWhenHot
        self.pausesWhenCovered = pausesWhenCovered
        self.panorama = panorama
    }

    /// Whether any desktop plays a video, spread or per monitor.
    public var hasDesktopVideo: Bool { panorama != nil || !videos.isEmpty }

    /// Connected monitors the panorama covers, in the order given.
    public func spannedDisplays(connected: [String]) -> [String] {
        guard panorama != nil else { return [] }
        guard let chosen = panoramaDisplays else { return connected }
        return connected.filter(chosen.contains)
    }

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        videos = try values.decodeIfPresent([String: String].self, forKey: .videos) ?? [:]
        library = try values.decodeIfPresent([String].self, forKey: .library) ?? []
        lockScreen = try values.decodeIfPresent([String: String].self, forKey: .lockScreen) ?? [:]
        showsInDock = try values.decodeIfPresent(Bool.self, forKey: .showsInDock) ?? false
        pausesOnBattery = try values.decodeIfPresent(Bool.self, forKey: .pausesOnBattery) ?? true
        pausesWhenHot = try values.decodeIfPresent(Bool.self, forKey: .pausesWhenHot) ?? true
        pausesWhenCovered = try values.decodeIfPresent(Bool.self, forKey: .pausesWhenCovered) ?? true
        panorama = try values.decodeIfPresent(String.self, forKey: .panorama)
        panoramaDisplays = try values.decodeIfPresent([String].self, forKey: .panoramaDisplays)
        edgeGlow = try values.decodeIfPresent(EdgeGlow.self, forKey: .edgeGlow) ?? .standard
        devWeather = try values.decodeIfPresent(DevWeather.self, forKey: .devWeather) ?? .standard
        dayScenes = try values.decodeIfPresent(DayScenes.self, forKey: .dayScenes) ?? .standard
        evening = try values.decodeIfPresent(EveningLighting.self, forKey: .evening) ?? .standard
        windowAwareness = try values.decodeIfPresent(WindowAwareness.self, forKey: .windowAwareness) ?? .standard
        interactive = try values.decodeIfPresent(InteractiveWallpaper.self, forKey: .interactive) ?? .standard
        toys = try values.decodeIfPresent(DeskToys.self, forKey: .toys) ?? .standard
        weather = try values.decodeIfPresent(DeskWeather.self, forKey: .weather) ?? .standard
        recap = try values.decodeIfPresent(DailyRecap.self, forKey: .recap) ?? .standard
    }

    public mutating func addToLibrary(_ path: String) {
        if !library.contains(path) { library.append(path) }
    }

    /// Also takes the file off every desktop. The file itself and any lock screen copy are not touched.
    public mutating func forget(_ path: String) {
        library.removeAll { $0 == path }
        videos = videos.filter { $0.value != path }
        if panorama == path {
            panorama = nil
            // Otherwise the next panorama would start on this one's monitors only.
            panoramaDisplays = nil
        }
        lockScreen[path] = nil
    }

    /// The file moved: everything that used the old path uses the new one, which keeps the old one's
    /// place in the gallery. Its lock screen copy goes along only under the same file name: another name
    /// may be another video, and the copy would then show the wrong one.
    public mutating func replace(_ old: String, with new: String) {
        guard old != new else { return }
        library.removeAll { $0 == new }
        if let index = library.firstIndex(of: old) { library[index] = new } else { library.append(new) }
        videos = videos.mapValues { $0 == old ? new : $0 }
        if panorama == old { panorama = new }
        let isSameName = URL(fileURLWithPath: old).lastPathComponent == URL(fileURLWithPath: new).lastPathComponent
        if let copy = lockScreen.removeValue(forKey: old), isSameName, lockScreen[new] == nil { lockScreen[new] = copy }
    }

    public static func file(in support: URL) -> URL { support.appending(path: "settings.json") }

    /// A missing file gives empty settings. An unreadable one is moved aside, not overwritten.
    public static func load(from file: URL) -> AppSettings {
        guard let data = try? Data(contentsOf: file) else { return AppSettings() }
        if let settings = try? JSONDecoder().decode(AppSettings.self, from: data) { return settings }
        let aside = file.appendingPathExtension("bad")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: file, to: aside)
        return AppSettings()
    }

    public func save(to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(self).write(to: file, options: .atomic)
    }
}
