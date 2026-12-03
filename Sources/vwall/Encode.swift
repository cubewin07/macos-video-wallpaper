import Foundation

/// Converts any input into the format that played on the lock screen (docs/report.md section 6).
/// Uses ffmpeg because that is the encoder the format was verified with.
enum Encode {
    static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.standardInput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ToolError("\(tool) failed with status \(process.terminationStatus)")
        }
    }

    static func clip(_ input: URL, to output: URL) throws {
        let filter = "setpts=PTS-STARTPTS,fps=60,"
            + "scale=3840:2160:force_original_aspect_ratio=increase:out_range=pc,"
            + "crop=3840:2160,setsar=1,format=p010le"
        try run("ffmpeg", [
            "-loglevel", "error", "-stats", "-y", "-i", input.path,
            "-map", "0:v:0", "-an", "-sn", "-dn", "-map_metadata", "-1", "-map_chapters", "-1",
            "-vf", filter,
            "-c:v", "hevc_videotoolbox", "-profile:v", "main10", "-color_range", "pc",
            "-g", "60", "-bf", "0", "-b:v", "8M", "-tag:v", "hvc1",
            "-video_track_timescale", "600", "-f", "mov", output.path,
        ])
    }

    static func thumbnail(_ clip: URL, to output: URL) throws {
        try run("ffmpeg", [
            "-loglevel", "error", "-y", "-i", clip.path, "-frames:v", "1",
            "-vf", "scale=900:506", "-pix_fmt", "rgb24", output.path,
        ])
    }
}
