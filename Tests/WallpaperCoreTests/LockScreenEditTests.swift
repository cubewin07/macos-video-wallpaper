import Foundation
import Testing
@testable import WallpaperCore

/// Stores shaped like the one System Settings wrote on the test Mac (docs/report.md).
struct LockScreenEditTests {
    private func entry(_ asset: String, idle: String = "idle") throws -> [String: Any] {
        func slot(_ id: String) throws -> [String: Any] {
            let blob = try PropertyListSerialization.data(fromPropertyList: ["assetID": id], format: .binary, options: 0)
            return ["LastSet": Date(timeIntervalSince1970: 0),
                    "Content": ["Choices": [["Provider": LockScreenEdit.provider, "Files": [Any](), "Configuration": blob]],
                                "Shuffle": "$null", "EncodedOptionValues": Data("options".utf8)]]
        }
        return ["Type": "individual", "Desktop": try slot(asset), "Idle": try slot(idle)]
    }

    private func data(_ root: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    /// Two monitors with separate Spaces: left has "" and "left2", right has "right1".
    private func store() throws -> Data {
        try data([
            "AllSpacesAndDisplays": ["Type": "idle", "Idle": try entry("x")["Idle"]!],
            "SystemDefault": try entry("a"),
            "Displays": ["left": try entry("a"), "right": try entry("w"), "unplugged": try entry("old")],
            "Spaces": [
                "": ["Default": try entry("a"), "Displays": ["left": try entry("a"), "right": try entry("old")]],
                "left2": ["Default": try entry("old"), "Displays": ["left": try entry("old")]],
                "right1": ["Default": try entry("w"), "Displays": ["right": try entry("w")]],
            ],
        ])
    }

    private let spaces = ["left": ["", "left2"], "right": ["right1"]]

    private func read(_ data: Data) -> LockScreenChoices? {
        LockScreenChoices(plist: data, displays: ["left", "right"], spacesByDisplay: spaces)
    }

    @Test func choosingChangesOnlyThatMonitorOnEverySpace() throws {
        let before = try store()
        let after = try LockScreenEdit.choosing("new", on: "left", spacesByDisplay: spaces, in: before)
        let choices = try #require(read(after))
        #expect(choices.isOnEverySpace("new", display: "left"))
        #expect(choices.assets(on: "right") == ["w"])

        let root = try #require(try PropertyListSerialization.propertyList(from: after, format: nil) as? [String: Any])
        let spaceList = root["Spaces"] as! [String: [String: Any]]
        // Kept: the other monitor's entry in a shared Space, the idle slot, options, other monitors.
        #expect(LockScreenEdit.referencedAssets(in: after) == ["new", "w", "old", "idle"])
        let left = (spaceList["left2"]!["Displays"] as! [String: Any])["left"] as! [String: Any]
        #expect((left["Desktop"] as! [String: Any])["LastSet"] as? Date != Date(timeIntervalSince1970: 0))
        #expect(((left["Desktop"] as! [String: Any])["Content"] as! [String: Any])["EncodedOptionValues"] as? Data
            == Data("options".utf8))
        #expect(left["Idle"] != nil)
        let leftOnly = try #require(LockScreenChoices(plist: after, displays: ["left"]))
        #expect(leftOnly.assets(on: "left") == ["new"])
    }

