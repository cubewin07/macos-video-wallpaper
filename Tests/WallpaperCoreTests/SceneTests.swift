import Foundation
import Testing
@testable import WallpaperCore

struct SceneTests {
    /// A scene folder in a fresh temporary directory, with an empty `day.mov` in it.
    private func bundle() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "vwall-tests-\(UUID().uuidString)/Rain.wallpaperscene")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "day.mov"))
        return folder
    }

    @Test func savesAndLoadsWithUnreadPartsKept() throws {
        let folder = try bundle()
        let effects: JSONValue = .object(["build.fail": .object(["rain": .number(0.8)]), "on": .bool(true)])
        let scene = WallpaperScene(name: "Rain", tags: ["calm", "night"],
                                   variants: [.init(kind: "day", video: "day.mov", loop: .init(start: 2, end: 30),
                                                    focus: .init(x: 0.3, y: 0.6))],
                                   effects: effects, widgetTheme: .array([.string("#fff"), .null]))
        try scene.save(to: folder)
        let loaded = try WallpaperScene.load(from: folder)
        #expect(loaded == scene)
        #expect(loaded.validate(in: folder).isEmpty)
        #expect(loaded.current?.video == "day.mov")
    }

    @Test func optionalKeysMayBeMissing() throws {
        let folder = try bundle()
        try Data(#"{"format":1,"id":"X","name":"Rain","variants":[{"kind":"any","video":"day.mov"}]}"#.utf8)
            .write(to: folder.appending(path: "scene.json"))
        let scene = try WallpaperScene.load(from: folder)
        #expect(scene.tags.isEmpty)
        #expect(scene.current?.loop == nil)
        #expect(scene.effects == nil)
    }

    @Test func newerFormatAndMissingFieldsAreRefusedWithAReason() throws {
        let folder = try bundle()
        let manifest = folder.appending(path: "scene.json")
        try Data(#"{"format":2,"id":"X","name":"Rain","variants":[]}"#.utf8).write(to: manifest)
        #expect(throws: ToolError.self) { try WallpaperScene.load(from: folder) }
        do { _ = try WallpaperScene.load(from: folder) } catch {
            #expect("\(error)".contains("format 2"))
        }

        try Data(#"{"format":1,"id":"X","variants":[]}"#.utf8).write(to: manifest)
        do { _ = try WallpaperScene.load(from: folder); Issue.record("loaded without a name") } catch {
            #expect("\(error)".contains("\"name\""))
        }
        try FileManager.default.removeItem(at: manifest)
        do { _ = try WallpaperScene.load(from: folder); Issue.record("loaded without scene.json") } catch {
            #expect("\(error)".contains("no scene.json"))
        }
    }

    @Test func currentPrefersTheAnyVariant() {
        let scene = WallpaperScene(name: "S", variants: [.init(kind: "night", video: "n.mov"),
                                                        .init(kind: "any", video: "a.mov")])
        #expect(scene.current?.video == "a.mov")
        #expect(WallpaperScene(name: "S", variants: [.init(kind: "night", video: "n.mov")]).current?.video == "n.mov")
    }

    @Test func validationFindsEachMistake() throws {
        let folder = try bundle()
        let scene = WallpaperScene(id: " ", name: "", variants: [
            .init(kind: "day", video: "day.mov", loop: .init(start: 5, end: 5.2), focus: .init(x: 1.5, y: 0.5)),
            .init(kind: "day", video: "../escape.mov"),
            .init(kind: "storm", video: "gone.mov", loop: .init(start: -1, end: 3)),
            .init(kind: "night", video: "/elsewhere/night.mov"),
        ], lockScreenVideo: "lock.mov")
        let messages = scene.validate(in: folder).map(\.description)
        let expected = [
            "error: the id is empty",
            "error: the name is empty",
            "error: variant 1 (day): the loop must end at least half a second after it starts",
            "error: variant 1 (day): focus x and y must be between 0 and 1",
            "error: variant 2 (day): another variant has the same kind",
            "error: variant 2 (day) video: \"../escape.mov\" points outside the scene folder; use an absolute path for that",
            "warning: variant 3 (storm): unknown kind; expected one of any, dawn, day, dusk, night, rain",
            "error: variant 3 (storm): the loop must start at 0 seconds or later",
            "warning: variant 4 (night) video is outside the scene folder, so the scene cannot be shared as is",
        ]
        for line in expected { #expect(messages.contains(line), "missing: \(line)") }
        #expect(messages.contains { $0.hasPrefix("error: variant 3 (storm) video:") && $0.hasSuffix("not found") })
        #expect(messages.contains { $0.hasPrefix("error: lock screen video:") && $0.hasSuffix("not found") })
        #expect(messages.count == expected.count + 3) // + night.mov and the two "not found" above
        #expect(WallpaperScene(name: "S", variants: []).validate(in: folder).map(\.message) == ["there are no variants"])
    }
}
