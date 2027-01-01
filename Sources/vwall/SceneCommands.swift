import Foundation
import WallpaperCore

/// `vwall scene …`: make and check scene folders (docs/report.md, "Scene format").
enum SceneCommands {
    static let usage = """
           vwall scene new <video> [--name <name>] [--out <folder>] [--copy]
                           [--loop <start>-<end>] [--focus <x>,<y>] [--tag <tag>]…
           vwall scene make <video> [--name <name>] [--out <folder>] [--trim <in>-<out>]
                            [--crossfade <seconds>] [--height <pixels>] [--focus <x>,<y>]
                            [--lock] [--tag <tag>]…
           vwall scene add <folder.wallpaperscene> <dawn|day|dusk|night|rain|any> <video>
                           [--copy] [--loop <start>-<end>] [--focus <x>,<y>]
           vwall scene check <folder.wallpaperscene>
    """

    /// Returns false when the arguments do not match a scene command.
    static func run(_ arguments: [String]) async throws -> Bool {
        switch arguments.first {
        case "new" where arguments.count >= 2:
            try await create(video: arguments[1], options: Array(arguments.dropFirst(2)))
        case "make" where arguments.count >= 2:
            try await make(video: arguments[1], options: Array(arguments.dropFirst(2)))
        case "add" where arguments.count >= 4:
            try await add(to: arguments[1], kind: arguments[2], video: arguments[3], options: Array(arguments.dropFirst(4)))
        case "check" where arguments.count == 2:
            let bundle = URL(fileURLWithPath: arguments[1])
            let scene = try WallpaperScene.load(from: bundle)
            guard try await report(scene, in: bundle) else { exit(1) }
        default:
            return false
        }
        return true
    }

    private static func create(video path: String, options: [String]) async throws {
        let video = URL(fileURLWithPath: path).standardizedFileURL
        guard FileManager.default.fileExists(atPath: video.path) else { throw ToolError("no such file: \(video.path)") }
        var name = video.deletingPathExtension().lastPathComponent
        var folder = video.deletingLastPathComponent()
        var copies = false
        var loop: WallpaperScene.Loop?
        var focus: WallpaperScene.Focus?
        var tags: [String] = []

        var rest = options[...]
        func value(_ option: String) throws -> String {
            guard let next = rest.popFirst() else { throw ToolError("\(option) needs a value") }
            return next
        }
        while let option = rest.popFirst() {
            switch option {
            case "--name": name = try value(option)
            case "--out": folder = URL(fileURLWithPath: try value(option))
            case "--copy": copies = true
            case "--tag": tags.append(try value(option))
            case "--loop":
                let parts = try value(option).split(separator: "-").compactMap { Double($0) }
                guard parts.count == 2 else { throw ToolError("--loop takes <start>-<end> in seconds, like 2-30") }
                loop = .init(start: parts[0], end: parts[1])
            case "--focus":
                let parts = try value(option).split(separator: ",").compactMap { Double($0) }
                guard parts.count == 2 else { throw ToolError("--focus takes <x>,<y> from 0 to 1, like 0.5,0.3") }
                focus = .init(x: parts[0], y: parts[1])
            default:
                throw ToolError("unknown option \(option)")
            }
        }

        let bundle = folder.appending(path: "\(name).\(WallpaperScene.fileExtension)")
        guard !FileManager.default.fileExists(atPath: bundle.path) else {
            throw ToolError("\(bundle.path) already exists")
        }
        var videoPath = video.path
        if copies {
            try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
            // On APFS the copy shares the original's blocks until one of them changes.
            try FileManager.default.copyItem(at: video, to: bundle.appending(path: video.lastPathComponent))
            videoPath = video.lastPathComponent
        }
        let scene = WallpaperScene(name: name, tags: tags,
                                   variants: [.init(video: videoPath, loop: loop, focus: focus)])
        // A bad loop or focus leaves no folder behind.
        let problems = scene.validate(in: bundle) + (await SceneMedia.check(scene, in: bundle))
        // Without --copy the video is outside on purpose; the line below says so.
        for problem in problems where copies || !problem.message.contains("outside the scene folder") { print(problem) }
        if problems.contains(where: \.isError) {
            if copies { try? FileManager.default.removeItem(at: bundle) }
            fflush(stdout)
            throw ToolError("no scene made; fix the errors above")
        }
        try scene.save(to: bundle)
        print("made \(bundle.path)")
        if !copies { print("The video stays where it is; add --copy to put it inside the scene so it can be shared.") }
    }

