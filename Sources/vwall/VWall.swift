import Foundation
import WallpaperCore

/// vwall: register your own videos as macOS aerial wallpapers. Choose them in System Settings.
@main
struct VWall {
    static let usage = """
    usage: vwall add <video> [--name <name>]
           vwall list
           vwall remove <name or id>
           vwall restore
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
            let (video, backup) = try library.add(URL(fileURLWithPath: arguments[1]), name: name)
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

        default:
            print(usage)
            exit(64)
        }
    }
}
