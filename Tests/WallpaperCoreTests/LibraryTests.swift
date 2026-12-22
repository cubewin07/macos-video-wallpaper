import Foundation
import Testing
@testable import WallpaperCore

/// Runs against a throwaway catalog; the real one is never touched.
struct LibraryTests {
    let root: URL
    let library: Library
    let video = Library.Video(id: "AAAA0000-0000-4000-8000-000000000000", name: "rain")
    private let files = FileManager.default

    init() throws {
        root = files.temporaryDirectory.appending(path: "vwall-tests-\(UUID().uuidString)")
        library = Library(catalog: Catalog(root: root), support: root.appending(path: "support"),
                          reloadsDaemons: false)
        try files.createDirectory(at: root.appending(path: "manifest"), withIntermediateDirectories: true)
        try writeAppleCatalog()
        // A video added by an earlier version: in the catalog, with no kept copy yet.
        for folder in ["videos", "thumbnails"] {
            try files.createDirectory(at: root.appending(path: folder), withIntermediateDirectories: true)
        }
        try Data("movie".utf8).write(to: library.catalog.video(video.id))
        try Data("image".utf8).write(to: library.catalog.thumbnail(video.id))
        try library.catalog.add(id: video.id, name: video.name)
    }

    /// What a catalog refresh leaves behind: Apple's entries only.
    private func writeAppleCatalog() throws {
        let json = #"{"assets":[{"id":"APPLE","categories":["C"]}],"categories":[{"id":"C"}]}"#
        try Data(json.utf8).write(to: library.catalog.manifest)
    }

    private func appleAssetIsPresent() throws -> Bool {
        let assets = try library.catalog.load()["assets"] as! [[String: Any]]
        return assets.contains { $0["id"] as? String == "APPLE" }
    }

    @Test func restoresALostEntryAndFile() throws {
        #expect(try library.restore().isEmpty)
        try writeAppleCatalog()
        try files.removeItem(at: library.catalog.video(video.id))

        #expect(try library.restore() == [video])
        #expect(try library.catalog.ours().map(\.id) == [video.id])
        #expect(try Data(contentsOf: library.catalog.video(video.id)) == Data("movie".utf8))
        #expect(try appleAssetIsPresent())
        #expect(try library.restore().isEmpty)
    }

    /// The app's launch restore, its gallery and vwall all change the catalog at the same time.
    @Test func changesUnderTheLockDoNotInterleave() throws {
        let counter = root.appending(path: "counter")
        try Data("0".utf8).write(to: counter)
        let library = library
        DispatchQueue.concurrentPerform(iterations: 20) { _ in
            try? library.locked {
                let value = Int(String(decoding: try Data(contentsOf: counter), as: UTF8.self)) ?? 0
                usleep(2_000)
                try Data("\(value + 1)".utf8).write(to: counter)
            }
        }
        #expect(String(decoding: try Data(contentsOf: counter), as: UTF8.self) == "20")
    }

    @Test func backupNamesIgnoreTheUsersCalendar() throws {
        let folder = try library.catalog.backUp(into: root.appending(path: "backups"))
        #expect(folder.lastPathComponent.wholeMatch(of: /20\d{6}-\d{6}-\d{3}/) != nil)
    }

    @Test func powerPausesFollowConditionsAndSettings() {
        var settings = AppSettings()
        let cool = PowerConditions(onBattery: false, thermalState: .fair)
        #expect(settings.powerPauses(cool).isEmpty)
        #expect(settings.powerPauses(PowerConditions(onBattery: true, thermalState: .nominal)) == [.battery])
        #expect(settings.powerPauses(PowerConditions(onBattery: false, thermalState: .serious)) == [.heat])
        #expect(settings.powerPauses(PowerConditions(onBattery: true, thermalState: .critical)) == [.battery, .heat])

        settings.pausesOnBattery = false
        settings.pausesWhenHot = false
        #expect(settings.powerPauses(PowerConditions(onBattery: true, thermalState: .critical)).isEmpty)
    }