    /// Gives a scene another version, such as `night`, or replaces the one it has (issue #10).
    private static func add(to path: String, kind: String, video videoPath: String, options: [String]) async throws {
        let bundle = URL(fileURLWithPath: path).standardizedFileURL
        var scene = try WallpaperScene.load(from: bundle)
        guard WallpaperScene.Variant.kinds.contains(kind) else {
            throw ToolError("unknown kind \(kind); use one of \(WallpaperScene.Variant.kinds.joined(separator: ", "))")
        }
        let video = URL(fileURLWithPath: videoPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: video.path) else { throw ToolError("no such file: \(video.path)") }
        var variant = WallpaperScene.Variant(kind: kind, video: video.path)
        var copies = false
        var rest = options[...]
        func pair(_ option: String, _ separator: Character) throws -> (Double, Double) {
            let parts = (rest.popFirst() ?? "").split(separator: separator).compactMap { Double($0) }
            guard parts.count == 2 else { throw ToolError("\(option) takes two numbers, like 2\(separator)30") }
            return (parts[0], parts[1])
        }
        while let option = rest.popFirst() {
            switch option {
            case "--copy": copies = true
            case "--loop":
                let (start, end) = try pair(option, "-")
                variant.loop = .init(start: start, end: end)
            case "--focus":
                let (x, y) = try pair(option, ",")
                variant.focus = .init(x: x, y: y)
            default: throw ToolError("unknown option \(option)")
            }
        }
        var copy: URL?
        let inside = bundle.path + "/"
        if video.path.hasPrefix(inside) {
            // Already in the scene, which stays whole when it is moved or shared
            variant.video = String(video.path.dropFirst(inside.count))
        } else if copies {
            // Never over a file the scene already has
            let name = video.deletingPathExtension().lastPathComponent, type = video.pathExtension
            var number = 1
            var target = bundle.appending(path: "\(name).\(type)")
            while FileManager.default.fileExists(atPath: target.path) {
                number += 1
                target = bundle.appending(path: "\(name) \(number).\(type)")
            }
            try FileManager.default.copyItem(at: video, to: target)
            variant.video = target.lastPathComponent
            copy = target
        }
        var replaced: String?
        if let index = scene.variants.firstIndex(where: { $0.kind == kind }) {
            replaced = scene.variants[index].video
            scene.variants[index] = variant
        } else {
            scene.variants.append(variant)
        }
        guard try await report(scene, in: bundle) else {
            if let copy { try? FileManager.default.removeItem(at: copy) }
            fflush(stdout)
            throw ToolError("the scene was not changed; fix the errors above")
        }
        try scene.save(to: bundle)
        if let replaced, !replaced.hasPrefix("/"), !scene.variants.contains(where: { $0.video == replaced }), scene.lockScreenVideo != replaced {
            print("\(replaced) is no longer used; it is still in the scene folder.")
        }
        print("\(scene.name) now has: \(scene.variants.map(\.kind).joined(separator: ", "))")
    }

    /// Runs the studio pipeline: trim, seamless loop, HEVC, optional lock screen copy.
    private static func make(video path: String, options arguments: [String]) async throws {
        let video = URL(fileURLWithPath: path).standardizedFileURL
        var options = Studio.Options(name: video.deletingPathExtension().lastPathComponent)
        var folder = video.deletingLastPathComponent()
        var rest = arguments[...]
        func value(_ option: String) throws -> String {
            guard let next = rest.popFirst() else { throw ToolError("\(option) needs a value") }
            return next
        }
        func pair(_ option: String, _ separator: Character, _ example: String) throws -> (Double, Double) {
            let parts = try value(option).split(separator: separator).compactMap { Double($0) }
            guard parts.count == 2 else { throw ToolError("\(option) takes \(example)") }
            return (parts[0], parts[1])
        }
        while let option = rest.popFirst() {
            switch option {
            case "--name": options.name = try value(option)
            case "--out": folder = URL(fileURLWithPath: try value(option))
            case "--lock": options.makesLockScreenVideo = true
            case "--tag": options.tags.append(try value(option))
            case "--trim":
                let (start, end) = try pair(option, "-", "<in>-<out> in seconds, like 2-30")
                options.trim = .init(start: start, end: end)
            case "--focus":
                let (x, y) = try pair(option, ",", "<x>,<y> from 0 to 1, like 0.5,0.3")
                options.focus = .init(x: x, y: y)
            case "--crossfade":
                guard let seconds = Double(try value(option)) else { throw ToolError("--crossfade takes seconds, like 1.5") }
                options.crossfade = seconds
            case "--height":
                guard let pixels = Int(try value(option)), pixels >= 144 else { throw ToolError("--height takes pixels, like 2160") }
                options.maxHeight = pixels
            default:
                throw ToolError("unknown option \(option)")
            }
        }
        let bundle = try await Studio.make(video, in: folder, options: options) { print($0); fflush(stdout) }
        print("made \(bundle.path)")
    }

    /// Prints every problem. Returns false if any is an error.
    private static func report(_ scene: WallpaperScene, in bundle: URL) async throws -> Bool {
        let problems = scene.validate(in: bundle) + (await SceneMedia.check(scene, in: bundle))
        for problem in problems { print(problem) }
        if problems.isEmpty {
            print("\"\(scene.name)\": \(scene.variants.count) variant(s), no problems")
        }
        return !problems.contains(where: \.isError)
    }
}
