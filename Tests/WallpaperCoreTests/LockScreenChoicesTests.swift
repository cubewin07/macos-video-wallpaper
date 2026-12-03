import Foundation
import Testing
@testable import WallpaperCore

struct LockScreenChoicesTests {
    private func desktop(_ asset: String) throws -> [String: Any] {
        let blob = try PropertyListSerialization.data(fromPropertyList: ["assetID": asset], format: .binary, options: 0)
        return ["Desktop": ["Content": ["Choices": [["Configuration": blob]]]]]
    }

    private func data(_ root: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    /// The layout that showed the bug: each Space belongs to one monitor.
    private func separateSpaces() throws -> Data {
        try data(["Spaces": [
            "": ["Default": try desktop("a"), "Displays": ["left": try desktop("a"), "right": try desktop("old")]],
            "left2": ["Default": try desktop("old"), "Displays": ["left": try desktop("old")]],
            "right1": ["Default": try desktop("w"), "Displays": ["right": try desktop("w")]],
        ]])
    }

    @Test func aMonitorsSpacesDoNotCountForAnother() throws {
        let configuration: [String: Any] = ["Management Data": ["Monitors": [
            ["Display Identifier": "Main", "Spaces": [["uuid": ""], ["uuid": "left2"]]],
            ["Display Identifier": "right", "Spaces": [["uuid": "right1"]]],
            ["Display Identifier": "unplugged"],
        ]]]
        let spaces = LockScreenChoices.spaces(configuration: configuration, main: "left", displays: ["left", "right"])
        #expect(spaces == ["left": ["", "left2"], "right": ["right1"]])
        let choices = try #require(LockScreenChoices(
            plist: separateSpaces(), displays: ["left", "right"], spacesByDisplay: spaces))
        #expect(choices.assets(on: "left") == ["a", "old"])
        #expect(choices.isOnEverySpace("w", display: "right"))
        #expect(!choices.assets(on: "left").contains("w"))
    }

    @Test func sharedSpacesCountForEveryMonitor() {
        let configuration: [String: Any] = ["Management Data": ["Monitors": [
            ["Display Identifier": "Main", "Spaces": [["uuid": "one"]]],
        ]]]
        let spaces = LockScreenChoices.spaces(configuration: configuration, main: "left", displays: ["left", "right"])
        #expect(spaces == ["left": ["one"], "right": ["one"]])
    }

    @Test func withoutTheSpaceListOnlyNamedSpacesCount() throws {
        let choices = try #require(LockScreenChoices(plist: separateSpaces(), displays: ["left"]))
        #expect(choices.assets(on: "left") == ["a", "old"])
    }

    @Test func fallsBackWithoutSpacesAndIgnoresTheIdleOnlyEntry() throws {
        let root: [String: Any] = [
            "AllSpacesAndDisplays": ["Idle": ["Content": ["Choices": []]]],
            "Displays": ["left": try desktop("a")],
            "SystemDefault": try desktop("z"),
        ]
        let choices = try #require(LockScreenChoices(plist: data(root), displays: ["left", "new"]))
        #expect(choices.assets(on: "left") == ["a"])
        #expect(choices.assets(on: "new") == ["z"])
    }

    @Test func refusesWhatItCannotRead() throws {
        #expect(LockScreenChoices(plist: Data("nope".utf8), displays: ["left"]) == nil)
        #expect(LockScreenChoices(plist: try data(["Other": 1]), displays: ["left"]) == nil)
    }
}