    @Test func aSpaceOnlyThisMonitorUsesGetsItsDefaultUpdated() throws {
        let after = try LockScreenEdit.choosing("new", on: "right", spacesByDisplay: spaces, in: try store())
        let root = try #require(try PropertyListSerialization.propertyList(from: after, format: nil) as? [String: Any])
        let spaceList = root["Spaces"] as! [String: [String: Any]]
        #expect(LockScreenChoices(plist: try data(["Spaces": ["right1": ["Default": spaceList["right1"]!["Default"]!]]]),
                                  displays: ["right"], spacesByDisplay: ["right": ["right1"]])?.assets(on: "right") == ["new"])
        // Shared with nobody: "" and "left2" belong to the left monitor and keep their defaults.
        #expect(read(after)?.assets(on: "left") == ["a", "old"])
    }

    @Test func aMonitorWithNoEntryYetGetsOne() throws {
        let bare = try data(["SystemDefault": try entry("a")])
        let after = try LockScreenEdit.choosing("new", on: "fresh", spacesByDisplay: nil, in: bare)
        #expect(LockScreenChoices(plist: after, displays: ["fresh"])?.assets(on: "fresh") == ["new"])
        #expect(LockScreenChoices(plist: after, displays: ["other"])?.assets(on: "other") == ["new"])
    }

    @Test func showOnAllSpacesAndUnknownFilesAreRefused() throws {
        let everywhere = try data(["AllSpacesAndDisplays": try entry("a"), "SystemDefault": try entry("a")])
        #expect(throws: ToolError.self) { try LockScreenEdit.choosing("n", on: "left", spacesByDisplay: nil, in: everywhere) }
        #expect(throws: ToolError.self) { try LockScreenEdit.check(Data("nope".utf8)) }
        #expect(throws: ToolError.self) { try LockScreenEdit.check(try data(["Other": 1])) }
        #expect(LockScreenEdit.referencedAssets(in: Data("nope".utf8)) == nil)
    }

    /// A catalog and store side by side, as in the real Application Support folder.
    @Test func libraryChoosesThenRemovesWhatNothingUses() throws {
        let files = FileManager.default
        let base = files.temporaryDirectory.appending(path: "vwall-edit-\(UUID().uuidString)")
        defer { try? files.removeItem(at: base) }
        let library = Library(catalog: Catalog(root: base.appending(path: "aerials")),
                              support: base.appending(path: "support"), reloadsDaemons: false)
        for folder in ["manifest", "videos", "thumbnails"] {
            try files.createDirectory(at: library.catalog.root.appending(path: folder), withIntermediateDirectories: true)
        }
        try files.createDirectory(at: library.store.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"assets":[],"categories":[]}"#.utf8).write(to: library.catalog.manifest)
        for id in ["a", "b", "vwall"] {
            try Data(id.utf8).write(to: library.catalog.video(id))
            try Data(id.utf8).write(to: library.catalog.thumbnail(id))
            try library.catalog.add(id: id, name: id)
        }
        try store().write(to: library.store)

        let backup = try library.chooseLockScreen("a", displays: ["left", "right"], spacesByDisplay: spaces)
        #expect(read(try Data(contentsOf: backup.appending(path: "Index.plist")))?.assets(on: "right") == ["w"])
        #expect(read(try Data(contentsOf: library.store))?.assets(on: "right") == ["a"])
        #expect(throws: ToolError.self) { try library.chooseLockScreen("gone", displays: ["left"], spacesByDisplay: spaces) }

        // "b" is unused and can be made again; "vwall" is unused but has no source, so it is not offered.
        #expect(try library.removeUnused(["a", "b"]).map(\.id) == ["b"])
        #expect(try library.catalog.ours().map(\.id).sorted() == ["a", "vwall"])
        #expect(!files.fileExists(atPath: library.catalog.video("b").path))
        #expect(try library.removeUnused(["a", "b"]).isEmpty)

        try library.catalog.add(id: "b", name: "b")
        try Data("broken".utf8).write(to: library.store)
        #expect(try library.removeUnused(["a"]).isEmpty)
    }

    @Test func reloadIfActiveFollowsCatalogAndStoreSelection() throws {
        let files = FileManager.default
        let base = files.temporaryDirectory.appending(path: "vwall-active-\(UUID().uuidString)")
        defer { try? files.removeItem(at: base) }
        let library = Library(catalog: Catalog(root: base.appending(path: "aerials")),
                              support: base.appending(path: "support"), reloadsDaemons: false)
        for folder in ["manifest", "videos", "thumbnails"] {
            try files.createDirectory(at: library.catalog.root.appending(path: folder), withIntermediateDirectories: true)
        }
        try files.createDirectory(at: library.store.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"assets":[],"categories":[]}"#.utf8).write(to: library.catalog.manifest)
        try store().write(to: library.store)

        // Empty catalog: nothing custom to reload for.
        #expect(!library.hasActiveLockScreenVideo())
        #expect(!library.reloadIfActive())

        // Custom video in catalog (e.g. via `vwall add`), but not selected in Index.plist yet.
        try Data("v".utf8).write(to: library.catalog.video("custom"))
        try Data("t".utf8).write(to: library.catalog.thumbnail("custom"))
        try library.catalog.add(id: "custom", name: "custom")
        #expect(!library.hasActiveLockScreenVideo())
        #expect(!library.reloadIfActive())

        // Selected on a monitor in Index.plist: active and eligible for reload.
        try library.chooseLockScreen("custom", displays: ["left"], spacesByDisplay: spaces)
        #expect(library.hasActiveLockScreenVideo())
        #expect(library.reloadIfActive())

        // Unreadable Index.plist with custom videos in catalog falls back to reloading safely.
        try Data("broken".utf8).write(to: library.store)
        #expect(library.hasActiveLockScreenVideo())
        #expect(library.reloadIfActive())

        // Removing all custom videos returns to inactive.
        try library.remove("custom")
        #expect(!library.hasActiveLockScreenVideo())
        #expect(!library.reloadIfActive())
    }
}

struct EncodeProgressTests {
    @Test func readsFfmpegProgressLines() {
        #expect(Encode.fraction(fromProgressLine: "out_time_us=5000000", duration: 20) == 0.25)
        #expect(Encode.fraction(fromProgressLine: "out_time_ms=40000000", duration: 20) == 1)
        #expect(Encode.fraction(fromProgressLine: "frame=12", duration: 20) == nil)
        #expect(Encode.fraction(fromProgressLine: "out_time_us=N/A", duration: 20) == nil)
    }

    /// `Encode.duration` reads ffprobe's one line right after `run` returns, so every line must
    /// be in by then, and a line written in two parts must arrive whole.
    @Test(.timeLimit(.minutes(1))) func everyLineHasArrivedWhenRunReturns() throws {
        final class Lines: @unchecked Sendable {
            let lock = NSLock()
            var all: [String] = []
        }
        let lines = Lines()
        try Encode.run("sh", ["-c", "printf 'one\\ntw'; sleep 0.3; printf 'o\\nthree'"]) { line in
            lines.lock.withLock { lines.all.append(line) }
        }
        #expect(lines.lock.withLock { lines.all } == ["one", "two", "three"])
    }
}

struct TimeLeftTests {
    @Test func estimatesFromTheAverageRate() {
        let start = Date(timeIntervalSince1970: 0)
        var left = TimeLeft()
        #expect(left.update(done: 0, now: start) == nil)
        #expect(left.update(done: 0.1, now: start.addingTimeInterval(0.5)) == nil)
        #expect(left.update(done: 0.01, now: start.addingTimeInterval(2)) == nil)
        #expect(left.update(done: 0.25, now: start.addingTimeInterval(4)) == 12)
        #expect(left.update(done: 1, now: start.addingTimeInterval(16)) == 0)
    }

    @Test func saysItInWords() {
        #expect(TimeLeft.text(3) == "a few seconds left")
        #expect(TimeLeft.text(12) == "about 12 s left")
        #expect(TimeLeft.text(61) == "about 2 min left")
    }
}
