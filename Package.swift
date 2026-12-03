// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macos-video-wallpaper",
    platforms: [.macOS("14.6")],
    targets: [
        .target(name: "WallpaperCore"),
        .executableTarget(name: "VideoWallpaper", dependencies: ["WallpaperCore"]),
        .executableTarget(name: "vwall", dependencies: ["WallpaperCore"]),
        // Development tool for issue #3: plays one video through each render pipeline to compare cost.
        .executableTarget(name: "render-bench", path: "Sources/RenderBench"),
        .testTarget(name: "WallpaperCoreTests", dependencies: ["WallpaperCore"]),
    ]
)
