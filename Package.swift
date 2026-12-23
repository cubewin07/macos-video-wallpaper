// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macos-video-wallpaper",
    platforms: [.macOS("14.6")],
    dependencies: [
        // The client for Pulse's events (#15). Update the revision by hand; Pulse has no releases yet.
        .package(url: "https://github.com/cubewin07/pulse", revision: "a103ed316b2d2654b25ddf4929799ee5b977b8ab"),
    ],
    targets: [
        .target(name: "WallpaperCore"),
        .executableTarget(name: "VideoWallpaper",
                          dependencies: ["WallpaperCore", .product(name: "PulseKit", package: "pulse")]),
        .executableTarget(name: "vwall", dependencies: ["WallpaperCore"]),
        // Development tool for issue #3: plays one video through each render pipeline to compare cost.
        .executableTarget(name: "render-bench", path: "Sources/RenderBench"),
        .testTarget(name: "WallpaperCoreTests", dependencies: ["WallpaperCore"]),
    ]
)
