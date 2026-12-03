import Foundation

/// Changes which aerial a monitor's lock screen shows, by editing the wallpaper store
/// (`Index.plist`) the way System Settings leaves it: the monitor's `Desktop` choice on each
/// of its Spaces, and its general choice. Everything else in the store is kept as it was.
public enum LockScreenEdit {
    static let provider = "com.apple.wallpaper.choice.aerials"

    /// Throws when the store cannot be changed per monitor.
    public static func check(_ data: Data) throws {
        _ = try root(of: data)
    }

    /// The store with `asset` chosen for `display`. `spacesByDisplay` is the Space list from
    /// `LockScreenChoices.spaces`; without it, the Spaces that already name the monitor change.
    public static func choosing(_ asset: String, on display: String, spacesByDisplay: [String: [String]]?,
                                in data: Data, now: Date = Date()) throws -> Data {
        var root = try root(of: data)
        let blob = try PropertyListSerialization.data(fromPropertyList: ["assetID": asset], format: .binary, options: 0)

        var general = root["Displays"] as? [String: Any] ?? [:]
        general[display] = chosen(general[display] ?? root["SystemDefault"], blob, now)
        root["Displays"] = general
        // Settings also makes the latest choice the one a newly connected monitor starts with.
        if root["SystemDefault"] != nil { root["SystemDefault"] = chosen(root["SystemDefault"], blob, now) }

        var spaces = root["Spaces"] as? [String: Any] ?? [:]
        let own = spacesByDisplay?[display] ?? spaces.keys.filter { id in
            ((spaces[id] as? [String: Any])?["Displays"] as? [String: Any])?[display] != nil
        }
        for id in own {
            // A Space never saved shows the monitor's general choice, set above.
            guard var space = spaces[id] as? [String: Any] else { continue }
            var named = space["Displays"] as? [String: Any] ?? [:]
            named[display] = chosen(named[display] ?? space["Default"] ?? general[display], blob, now)
            space["Displays"] = named
            // Settings also updates the Space's default; only do so when no other monitor shares the Space.
            if let spacesByDisplay, spacesByDisplay.values.filter({ $0.contains(id) }).count == 1 {
                space["Default"] = chosen(space["Default"] ?? named[display], blob, now)
            }
            spaces[id] = space
        }
        if !spaces.isEmpty { root["Spaces"] = spaces }
        return try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    /// Every asset ID chosen anywhere in the store: any monitor, connected or not, any Space and
    /// slot. Nil if the store cannot be read, so nothing is taken to be unused by mistake.
    public static func referencedAssets(in data: Data) -> Set<String>? {
        guard let root = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        else { return nil }
        var found = Set<String>()
        func walk(_ value: Any) {
            if let dictionary = value as? [String: Any] {
                if let blob = dictionary["Configuration"] as? Data,
                   let configuration = (try? PropertyListSerialization.propertyList(from: blob, format: nil)) as? [String: Any],
                   let id = configuration["assetID"] as? String {
                    found.insert(id)
                }
                dictionary.values.forEach(walk)
            } else if let array = value as? [Any] {
                array.forEach(walk)
            }
        }
        walk(root)
        return found
    }

    private static func root(of data: Data) throws -> [String: Any] {
        guard let root = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              root["Displays"] != nil || root["Spaces"] != nil || root["SystemDefault"] != nil
        else { throw ToolError("the wallpaper settings file has an unknown layout; nothing was changed") }
        if let everywhere = root["AllSpacesAndDisplays"] as? [String: Any],
           everywhere["Desktop"] != nil || everywhere["Linked"] != nil {
            throw ToolError("\"Show on all Spaces\" is on in System Settings > Wallpaper, so every monitor shares one wallpaper. Turn it off there, then try again.")
        }
        return root
    }

    /// A copy of `entry` (or a new one) whose desktop slot shows the aerial.
    private static func chosen(_ entry: Any?, _ blob: Data, _ now: Date) -> [String: Any] {
        var entry = entry as? [String: Any] ?? ["Type": "individual"]
        let key = entry["Desktop"] == nil && entry["Linked"] != nil ? "Linked" : "Desktop"
        var slot = entry[key] as? [String: Any] ?? [:]
        // "$null" is how the store writes an empty value.
        var content = slot["Content"] as? [String: Any] ?? ["Shuffle": "$null", "EncodedOptionValues": "$null"]
        content["Choices"] = [["Provider": provider, "Files": [Any](), "Configuration": blob]]
        slot["Content"] = content
        slot["LastSet"] = now
        entry[key] = slot
        return entry
    }
}
