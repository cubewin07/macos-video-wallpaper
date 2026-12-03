import Foundation

/// Which video plays on which monitor. Monitors are identified by their display UUID,
/// so a choice is kept while a monitor is unplugged.
public struct DesktopSettings: Codable, Equatable, Sendable {
    /// Display UUID to video file path.
    public var videos: [String: String]

    public init(videos: [String: String] = [:]) { self.videos = videos }

    public static func file(in support: URL) -> URL { support.appending(path: "settings.json") }

    /// A missing file gives empty settings. An unreadable one is moved aside, not overwritten.
    public static func load(from file: URL) -> DesktopSettings {
        guard let data = try? Data(contentsOf: file) else { return DesktopSettings() }
        if let settings = try? JSONDecoder().decode(DesktopSettings.self, from: data) { return settings }
        let aside = file.appendingPathExtension("bad")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: file, to: aside)
        return DesktopSettings()
    }

    public func save(to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(self).write(to: file, options: .atomic)
    }
}
