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
    /// The wallpaper store (`Index.plist`), which says what each monitor shows.
    public var store: URL { LockScreenChoices.store(besideAerials: catalog.root) }
    /// Our own copy of every added video, used to put back what the catalog loses.
    private var copies: URL { support.appending(path: "library") }
    private var index: URL { copies.appending(path: "index.json") }
    private func copy(_ id: String) -> URL { copies.appending(path: "\(id).mov") }
    private func copiedThumbnail(_ id: String) -> URL { copies.appending(path: "\(id).png") }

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

    /// Videos in the catalog, plus any we have a copy of that the catalog lost.
    public func videos() throws -> [Video] {
        let listed = try catalog.ours().map { Video(id: $0.id, name: $0.name) }
        let lost = try kept().filter { item in !listed.contains { $0.id == item.id } }
        return listed + lost
    }

    private func kept() throws -> [Video] {
        guard FileManager.default.fileExists(atPath: index.path) else { return [] }
        return try JSONDecoder().decode([Video].self, from: Data(contentsOf: index))
    }

    private func saveIndex(_ videos: [Video]) throws {
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        try JSONEncoder().encode(videos).write(to: index, options: .atomic)
    }

    /// Copies a catalog video into our folder. On APFS the copy shares the original's blocks.
    private func keep(_ video: Video) throws {
        let files = FileManager.default
        try files.createDirectory(at: copies, withIntermediateDirectories: true)
        for (source, target) in [(catalog.video(video.id), copy(video.id)),
                                 (catalog.thumbnail(video.id), copiedThumbnail(video.id))] {
            try? files.removeItem(at: target)
            try files.copyItem(at: source, to: target)
        }
        try saveIndex(kept().filter { $0.id != video.id } + [video])
    }

    /// Puts back entries and files the catalog no longer has, and keeps a copy of videos
    /// added before copies existed. Returns the restored videos. Does nothing without a catalog.
    @discardableResult
    public func restore() throws -> [Video] {
        try locked { try restoreLocked() }
    }

    private func restoreLocked() throws -> [Video] {
        let files = FileManager.default
        guard files.fileExists(atPath: catalog.manifest.path) else { return [] }
        let listed = try catalog.ours().map { Video(id: $0.id, name: $0.name) }
        var kept = try kept()

        for video in listed where !kept.contains(where: { $0.id == video.id }) {
            guard files.fileExists(atPath: catalog.video(video.id).path),
                  files.fileExists(atPath: catalog.thumbnail(video.id).path) else { continue }
            try keep(video)
            kept.append(video)
        }

        var restored: [Video] = []
        var backedUp = false
        for video in kept {
            let pairs = [(copy(video.id), catalog.video(video.id)),
                         (copiedThumbnail(video.id), catalog.thumbnail(video.id))]
            guard pairs.allSatisfy({ files.fileExists(atPath: $0.0.path) }) else { continue }
            let missingFiles = pairs.filter { !files.fileExists(atPath: $0.1.path) }
            let missingEntry = !listed.contains { $0.id == video.id }
            guard missingEntry || !missingFiles.isEmpty else { continue }

            if !backedUp {
                _ = try catalog.backUp(into: backups)
                backedUp = true
            }
            for (source, target) in missingFiles {
                try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try files.copyItem(at: source, to: target)
            }
            if missingEntry { try catalog.add(id: video.id, name: video.name) }
            restored.append(video)
        }
        if !restored.isEmpty { reload() }
        return restored
    }

    /// Where a conversion is, for showing progress.
    public enum Stage: Equatable, Sendable {
        /// Re-encoding; the share done when known.
        case converting(Double?)
        /// Repeating it to an hour.
        case looping
        /// Making the thumbnail and adding it to the catalog.
        case adding
    }

    /// Converts, pads and registers a video. Returns it with the folder holding the catalog backup.
    @discardableResult
    public func add(_ input: URL, name: String? = nil,
                    progress: @escaping @Sendable (Stage) -> Void = { _ in }) throws -> (video: Video, backup: URL) {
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
        progress(.converting(nil))
        try Encode.clip(input, to: clip) { progress(.converting($0)) }
        progress(.looping)
        try Pad.pad(clip, to: padded)
        progress(.adding)
        try Encode.thumbnail(clip, to: image)

        return try registerChecked(name, file: padded, thumbnail: image)
    }

    /// Registers a video already in the lock screen format (silent HEVC, padded), such as a
    /// scene's `lock.mov`, without converting it again.
    @discardableResult
    public func addPrepared(_ file: URL, name: String,
                            progress: @Sendable (Stage) -> Void = { _ in }) throws -> (video: Video, backup: URL) {
        let files = FileManager.default
        guard files.fileExists(atPath: file.path) else { throw ToolError("no such file: \(file.path)") }
        guard try !videos().contains(where: { $0.name == name }) else {
            throw ToolError("\"\(name)\" already exists; pick another name or remove it first")
        }
        let work = files.temporaryDirectory.appending(path: "vwall-\(UUID().uuidString)")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }
        let image = work.appending(path: "thumb.png")
        progress(.adding)
        try Encode.thumbnail(file, to: image)
        return try registerChecked(name, file: file, thumbnail: image)
    }

    private func registerChecked(_ name: String, file: URL, thumbnail: URL) throws -> (video: Video, backup: URL) {
        try locked {
            // Converting takes minutes, so check again now that nothing else can change the catalog.
            guard try !videos().contains(where: { $0.name == name }) else {
                throw ToolError("\"\(name)\" already exists; pick another name or remove it first")
            }
            let video = Video(id: UUID().uuidString, name: name)
            let backup = try catalog.backUp(into: backups)
            try register(video, file: file, thumbnail: thumbnail)
            reload()
            // If this fails the video still works, and the next restore() tries the copy again.
            try? keep(video)
            return (video, backup)
        }
    }

    @discardableResult
    public func remove(_ nameOrID: String) throws -> (video: Video, backup: URL) {
        try locked { try removeLocked(nameOrID) }
    }

    private func removeLocked(_ nameOrID: String) throws -> (video: Video, backup: URL) {
        guard let video = try videos().first(where: { $0.name == nameOrID || $0.id == nameOrID }) else {
            throw ToolError("there is no added video called \"\(nameOrID)\"")
        }
        let backup = try catalog.backUp(into: backups)
        try forget(video)
        reload()
        return (video, backup)
    }

    /// Deletes our copy, then the catalog entry and files. The caller backs up first.
    private func forget(_ video: Video) throws {
        // Forget our copy first, so a failure cannot bring the video back later.
        try saveIndex(kept().filter { $0.id != video.id })
        try? FileManager.default.removeItem(at: copy(video.id))
        try? FileManager.default.removeItem(at: copiedThumbnail(video.id))
        try catalog.remove(id: video.id)
    }

    /// Throws, without changing anything, if the lock screen cannot be chosen per monitor now.
    public func checkLockScreenChoice() throws {
        try LockScreenEdit.check(Data(contentsOf: store))
    }

    /// Shows one of our videos on the lock screen of each monitor in `displays`, on every Space of
    /// that monitor. Backs up the store and the catalog first. Returns the backup folder.
    @discardableResult
    public func chooseLockScreen(_ id: String, displays: [String], spacesByDisplay: [String: [String]]?) throws -> URL {
        try locked {
            guard try catalog.ours().contains(where: { $0.id == id }) else {
                throw ToolError("that lock screen video is no longer in the catalog")
            }
            var data = try Data(contentsOf: store)
            for display in displays {
                data = try LockScreenEdit.choosing(id, on: display, spacesByDisplay: spacesByDisplay, in: data)
            }
            let backup = try catalog.backUp(into: backups, also: [store])
            try data.write(to: store, options: .atomic)
            // The agent reads the store when it starts.
            reload()
            return backup
        }
    }

    /// Deletes those of `removable` (videos that can be converted again) that no lock screen,
    /// Space or monitor in the store uses. Does nothing if the store cannot be read.
    @discardableResult
    public func removeUnused(_ removable: Set<String>) throws -> [Video] {
        try locked {
            guard let data = try? Data(contentsOf: store),
                  let used = LockScreenEdit.referencedAssets(in: data) else { return [] }
            let unused = try videos().filter { removable.contains($0.id) && !used.contains($0.id) }
            guard !unused.isEmpty else { return [] }
            _ = try catalog.backUp(into: backups, also: [store])
            for video in unused { try forget(video) }
            reload()
            return unused
        }
    }

    /// Copies the files into the catalog and adds the entry. The caller backs up first.
    private func register(_ video: Video, file: URL, thumbnail: URL) throws {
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

    /// Runs `work` holding an exclusive lock shared by every process using this library (the app
    /// and vwall), so their read-modify-write changes to the catalog and our copies cannot interleave.
    func locked<T>(_ work: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        let descriptor = open(support.appending(path: "catalog.lock").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else {
            throw ToolError("could not open the catalog lock: \(String(cString: strerror(errno)))")
        }
        // Closing the file releases the lock.
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else {
            throw ToolError("could not lock the catalog: \(String(cString: strerror(errno)))")
        }
        return try work()
    }

    /// True when at least one of our custom catalog videos is currently referenced in `Index.plist`
    /// (whether added through the app or `vwall`), or when our catalog has custom videos and the
    /// store cannot be read.
    public func hasActiveLockScreenVideo() -> Bool {
        guard let ours = try? catalog.ours(), !ours.isEmpty else { return false }
        guard let data = try? Data(contentsOf: store),
              let used = LockScreenEdit.referencedAssets(in: data) else { return true }
        return ours.contains { used.contains($0.id) }
    }

    /// Restarts the wallpaper daemons under the shared catalog lock when at least one of our custom
    /// videos is active on a lock screen. Returns true when a reload was triggered.
    @discardableResult
    public func reloadIfActive() -> Bool {
        (try? locked {
            guard hasActiveLockScreenVideo() else { return false }
            reload()
            return true
        }) ?? false
    }

    public func reload() {
        guard reloadsDaemons else { return }
        // killall reports failure when a process is not running, which is fine here.
        try? Encode.run("killall", ["WallpaperAgent", "WallpaperAerialsExtension"])
    }
}
