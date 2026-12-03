import Foundation

/// Adds and removes lock screen videos. Shared by `vwall` and the app.
public struct Library: Sendable {
    public struct Video: Sendable, Equatable, Codable {
        public let id: String
        public let name: String
    }

    public let catalog: Catalog
    /// Our own folder under Application Support.
    public let support: URL
    /// False when working on a copy of the catalog, so the real wallpaper daemons are left alone.
    let reloadsDaemons: Bool

    public var backups: URL { support.appending(path: "backups") }

    public init(catalog: Catalog, support: URL, reloadsDaemons: Bool) {
        self.catalog = catalog
        self.support = support
        self.reloadsDaemons = reloadsDaemons
    }

    /// `VWALL_ROOT` points at a copy of the aerials folder for safe testing.
    public static func standard(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Library {
        if let path = environment["VWALL_ROOT"] {
            let root = URL(fileURLWithPath: path)
            return Library(catalog: Catalog(root: root), support: root, reloadsDaemons: false)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Library(catalog: Catalog(root: base.appending(path: "com.apple.wallpaper/aerials")),
                       support: base.appending(path: "macos-video-wallpaper"), reloadsDaemons: true)
    }

    public func videos() throws -> [Video] {
        try catalog.ours().map { Video(id: $0.id, name: $0.name) }
    }

    /// Converts, pads and registers a video. Returns it with the folder holding the catalog backup.
    @discardableResult
    public func add(_ input: URL, name: String? = nil) throws -> (video: Video, backup: URL) {
        let files = FileManager.default
        guard files.fileExists(atPath: input.path) else { throw ToolError("no such file: \(input.path)") }
        let name = name ?? input.deletingPathExtension().lastPathComponent
        guard try !videos().contains(where: { $0.name == name }) else {
            throw ToolError("\"\(name)\" already exists; pick another name or remove it first")
        }

        let work = files.temporaryDirectory.appending(path: "vwall-\(UUID().uuidString)")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }
        let clip = work.appending(path: "clip.mov")
        let padded = work.appending(path: "padded.mov")
        let image = work.appending(path: "thumb.png")
        try Encode.clip(input, to: clip)
        try Pad.pad(clip, to: padded)
        try Encode.thumbnail(clip, to: image)

        let video = Video(id: UUID().uuidString, name: name)
        let backup = try catalog.backUp(into: backups)
        try register(video, file: padded, thumbnail: image)
        reload()
        return (video, backup)
    }

    @discardableResult
    public func remove(_ nameOrID: String) throws -> (video: Video, backup: URL) {
        guard let video = try videos().first(where: { $0.name == nameOrID || $0.id == nameOrID }) else {
            throw ToolError("there is no added video called \"\(nameOrID)\"")
        }
        let backup = try catalog.backUp(into: backups)
        try catalog.remove(id: video.id)
        reload()
        return (video, backup)
    }

    /// Copies the files into the catalog and adds the entry. The caller backs up first.
    func register(_ video: Video, file: URL, thumbnail: URL) throws {
        let files = FileManager.default
        do {
            for folder in ["videos", "thumbnails"] {
                try files.createDirectory(at: catalog.root.appending(path: folder), withIntermediateDirectories: true)
            }
            try files.copyItem(at: file, to: catalog.video(video.id))
            try files.copyItem(at: thumbnail, to: catalog.thumbnail(video.id))
            try catalog.add(id: video.id, name: video.name)
        } catch {
            try? files.removeItem(at: catalog.video(video.id))
            try? files.removeItem(at: catalog.thumbnail(video.id))
            throw error
        }
    }

    func reload() {
        guard reloadsDaemons else { return }
        // killall reports failure when a process is not running, which is fine here.
        try? Encode.run("killall", ["WallpaperAgent", "WallpaperAerialsExtension"])
    }
}
