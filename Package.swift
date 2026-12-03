// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macos-video-wallpaper",
    platforms: [.macOS("14.6")],
    targets: [
        .target(name: "WallpaperCore"),
        .executableTarget(name: "VideoWallpaper", dependencies: ["WallpaperCore"]),
        .executableTarget(name: "vwall", dependencies: ["WallpaperCore"]),
        .testTarget(name: "WallpaperCoreTests", dependencies: ["WallpaperCore"]),
    ]
)
