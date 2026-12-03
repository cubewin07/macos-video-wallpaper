import Foundation

/// The user's Aerials catalog. Only entries in our own category are ever changed or removed.
public struct Catalog: Sendable {
    public static let category = "7E57CA7E-0000-4000-8000-000000000001"
    static let subcategory = "7E57CA7E-0000-4000-8000-000000000002"
    public static let title = "My Videos"

    public let root: URL
    public init(root: URL) { self.root = root }
    public var manifest: URL { root.appending(path: "manifest/entries.json") }
    public func video(_ id: String) -> URL { root.appending(path: "videos/\(id).mov") }
    public func thumbnail(_ id: String) -> URL { root.appending(path: "thumbnails/\(id).png") }

    func load() throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: manifest))
        guard let json = object as? [String: Any],
              json["assets"] is [[String: Any]], json["categories"] is [[String: Any]]
        else { throw ToolError("unrecognised entries.json layout; nothing was changed") }
        return json
    }

    public func ours() throws -> [(id: String, name: String)] {
        let assets = try load()["assets"] as! [[String: Any]]
        return assets.compactMap { asset in
            guard (asset["categories"] as? [String])?.contains(Self.category) == true,
                  let id = asset["id"] as? String else { return nil }
            return (id, asset["accessibilityLabel"] as? String ?? id)
        }
    }

    /// Asset ID to display name for every entry, Apple's and other apps' included.
    public func names() throws -> [String: String] {
        let assets = try load()["assets"] as! [[String: Any]]
        return Dictionary(assets.compactMap { asset in
            guard let id = asset["id"] as? String else { return nil }
            return (id, asset["accessibilityLabel"] as? String ?? id)
        }, uniquingKeysWith: { first, _ in first })
    }

    /// Copies `entries.json`, and each of `also` that exists, into a new timestamped folder.
    public func backUp(into directory: URL, also: [URL] = []) throws -> URL {
        let formatter = DateFormatter()
        // Fixed, so names sort by time whatever the user's calendar and digits are.
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let folder = directory.appending(path: formatter.string(from: Date()))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: manifest, to: folder.appending(path: "entries.json"))
        for file in also where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.copyItem(at: file, to: folder.appending(path: file.lastPathComponent))
        }
        return folder
    }

    private func save(_ json: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: manifest, options: .atomic)
    }

    /// Rebuilds our category around its first remaining asset, or drops it when empty.
    private func refreshCategory(_ json: inout [String: Any]) {
        var categories = json["categories"] as! [[String: Any]]
        categories.removeAll { $0["id"] as? String == Self.category }
        let assets = json["assets"] as! [[String: Any]]
        let first = assets.first { ($0["categories"] as? [String])?.contains(Self.category) == true }
        if let id = first?["id"] as? String, let preview = first?["previewImage"] as? String {
            var entry: [String: Any] = [
                "id": Self.category, "localizedNameKey": Self.title, "localizedDescriptionKey": Self.title,
                "preferredOrder": 0, "previewImage": preview, "representativeAssetID": id,
            ]
            var sub = entry
            sub["id"] = Self.subcategory
            entry["subcategories"] = [sub]
            categories.append(entry)
        }
        json["categories"] = categories
    }

    public func add(id: String, name: String) throws {
        var json = try load()
        var assets = json["assets"] as! [[String: Any]]
        let short = String(id.prefix(8))
        assets.append([
            "id": id, "accessibilityLabel": name, "localizedNameKey": name,
            "categories": [Self.category], "subcategories": [Self.subcategory],
            "includeInShuffle": false, "showInTopLevel": true, "preferredOrder": assets.count,
            "pointsOfInterest": ["0": "VWALL_\(short)_0"], "shotID": "VWALL_\(short)",
            "previewImage": thumbnail(id).absoluteString, "url-4K-SDR-240FPS": video(id).absoluteString,
        ])
        json["assets"] = assets
        refreshCategory(&json)
        try save(json)
    }

    public func remove(id: String) throws {
        var json = try load()
        var assets = json["assets"] as! [[String: Any]]
        assets.removeAll { $0["id"] as? String == id }
        json["assets"] = assets
        refreshCategory(&json)
        try save(json)
        try? FileManager.default.removeItem(at: video(id))
        try? FileManager.default.removeItem(at: thumbnail(id))
    }
}
