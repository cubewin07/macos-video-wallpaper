import AppKit
import WallpaperCore

/// Plays the remembered video of each monitor until Control-C.
let usage = """
usage: DesktopPlayer [<video> [--display <number>]] [--seconds N]
       DesktopPlayer --list
A <video> is remembered for one monitor, or for all connected monitors without --display.
"""

var arguments = Array(CommandLine.arguments.dropFirst())
/// Removes `name <number>` from the arguments and returns the number.
func option(_ name: String, in arguments: inout [String]) -> Double? {
    guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count,
          let value = Double(arguments[i + 1]) else { return nil }
    arguments.removeSubrange(i...i + 1)
    return value
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let file = DesktopSettings.file(in: Library.standard().support)
var settings = DesktopSettings.load(from: file)
let screens = NSScreen.screens
let seconds = option("--seconds", in: &arguments)
let display = option("--display", in: &arguments).map { Int($0) }

if arguments == ["--list"] {
    for (number, screen) in screens.enumerated() {
        let video = screen.displayUUID.flatMap { settings.videos[$0] } ?? "no video"
        print("\(number + 1)  \(screen.localizedName)  \(video)")
    }
    exit(0)
}
if let path = arguments.first {
    guard arguments.count == 1, FileManager.default.fileExists(atPath: path),
          display.map({ screens.indices.contains($0 - 1) }) ?? true
    else {
        print(usage)
        exit(64)
    }
    let targets = display.map { [screens[$0 - 1]] } ?? screens
    for id in targets.compactMap(\.displayUUID) {
        settings.videos[id] = URL(fileURLWithPath: path).path
    }
    try settings.save(to: file)
}

// A catalog refresh may have dropped lock screen videos since the last run.
do {
    for video in try Library.standard().restore() { print("restored lock screen video \"\(video.name)\"") }
} catch {
    print("could not check lock screen videos: \(error)")
}

let player = Player()
player.observeSystem()
player.videos = settings.videos.mapValues { URL(fileURLWithPath: $0) }
Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
    MainActor.assumeIsolated { player.status() }
}
if let seconds {
    Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in exit(0) }
}
app.run()
