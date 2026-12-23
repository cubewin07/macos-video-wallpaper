// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macos-video-wallpaper",
    platforms: [.macOS("14.6")],
    targets: [
        .target(name: "WallpaperCore"),
        // The client for Pulse's events (#15): an exact copy of clients/swift/Sources/PulseKit from the
        // pulse repository at a103ed3, which is private. Change it there, then copy it again.
        .target(name: "PulseKit"),
        .executableTarget(name: "VideoWallpaper", dependencies: ["WallpaperCore", "PulseKit"]),
        .executableTarget(name: "vwall", dependencies: ["WallpaperCore"]),
        // Development tool for issue #3: plays one video through each render pipeline to compare cost.
        .executableTarget(name: "render-bench", path: "Sources/RenderBench"),
        .testTarget(name: "WallpaperCoreTests", dependencies: ["WallpaperCore"]),
    ]
)
