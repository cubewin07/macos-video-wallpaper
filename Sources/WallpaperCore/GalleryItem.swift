import Foundation

/// One video in the gallery: a file of the user's, a lock screen video, or both.
public struct GalleryItem: Identifiable, Equatable, Sendable {
    /// Nil for a lock screen video that has no known source file (for example added with vwall).
    public let path: String?
    public let lockID: String?
    public let name: String
    /// Display UUIDs whose desktop plays this file.
    public let displays: [String]
    /// Spread across the monitors in `displays`; false while none of the chosen ones is connected.
    public var isPanorama = false

    public var id: String { path ?? "lock:\(lockID ?? "")" }
}

extension AppSettings {
    /// `connected` lists the monitors now attached, to tell which ones a panorama covers.
    public func gallery(lockVideos: [Library.Video], connected: [String] = []) -> [GalleryItem] {
        let spanned = spannedDisplays(connected: connected)
        var paths = library
        // Choices saved before the gallery existed are not in `library`.
        for path in videos.values.sorted() where !paths.contains(path) { paths.append(path) }
        if let panorama, !paths.contains(panorama) { paths.append(panorama) }

        var claimed: Set<String> = []
        let files = paths.map { path in
            let lockID = lockScreen[path].flatMap { id in lockVideos.contains { $0.id == id } ? id : nil }
            if let lockID { claimed.insert(lockID) }
            // Monitors under a panorama show it, not their own video.
            let displays = path == panorama ? spanned
                : videos.filter { $0.value == path && !spanned.contains($0.key) }.map(\.key).sorted()
            return GalleryItem(path: path, lockID: lockID,
                               name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent,
                               displays: displays, isPanorama: path == panorama && !spanned.isEmpty)
        }
        let others = lockVideos.filter { !claimed.contains($0.id) }.map {
            GalleryItem(path: nil, lockID: $0.id, name: $0.name, displays: [])
        }
        return files + others
    }
}
