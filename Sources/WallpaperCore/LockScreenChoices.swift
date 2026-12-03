import Foundation

/// Reads which wallpaper each monitor has selected, which is what its lock screen shows
/// (docs/report.md section 6). Read only: `Index.plist` is never written.
public struct LockScreenChoices: Equatable, Sendable {
    /// Display UUID to the asset ID selected on each saved Space. An empty string stands for a
    /// wallpaper that is not an aerial video.
    public let bySpace: [String: [String]]

    /// Assets selected on at least one Space of the monitor.
    public func assets(on display: String) -> Set<String> {
        Set(bySpace[display] ?? [])
    }

    /// Whether every saved Space of the monitor has this asset.
    public func isOnEverySpace(_ asset: String, display: String) -> Bool {
        assets(on: display) == [asset]
    }

    /// Where the store sits relative to the aerials folder.
    public static func store(besideAerials root: URL) -> URL {
        root.deletingLastPathComponent().appending(path: "Store/Index.plist")
    }

    /// Which Spaces belong to which monitor, from the `SpacesDisplayConfiguration` value of the
    /// `com.apple.spaces` preferences. The store alone does not say. The monitor listed as "Main"
    /// is `main`; if it is the only one with Spaces, they are shared by every monitor.
    public static func spaces(configuration: Any?, main: String, displays: [String]) -> [String: [String]]? {
        guard let management = (configuration as? [String: Any])?["Management Data"] as? [String: Any],
              let monitors = management["Monitors"] as? [[String: Any]]
        else { return nil }
        var result: [String: [String]] = [:]
        for monitor in monitors {
            guard let identifier = monitor["Display Identifier"] as? String,
                  let spaces = monitor["Spaces"] as? [[String: Any]]
            else { continue }
            result[identifier == "Main" ? main : identifier] = spaces.compactMap { $0["uuid"] as? String }
        }
        if result.count == 1, let shared = result[main] {
            for display in displays { result[display] = shared }
        }
        return result.isEmpty ? nil : result
    }

    /// Nil when the data is not a wallpaper store we understand. Without `spacesByDisplay`, only
    /// Spaces that name a monitor count for it.
    public init?(plist data: Data, displays: [String], spacesByDisplay: [String: [String]]? = nil) {
        guard let root = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        else { return nil }
        let spaces = (root["Spaces"] as? [String: Any] ?? [:]).compactMapValues { $0 as? [String: Any] }
        // Inferred, not observed: a desktop choice here would apply to everything.
        let everywhere = Self.asset(root["AllSpacesAndDisplays"])
        let global = root["Displays"] as? [String: Any] ?? [:]

        var result: [String: [String]] = [:]
        for display in displays {
            if let everywhere {
                result[display] = [everywhere]
                continue
            }
            let fallback = Self.asset(global[display]) ?? Self.asset(root["SystemDefault"])
            func named(_ space: [String: Any]) -> Any? { (space["Displays"] as? [String: Any])?[display] }
            var found: [String]
            if let own = spacesByDisplay?[display] {
                // A Space with nothing saved yet shows the monitor's general choice.
                found = own.compactMap { id in
                    spaces[id].flatMap { Self.asset(named($0)) ?? Self.asset($0["Default"]) } ?? fallback
                }
            } else {
                found = spaces.values.compactMap { Self.asset(named($0)) }
            }
            if found.isEmpty, let fallback { found = [fallback] }
            if !found.isEmpty { result[display] = found }
        }
        guard !result.isEmpty || displays.isEmpty else { return nil }
        bySpace = result
    }

    /// The desktop (or linked) choice of one entry, or nil if it has none.
    private static func asset(_ entry: Any?) -> String? {
        guard let entry = entry as? [String: Any],
              let slot = (entry["Desktop"] ?? entry["Linked"]) as? [String: Any],
              let content = slot["Content"] as? [String: Any],
              let choice = (content["Choices"] as? [[String: Any]])?.first
        else { return nil }
        guard let blob = choice["Configuration"] as? Data,
              let configuration = (try? PropertyListSerialization.propertyList(from: blob, format: nil)) as? [String: Any]
        else { return "" }
        return configuration["assetID"] as? String ?? ""
    }
}
