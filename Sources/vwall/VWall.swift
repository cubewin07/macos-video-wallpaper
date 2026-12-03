import AppKit
import Foundation
import WallpaperCore

/// vwall: register your own videos as macOS aerial wallpapers, and show them on lock screens.
@main
struct VWall {
    static let usage = """
    usage: vwall add <video> [--name <name>]
           vwall list
           vwall remove <name or id>
           vwall restore
           vwall lock <name or id> all | <display UUID>...
    \(SceneCommands.usage)
    """

    static func main() async {
        do {
            let arguments = Array(CommandLine.arguments.dropFirst())
            if arguments.first == "scene", try await SceneCommands.run(Array(arguments.dropFirst())) { return }
            try run(arguments)
        } catch {
            FileHandle.standardError.write(Data("error: \(error)\n".utf8))
            exit(1)
        }
    }

    static func run(_ arguments: [String]) throws {
        let library = Library.standard()

        switch arguments.first {
        case "add" where arguments.count == 2 || (arguments.count == 4 && arguments[2] == "--name"):
            let name = arguments.count == 4 ? arguments[3] : nil
            let shown = Shown()
            let (video, backup) = try library.add(URL(fileURLWithPath: arguments[1]), name: name) { stage in
                let line = switch stage {
                case .converting(let done): "converting" + (done.map { " \(Int($0 * 100))%" } ?? "")
                case .looping: "making it loop for an hour"
                case .adding: "adding it to the wallpaper list"
                }
                if shown.replace(line) { FileHandle.standardError.write(Data("\(line)\n".utf8)) }
            }
            print("added \"\(video.name)\" (\(video.id))\nbackup: \(backup.path)\nChoose it in System Settings > Wallpaper.")

        case "list" where arguments.count == 1:
            let videos = try library.videos()
            if videos.isEmpty { print("no videos added by vwall") }
            for video in videos { print("\(video.id)  \(video.name)") }

        case "remove" where arguments.count == 2:
            let (video, backup) = try library.remove(arguments[1])
            print("removed \"\(video.name)\"\nbackup: \(backup.path)\nIf it was selected, choose another wallpaper in System Settings.")

        case "restore" where arguments.count == 1:
            let restored = try library.restore()
            if restored.isEmpty { print("nothing was missing") }
            for video in restored { print("restored \"\(video.name)\"") }

        case "lock" where arguments.count >= 3:
            guard let video = try library.videos().first(where: { $0.name == arguments[1] || $0.id == arguments[1] }) else {
                throw ToolError("there is no added video called \"\(arguments[1])\"")
            }
            let connected = displays()
            let chosen = arguments[2...] == ["all"] ? connected.all : Array(arguments[2...])
            // A mistyped UUID would add an entry for a monitor that does not exist to macOS's store.
            let unknown = chosen.filter { !connected.all.contains($0) }
            guard unknown.isEmpty else {
                throw ToolError("not a connected display: \(unknown.joined(separator: ", ")); connected: \(connected.all.joined(separator: ", "))")
            }
            CFPreferencesAppSynchronize("com.apple.spaces" as CFString)
            let spaces = LockScreenChoices.spaces(
                configuration: CFPreferencesCopyAppValue("SpacesDisplayConfiguration" as CFString, "com.apple.spaces" as CFString),
                main: connected.main, displays: connected.all)
            let backup = try library.chooseLockScreen(video.id, displays: chosen, spacesByDisplay: spaces)
            print("\"\(video.name)\" is now the lock screen on \(chosen.joined(separator: ", "))\nbackup: \(backup.path)")

        default:
            print(usage)
            exit(64)
        }
    }

    /// The last progress line, so each is printed once.
    final class Shown: @unchecked Sendable {
        private let lock = NSLock()
        private var last = ""
        func replace(_ line: String) -> Bool { lock.withLock { defer { last = line }; return last != line } }
    }

    /// UUIDs of the connected displays, and of the main one.
    static func displays() -> (main: String, all: [String]) {
        func uuid(_ display: CGDirectDisplayID) -> String? {
            CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
        }
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return (uuid(CGMainDisplayID()) ?? "", ids.compactMap(uuid))
    }
}
