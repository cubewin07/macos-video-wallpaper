import Foundation

/// A wallpaper scene: one or more videos with how to play them, stored as a folder
/// `<Name>.wallpaperscene` holding `scene.json` and, usually, the media files.
///
/// Schema version 1. A file with a newer `format` is refused rather than half read.
public struct WallpaperScene: Codable, Equatable, Sendable {
    public static let format = 1
    public static let fileExtension = "wallpaperscene"
    public static let manifestName = "scene.json"

    /// Schema version this file was written with.
    public var format: Int
    /// Stays the same when the scene is renamed, moved or shared.
    public var id: String
    public var name: String
    /// Free words for finding and mixing scenes: "calm", "night", "rain"…
    public var tags: [String]
    /// At least one. Which plays when is decided by `DayScenes` (issue #10) and evening
    /// lighting; otherwise the `any` variant plays, or the first one.
    public var variants: [Variant]
    /// A lock screen–ready `.mov` (silent HEVC, padded) shipped with the scene, so it need not
    /// be converted again. Relative to the scene folder.
    public var lockScreenVideo: String?
    /// Dev weather effect mapping (issue #14), read by `DevWeather.Mapping`.
    public var effects: JSONValue?
    /// Widget theme (issue #16). Not read yet; kept as written.
    public var widgetTheme: JSONValue?

    public init(id: String = UUID().uuidString, name: String, tags: [String] = [], variants: [Variant],
                lockScreenVideo: String? = nil, effects: JSONValue? = nil, widgetTheme: JSONValue? = nil) {
        format = WallpaperScene.format
        self.id = id
        self.name = name
        self.tags = tags
        self.variants = variants
        self.lockScreenVideo = lockScreenVideo
        self.effects = effects
        self.widgetTheme = widgetTheme
    }

    public struct Variant: Codable, Equatable, Sendable {
        /// `any`, `dawn`, `day`, `dusk`, `night` or `rain`. Kept as text so a newer kind
        /// reads as a warning, not a broken file.
        public var kind: String
        /// Relative to the scene folder, or an absolute path to a file kept elsewhere
        /// (such a scene works on this Mac but cannot be shared as is).
        public var video: String
        /// The part of the video that loops; the whole video when absent.
        public var loop: Loop?
        /// The point of the picture to keep in view when the monitor's shape crops it,
        /// from (0, 0) top left to (1, 1) bottom right. The centre when absent.
        public var focus: Focus?

        public init(kind: String = Variant.any, video: String, loop: Loop? = nil, focus: Focus? = nil) {
            self.kind = kind
            self.video = video
            self.loop = loop
            self.focus = focus
        }

        public static let any = "any"
        public static let kinds = [any, "dawn", "day", "dusk", "night", "rain"]
    }

    /// Seconds from the start of the video.
    public struct Loop: Codable, Equatable, Sendable {
        public var start: Double
        public var end: Double
        public init(start: Double, end: Double) { self.start = start; self.end = end }
        public var duration: Double { end - start }
    }

    public struct Focus: Codable, Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
        public static let center = Focus(x: 0.5, y: 0.5)
    }

    /// The variant that plays when no other is asked for: `any`, else the first.
    public var current: Variant? { variants.first { $0.kind == Variant.any } ?? variants.first }

    /// Optional keys may be missing; `format` and the rest may not.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        format = try values.decode(Int.self, forKey: .format)
        guard format <= WallpaperScene.format else {
            throw ToolError("this scene uses format \(format); this version reads up to \(WallpaperScene.format)")
        }
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
        variants = try values.decode([Variant].self, forKey: .variants)
        lockScreenVideo = try values.decodeIfPresent(String.self, forKey: .lockScreenVideo)
        effects = try values.decodeIfPresent(JSONValue.self, forKey: .effects)
        widgetTheme = try values.decodeIfPresent(JSONValue.self, forKey: .widgetTheme)
    }
}

// MARK: - Files

extension WallpaperScene {
    /// Whether a path names a scene folder (by its extension).
    public static func isBundle(_ url: URL) -> Bool { url.pathExtension.lowercased() == fileExtension }

    public static func load(from bundle: URL) throws -> WallpaperScene {
        let manifest = bundle.appending(path: manifestName)
        let data: Data
        do {
            data = try Data(contentsOf: manifest)
        } catch {
            throw ToolError("no \(manifestName) in \(bundle.path)")
        }
        do {
            return try JSONDecoder().decode(WallpaperScene.self, from: data)
        } catch let error as ToolError {
            throw error
        } catch {
            throw ToolError("\(manifest.path) is not a valid scene: \(WallpaperScene.describe(error))")
        }
    }

