import AVFoundation
import Foundation

/// Turns any clip into a scene folder (issue #9): trim, a seamless loop, silent HEVC sized for
/// the monitors, and optionally a lock screen–ready copy. Uses ffmpeg, like `Encode`.
public enum Studio {
    public struct Options: Equatable, Sendable {
        public var name: String
        /// In and out points in seconds; the whole clip when nil.
        public var trim: WallpaperScene.Loop?
        /// Seconds of the end blended into the start so the loop has no jump; 0 for a plain cut.
        public var crossfade: Double
        /// Pixel height of the tallest monitor (or span); the video is never scaled up.
        public var maxHeight: Int?
        public var focus: WallpaperScene.Focus?
        public var tags: [String]
        /// Also writes `lock.mov` in the lock screen format.
        public var makesLockScreenVideo: Bool

        public init(name: String, trim: WallpaperScene.Loop? = nil, crossfade: Double = 1, maxHeight: Int? = nil,
                    focus: WallpaperScene.Focus? = nil, tags: [String] = [], makesLockScreenVideo: Bool = false) {
            self.name = name
            self.trim = trim
            self.crossfade = crossfade
            self.maxHeight = maxHeight
            self.focus = focus
            self.tags = tags
            self.makesLockScreenVideo = makesLockScreenVideo
        }
    }

    /// The timing worked out from the clip and the options.
    public struct Plan: Equatable, Sendable {
        /// Where the trimmed part starts in the source, and how long it is.
        public let start: Double
        public let length: Double
        /// The crossfade actually used: at most a third of the trimmed part.
        public let crossfade: Double
        /// One loop of the result.
        public var output: Double { length - crossfade }
    }

    public static func plan(duration: Double, options: Options) throws -> Plan {
        let start = max(0, options.trim?.start ?? 0)
        let end = min(options.trim?.end ?? duration, duration)
        let length = end - start
        guard length >= 1 else {
            throw ToolError(String(format: "the trimmed part is %.1f s; keep at least 1 s", max(0, length)))
        }
        let crossfade = min(max(0, options.crossfade), length / 3)
        return Plan(start: start, length: length, crossfade: (crossfade * 1000).rounded() / 1000)
    }

    /// The ffmpeg filter graph from input `[0:v]` to `[out]`.
    ///
    /// With a crossfade the result starts `crossfade` seconds into the trimmed part and, over its
    /// last `crossfade` seconds, fades into the trimmed part's opening, ending on exactly the
    /// frame it started with.
    public static func filter(_ plan: Plan, fps: Int, height: Int?) -> String {
        var steps = [
            "trim=start=\(seconds(plan.start)):duration=\(seconds(plan.length))",
            "setpts=PTS-STARTPTS",
            "fps=\(fps)",
        ]
        if let height { steps.append("scale=-2:\(height + height % 2):flags=lanczos") }
        steps += ["setsar=1", "format=yuv420p"]
        let base = "[0:v]" + steps.joined(separator: ",")
        guard plan.crossfade > 0 else { return base + "[out]" }
        let fade = seconds(plan.crossfade)
        return base + ",split[a][b];"
            + "[a]trim=start=\(fade),setpts=PTS-STARTPTS[body];"
            + "[b]trim=duration=\(fade),setpts=PTS-STARTPTS[head];"
            + "[body][head]xfade=transition=fade:duration=\(fade):offset=\(seconds(plan.length - 2 * plan.crossfade))[out]"
    }

    /// ffmpeg's crop offset that keeps `focus` as near the middle as the edges allow (see
    /// `Panorama.fillFrame`, which does the same on screen).
    public static func cropOffsets(_ focus: WallpaperScene.Focus) -> (x: String, y: String) {
        ("clip(\(focus.x)*iw-ow/2\\,0\\,iw-ow)", "clip(\(focus.y)*ih-oh/2\\,0\\,ih-oh)")
    }

    private static func seconds(_ value: Double) -> String { String(format: "%.3f", value) }

    /// A bitrate that keeps motion clean without wasting space: about 0.08 bits per pixel per frame.
    static func bitrate(width: Int, height: Int, fps: Int) -> Int {
        max(2_000_000, Int(Double(width * height * fps) * 0.08))
    }

    /// Makes `<out>/<name>.wallpaperscene`. `progress` gets a short line for each stage.
    @discardableResult
    public static func make(_ source: URL, in out: URL, options: Options,
                            progress: @Sendable (String) -> Void = { _ in }) async throws -> URL {
        let files = FileManager.default
        let name = options.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.contains("/") else { throw ToolError("give the scene a name without \"/\"") }
        let bundle = out.appending(path: "\(name).\(WallpaperScene.fileExtension)")
        guard !files.fileExists(atPath: bundle.path) else { throw ToolError("a scene called \"\(name)\" already exists") }

        let asset = AVURLAsset(url: source)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let duration = try? await asset.load(.duration).seconds, duration > 0 else {
            throw ToolError("\(source.lastPathComponent) is not a video macOS can play")
        }
        let (size, transform, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let shown = size.applying(transform)
        let sourceHeight = Int(abs(shown.height)), sourceWidth = Int(abs(shown.width))
        let fps = min(60, max(24, Int(rate.rounded())))
        let plan = try plan(duration: duration, options: options)
        // Never scale up; a missing limit keeps the source size.
        let height = options.maxHeight.flatMap { $0 < sourceHeight ? $0 : nil }
        let width = height.map { sourceWidth * $0 / max(1, sourceHeight) } ?? sourceWidth

        // Work in a hidden folder next to the result, so a failure leaves no half-made scene.
        let work = out.appending(path: ".\(name)-\(UUID().uuidString).partial")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }
        let video = work.appending(path: "video.mov")

        progress(plan.crossfade > 0 ? "Making a seamless loop…" : "Encoding the video…")
        try Encode.run("ffmpeg", [
            "-loglevel", "error", "-y", "-i", source.path,
            "-filter_complex", filter(plan, fps: fps, height: height), "-map", "[out]",
            "-an", "-sn", "-dn", "-map_metadata", "-1", "-map_chapters", "-1",
            "-c:v", "hevc_videotoolbox", "-b:v", "\(bitrate(width: width, height: height ?? sourceHeight, fps: fps))",
            "-tag:v", "hvc1", "-movflags", "+faststart", "-f", "mov", video.path,
        ])

        var lockScreenVideo: String?
        if options.makesLockScreenVideo {
            progress("Making the lock screen version…")
            let clip = work.appending(path: "lock-clip.mov")
            try Encode.clip(video, to: clip, focus: options.focus)
            try Pad.pad(clip, to: work.appending(path: "lock.mov"))
            try files.removeItem(at: clip)
            lockScreenVideo = "lock.mov"
        }

        let scene = WallpaperScene(name: name, tags: options.tags,
                                   variants: [.init(video: "video.mov", focus: options.focus)],
                                   lockScreenVideo: lockScreenVideo)
        try scene.save(to: work)
        progress("Checking the scene…")
        let problems = scene.validate(in: work) + (await SceneMedia.check(scene, in: work))
        if let error = problems.first(where: \.isError) { throw ToolError("the new scene failed a check: \(error.message)") }
        try files.moveItem(at: work, to: bundle)
        return bundle
    }
}
