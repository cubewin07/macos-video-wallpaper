import AVFoundation
import Foundation

/// Opens a scene's videos to check what the manifest alone cannot: that each file is a video,
/// that its loop fits inside it, and that a shipped lock screen video has the tested format.
public enum SceneMedia {
    /// The picture's size as shown, after rotation. Nil when the file has no video track.
    public static func pictureSize(_ url: URL) async -> CGSize? {
        guard let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
              let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) else { return nil }
        let shown = size.applying(transform)
        return CGSize(width: abs(shown.width), height: abs(shown.height))
    }

    /// Problems found by opening the files. Files that are missing are left to `validate`.
    public static func check(_ scene: WallpaperScene, in bundle: URL) async -> [WallpaperScene.Problem] {
        var problems: [WallpaperScene.Problem] = []
        for (index, variant) in scene.variants.enumerated() {
            let url = WallpaperScene.resolve(variant.video, in: bundle)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let label = "variant \(index + 1) (\(variant.kind))"
            let asset = AVURLAsset(url: url)
            guard let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty,
                  let duration = try? await asset.load(.duration).seconds, duration > 0 else {
                problems.append(.error("\(label): \(url.lastPathComponent) is not a video macOS can play"))
                continue
            }
            if let loop = variant.loop, loop.end > duration + 0.05 {
                problems.append(.error(String(format: "%@: the loop ends at %.1f s but the video is %.1f s long",
                                              label, loop.end, duration)))
            }
        }
        if let path = scene.lockScreenVideo {
            let url = WallpaperScene.resolve(path, in: bundle)
            if FileManager.default.fileExists(atPath: url.path) {
                problems += await checkLockScreen(url)
            }
        }
        return problems
    }

    /// The lock screen played silent HEVC padded to about an hour (docs/report.md section 6).
    private static func checkLockScreen(_ url: URL) async -> [WallpaperScene.Problem] {
        let asset = AVURLAsset(url: url)
        guard let video = try? await asset.loadTracks(withMediaType: .video).first else {
            return [.error("lock screen video: \(url.lastPathComponent) has no video track")]
        }
        var problems: [WallpaperScene.Problem] = []
        let formats = (try? await video.load(.formatDescriptions)) ?? []
        if !formats.contains(where: { CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_HEVC }) {
            problems.append(.warning("lock screen video is not HEVC; only HEVC was seen to play"))
        }
        if let audio = try? await asset.loadTracks(withMediaType: .audio), !audio.isEmpty {
            problems.append(.warning("lock screen video has sound; only silent videos were seen to play"))
        }
        if let duration = try? await asset.load(.duration).seconds, duration < 3000 {
            problems.append(.warning(String(format: "lock screen video is %.0f s long; unpadded clips showed black (pad it to about an hour)", duration)))
        }
        return problems
    }
}

extension WallpaperScene {
    /// What to play now, resolved against the scene folder.
    public struct Playback: Equatable, Sendable {
        public let video: URL
        public let loop: Loop?
        public let focus: Focus?
    }

    /// `preferring` kinds such as "dusk" and "day" plays the first of them the scene has.
    public func playback(in bundle: URL, preferring kinds: [String] = []) -> Playback? {
        let variant = kinds.lazy.compactMap { kind in variants.first { $0.kind == kind } }.first ?? current
        return variant.map { Playback(video: WallpaperScene.resolve($0.video, in: bundle), loop: $0.loop, focus: $0.focus) }
    }

    /// Whether a variant of this kind exists.
    public func has(_ kind: String) -> Bool { variants.contains { $0.kind == kind } }
}

extension WallpaperScene.Playback {
    /// What a desktop entry plays: a plain video as it is, or a scene folder's current variant
    /// (the first of the `preferring` kinds the scene has).
    public static func of(_ url: URL, preferring kinds: [String] = []) throws -> WallpaperScene.Playback {
        guard WallpaperScene.isBundle(url) else { return .init(video: url, loop: nil, focus: nil) }
        let scene = try WallpaperScene.load(from: url)
        guard let playback = scene.playback(in: url, preferring: kinds) else { throw ToolError("\(scene.name) has no variants") }
        return playback
    }

    /// The video file, or nil when the scene cannot be read or its video is gone.
    public static func video(_ url: URL) -> URL? {
        guard let video = try? of(url).video, FileManager.default.fileExists(atPath: video.path) else { return nil }
        return video
    }
}