    /// Writes `scene.json`, creating the folder if needed. Media files are the caller's.
    public func save(to bundle: URL) throws {
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(self).write(to: bundle.appending(path: WallpaperScene.manifestName), options: .atomic)
    }

    /// Where a path in the scene points: inside the folder, or absolute.
    public static func resolve(_ path: String, in bundle: URL) -> URL {
        path.hasPrefix("/") ? URL(fileURLWithPath: path) : bundle.appending(path: path)
    }

    private static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        switch error {
        case .keyNotFound(let key, let context):
            return "missing \"\((context.codingPath + [key]).map(\.stringValue).joined(separator: "."))\""
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            let at = context.codingPath.map(\.stringValue).joined(separator: ".")
            return at.isEmpty ? context.debugDescription : "\(at): \(context.debugDescription)"
        @unknown default:
            return "\(error)"
        }
    }
}

// MARK: - Validation

extension WallpaperScene {
    public struct Problem: Equatable, Sendable, CustomStringConvertible {
        /// Errors stop the scene from playing; warnings do not.
        public let isError: Bool
        public let message: String
        public var description: String { "\(isError ? "error" : "warning"): \(message)" }

        static func error(_ message: String) -> Problem { Problem(isError: true, message: message) }
        static func warning(_ message: String) -> Problem { Problem(isError: false, message: message) }
    }

    /// Checks the manifest against itself and the folder's files. Does not open the videos;
    /// `SceneMedia.check` does that.
    public func validate(in bundle: URL) -> [Problem] {
        var problems: [Problem] = []
        if id.trimmingCharacters(in: .whitespaces).isEmpty { problems.append(.error("the id is empty")) }
        if name.trimmingCharacters(in: .whitespaces).isEmpty { problems.append(.error("the name is empty")) }
        if variants.isEmpty { problems.append(.error("there are no variants")) }

        var seen: Set<String> = []
        for (index, variant) in variants.enumerated() {
            let label = "variant \(index + 1) (\(variant.kind))"
            if !Variant.kinds.contains(variant.kind) {
                problems.append(.warning("\(label): unknown kind; expected one of \(Variant.kinds.joined(separator: ", "))"))
            }
            if !seen.insert(variant.kind).inserted {
                problems.append(.error("\(label): another variant has the same kind"))
            }
            problems += checkFile(variant.video, "\(label) video", in: bundle)
            if let loop = variant.loop {
                if loop.start < 0 || !loop.start.isFinite || !loop.end.isFinite {
                    problems.append(.error("\(label): the loop must start at 0 seconds or later"))
                } else if loop.duration < 0.5 {
                    problems.append(.error("\(label): the loop must end at least half a second after it starts"))
                }
            }
            if let focus = variant.focus, !(0...1).contains(focus.x) || !(0...1).contains(focus.y) {
                problems.append(.error("\(label): focus x and y must be between 0 and 1"))
            }
        }
        if let lockScreenVideo {
            problems += checkFile(lockScreenVideo, "lock screen video", in: bundle)
        }
        return problems
    }

    private func checkFile(_ path: String, _ label: String, in bundle: URL) -> [Problem] {
        if path.isEmpty { return [.error("\(label): no file given")] }
        let url = WallpaperScene.resolve(path, in: bundle)
        var problems: [Problem] = []
        if path.hasPrefix("/") {
            problems.append(.warning("\(label) is outside the scene folder, so the scene cannot be shared as is"))
        } else {
            let inside = bundle.standardizedFileURL.path + "/"
            if !url.standardizedFileURL.path.hasPrefix(inside) {
                return [.error("\(label): \"\(path)\" points outside the scene folder; use an absolute path for that")]
            }
        }
        if !FileManager.default.fileExists(atPath: url.path) {
            problems.append(.error("\(label): \(url.path) not found"))
        }
        return problems
    }
}

// MARK: - Free-form JSON

/// Any JSON value, kept as written, for parts of the scene this version does not read yet.
public enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null }
        else if let bool = try? value.decode(Bool.self) { self = .bool(bool) }
        else if let number = try? value.decode(Double.self) { self = .number(number) }
        else if let string = try? value.decode(String.self) { self = .string(string) }
        else if let array = try? value.decode([JSONValue].self) { self = .array(array) }
        else { self = .object(try value.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case .bool(let bool): try value.encode(bool)
        case .number(let number): try value.encode(number)
        case .string(let string): try value.encode(string)
        case .array(let array): try value.encode(array)
        case .object(let object): try value.encode(object)
        }
    }
}