    @Test func settingsWithoutPowerKeysPauseByDefault() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"videos":{}}"#.utf8))
        #expect(settings.pausesOnBattery && settings.pausesWhenHot && settings.pausesWhenCovered && !settings.showsInDock)
    }

    @Test func movedFileIsReplacedEverywhere() {
        var settings = AppSettings(videos: ["A": "/old/a.mov", "B": "/v/b.mov"], library: ["/old/a.mov", "/v/b.mov"],
                                   lockScreen: ["/old/a.mov": "ID"], panorama: "/old/a.mov")
        settings.addToLibrary("/new/a.mov")
        settings.replace("/old/a.mov", with: "/new/a.mov")
        #expect(settings.library == ["/new/a.mov", "/v/b.mov"])
        #expect(settings.videos == ["A": "/new/a.mov", "B": "/v/b.mov"])
        #expect(settings.panorama == "/new/a.mov")
        #expect(settings.lockScreen == ["/new/a.mov": "ID"])

        let before = settings
        settings.replace("/v/b.mov", with: "/v/b.mov")
        #expect(settings == before)
    }

    @Test func anotherVideoDoesNotInheritTheLockScreenCopy() {
        var settings = AppSettings(videos: ["A": "/old/a.mov"], library: ["/old/a.mov"], lockScreen: ["/old/a.mov": "ID"])
        settings.replace("/old/a.mov", with: "/new/other.mov")
        #expect(settings.videos == ["A": "/new/other.mov"])
        #expect(settings.lockScreen.isEmpty)
    }

    @Test func removedVideoStaysRemoved() throws {
        try library.restore()
        try library.remove("rain")

        #expect(try library.restore().isEmpty)
        #expect(try library.videos().isEmpty)
        #expect(try appleAssetIsPresent())
    }

    @Test func settingsSurviveASaveAndBadFilesAreKept() throws {
        let file = AppSettings.file(in: library.support)
        let settings = AppSettings(videos: ["DISPLAY": "/tmp/a.mov"])
        try settings.save(to: file)
        #expect(AppSettings.load(from: file) == settings)

        try Data("not json".utf8).write(to: file)
        #expect(AppSettings.load(from: file) == AppSettings())
        #expect(files.fileExists(atPath: file.appendingPathExtension("bad").path))
    }

    @Test func settingsFromTheEarlierVersionStillLoad() throws {
        let file = AppSettings.file(in: library.support)
        try files.createDirectory(at: library.support, withIntermediateDirectories: true)
        try Data(#"{"videos":{"DISPLAY":"/tmp/a.mov"}}"#.utf8).write(to: file)

        let settings = AppSettings.load(from: file)
        #expect(settings.videos == ["DISPLAY": "/tmp/a.mov"])
        #expect(settings.gallery(lockVideos: []).map(\.path) == ["/tmp/a.mov"])
    }

    @Test func galleryJoinsFilesWithTheirLockScreenCopies() {
        var settings = AppSettings(videos: ["DISPLAY": "/v/rain.mp4"], library: ["/v/rain.mp4", "/v/sun.mov"],
                                   lockScreen: ["/v/rain.mp4": "A", "/v/sun.mov": "GONE"])
        let lock = [Library.Video(id: "A", name: "rain"), Library.Video(id: "B", name: "from vwall")]

        let items = settings.gallery(lockVideos: lock)
        #expect(items.map(\.name) == ["rain", "sun", "from vwall"])
        #expect(items.map(\.lockID) == ["A", nil, "B"])
        #expect(items.map(\.displays) == [["DISPLAY"], [], []])

        settings.forget("/v/rain.mp4")
        #expect(settings.videos.isEmpty)
        #expect(settings.gallery(lockVideos: lock).map(\.name) == ["sun", "rain", "from vwall"])
    }
}
