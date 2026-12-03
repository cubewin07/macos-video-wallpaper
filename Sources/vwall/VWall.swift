import Foundation

/// vwall: register your own videos as macOS aerial wallpapers. Choose them in System Settings.
@main
struct VWall {
    static let usage = """
    usage: vwall add <video> [--name <name>]
           vwall list
           vwall remove <name or id>
    """

    static func main() {
        do {
            try run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("error: \(error)\n".utf8))
            exit(1)
        }
    }

    static func run(_ arguments: [String]) throws {
        let files = FileManager.default
        let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        // VWALL_ROOT points at a copy of the aerials folder for safe testing.
        let override = ProcessInfo.processInfo.environment["VWALL_ROOT"].map { URL(fileURLWithPath: $0) }
        let catalog = Catalog(root: override ?? support.appending(path: "com.apple.wallpaper/aerials"))
        let backups = override?.appending(path: "backups") ?? support.appending(path: "macos-video-wallpaper/backups")

        func reload() throws {
            guard override == nil else { return }
            // killall reports failure when a process is not running, which is fine here.
            try? Encode.run("killall", ["WallpaperAgent", "WallpaperAerialsExtension"])
        }

        switch arguments.first {
        case "add" where arguments.count == 2 || (arguments.count == 4 && arguments[2] == "--name"):
            let input = URL(fileURLWithPath: arguments[1])
            guard files.fileExists(atPath: input.path) else { throw ToolError("no such file: \(input.path)") }
            let name = arguments.count == 4 ? arguments[3] : input.deletingPathExtension().lastPathComponent
            guard try !catalog.ours().contains(where: { $0.name == name }) else {
                throw ToolError("\"\(name)\" already exists; pick another --name or remove it first")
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

            let backup = try catalog.backUp(into: backups)
            let id = UUID().uuidString
            do {
                for folder in ["videos", "thumbnails"] {
                    try files.createDirectory(at: catalog.root.appending(path: folder), withIntermediateDirectories: true)
                }
                try files.copyItem(at: padded, to: catalog.video(id))
                try files.copyItem(at: image, to: catalog.thumbnail(id))
                try catalog.add(id: id, name: name)
            } catch {
                try? files.removeItem(at: catalog.video(id))
                try? files.removeItem(at: catalog.thumbnail(id))
                throw error
            }
            try reload()
            print("added \"\(name)\" (\(id))\nbackup: \(backup.path)\nChoose it in System Settings > Wallpaper.")

        case "list" where arguments.count == 1:
            let items = try catalog.ours()
            if items.isEmpty { print("no videos added by vwall") }
            for item in items { print("\(item.id)  \(item.name)") }

        case "remove" where arguments.count == 2:
            let matches = try catalog.ours().filter { $0.name == arguments[1] || $0.id == arguments[1] }
            guard let item = matches.first else { throw ToolError("vwall has no video called \"\(arguments[1])\"") }
            let backup = try catalog.backUp(into: backups)
            try catalog.remove(id: item.id)
            try reload()
            print("removed \"\(item.name)\"\nbackup: \(backup.path)\nIf it was selected, choose another wallpaper in System Settings.")

        default:
            print(usage)
            exit(64)
        }
    }
}
