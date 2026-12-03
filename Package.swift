// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macos-video-wallpaper",
    platforms: [.macOS("14.6")],
    targets: [
        .executableTarget(name: "DesktopPlayer"),
        .executableTarget(name: "vwall"),
    ]
)
