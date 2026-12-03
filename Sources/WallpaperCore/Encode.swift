import Foundation

/// Converts any input into the format that played on the lock screen (docs/report.md section 6).
/// Uses ffmpeg because that is the encoder the format was verified with.
public enum Encode {
    /// Apps started from Finder or at login get a minimal PATH, so add the usual Homebrew folders.
    static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let path = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = path + ":/opt/homebrew/bin:/usr/local/bin"
        return environment
    }

    /// Running ffmpeg processes, so quitting the app can stop them.
    private final class Conversions: @unchecked Sendable {
        let lock = NSLock()
        var running: Set<Process> = []
        var isCancelled = false
    }
    private static let conversions = Conversions()

    /// Stops running conversions and refuses new ones. For quitting; other tools still run.
    public static func cancelConversions() {
        conversions.lock.withLock {
            conversions.isCancelled = true
            conversions.running.forEach { $0.terminate() }
        }
    }

    public static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        if tool == "ffmpeg" {
            try conversions.lock.withLock {
                guard !conversions.isCancelled else { throw ToolError("the conversion was cancelled") }
                try process.run()
                conversions.running.insert(process)
            }
            defer { _ = conversions.lock.withLock { conversions.running.remove(process) } }
            process.waitUntilExit()
            if conversions.lock.withLock({ conversions.isCancelled }) {
                throw ToolError("the conversion was cancelled")
            }
        } else {
            try process.run()
            process.waitUntilExit()
        }
        if process.terminationStatus == 127 {
            throw ToolError("\(tool) was not found; install it with: brew install ffmpeg")
        }
        guard process.terminationStatus == 0 else {
            throw ToolError("\(tool) failed with status \(process.terminationStatus)")
        }
    }

    /// `focus` picks the part kept when the picture is not 16:9; the centre by default.
    public static func clip(_ input: URL, to output: URL, focus: WallpaperScene.Focus? = nil) throws {
        let crop = focus.map { focus in
            let (x, y) = Studio.cropOffsets(focus)
            return "crop=3840:2160:\(x):\(y)"
        } ?? "crop=3840:2160"
        let filter = "setpts=PTS-STARTPTS,fps=60,"
            + "scale=3840:2160:force_original_aspect_ratio=increase:out_range=pc,"
            + "\(crop),setsar=1,format=p010le"
        try run("ffmpeg", [
            "-loglevel", "error", "-stats", "-y", "-i", input.path,
            "-map", "0:v:0", "-an", "-sn", "-dn", "-map_metadata", "-1", "-map_chapters", "-1",
            "-vf", filter,
            "-c:v", "hevc_videotoolbox", "-profile:v", "main10", "-color_range", "pc",
            "-g", "60", "-bf", "0", "-b:v", "8M", "-tag:v", "hvc1",
            "-video_track_timescale", "600", "-f", "mov", output.path,
        ])
    }

    public static func thumbnail(_ clip: URL, to output: URL) throws {
        try run("ffmpeg", [
            "-loglevel", "error", "-y", "-i", clip.path, "-frames:v", "1",
            "-vf", "scale=900:506", "-pix_fmt", "rgb24", output.path,
        ])
    }
}
