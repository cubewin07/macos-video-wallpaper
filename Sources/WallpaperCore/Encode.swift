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

    /// `output` gets each line the tool prints, when given.
    public static func run(_ tool: String, _ arguments: [String], output: (@Sendable (String) -> Void)? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let pipe = output.map { _ in Pipe() }
        process.standardOutput = pipe
        /// Reads the output here, to its end, before waiting: every line has arrived when `run`
        /// returns (a handler on another queue could still be holding the last one), and a line
        /// split across two reads is joined first.
        func finish() {
            if let pipe, let output { readLines(pipe.fileHandleForReading, into: output) }
            process.waitUntilExit()
        }
        if tool == "ffmpeg" {
            try conversions.lock.withLock {
                guard !conversions.isCancelled else { throw ToolError("the conversion was cancelled") }
                try process.run()
                conversions.running.insert(process)
            }
            defer { _ = conversions.lock.withLock { conversions.running.remove(process) } }
            finish()
            if conversions.lock.withLock({ conversions.isCancelled }) {
                throw ToolError("the conversion was cancelled")
            }
        } else {
            try process.run()
            finish()
        }
        if process.terminationStatus == 127 {
            throw ToolError("\(tool) was not found; install it with: brew install ffmpeg")
        }
        guard process.terminationStatus == 0 else {
            throw ToolError("\(tool) failed with status \(process.terminationStatus)")
        }
    }

    /// Passes on each complete line until the writer closes its end (the tool exits).
    private static func readLines(_ handle: FileHandle, into output: (String) -> Void) {
        var pending = Data()
        func emit(_ line: Data) {
            let text = String(decoding: line, as: UTF8.self).trimmingCharacters(in: .newlines)
            if !text.isEmpty { output(text) }
        }
        while case let chunk = handle.availableData, !chunk.isEmpty {
            pending += chunk
            while let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
                emit(pending[..<end])
                pending = Data(pending[pending.index(after: end)...])
            }
        }
        emit(pending)
    }

    /// The length in seconds, from ffprobe, or nil if it cannot tell.
    static func duration(of input: URL) -> Double? {
        let box = Box()
        try? run("ffprobe", ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", input.path],
                 output: { line in box.set(Double(line.trimmingCharacters(in: .whitespaces))) })
        return box.value.flatMap { $0 > 0 ? $0 : nil }
    }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Double?
        var value: Double? { lock.withLock { stored } }
        func set(_ value: Double?) { lock.withLock { if stored == nil { stored = value } } }
    }

    /// The share done (0 to 1) from ffmpeg's `-progress` lines, or nil for other lines.
    static func fraction(fromProgressLine line: String, duration: Double) -> Double? {
        guard line.hasPrefix("out_time_us=") || line.hasPrefix("out_time_ms="),
              let micro = Double(line.split(separator: "=").last ?? "") else { return nil }
        return min(1, max(0, micro / 1_000_000 / duration))
    }

    /// `focus` picks the part kept when the picture is not 16:9; the centre by default.
    /// `progress` gets the share done when the input's length is known.
    public static func clip(_ input: URL, to output: URL, focus: WallpaperScene.Focus? = nil,
                            progress: (@Sendable (Double) -> Void)? = nil) throws {
        let crop = focus.map { focus in
            let (x, y) = Studio.cropOffsets(focus)
            return "crop=3840:2160:\(x):\(y)"
        } ?? "crop=3840:2160"
        let filter = "setpts=PTS-STARTPTS,fps=60,"
            + "scale=3840:2160:force_original_aspect_ratio=increase:out_range=pc,"
            + "\(crop),setsar=1,format=p010le"
        var report: (@Sendable (String) -> Void)?
        if let progress, let length = duration(of: input) {
            report = { line in
                if let done = fraction(fromProgressLine: line, duration: length) { progress(done) }
            }
        }
        try run("ffmpeg", (report == nil ? ["-stats"] : ["-nostats", "-progress", "pipe:1"]) + [
            "-loglevel", "error", "-y", "-i", input.path,
            "-map", "0:v:0", "-an", "-sn", "-dn", "-map_metadata", "-1", "-map_chapters", "-1",
            "-vf", filter,
            "-c:v", "hevc_videotoolbox", "-profile:v", "main10", "-color_range", "pc",
            "-g", "60", "-bf", "0", "-b:v", "8M", "-tag:v", "hvc1",
            "-video_track_timescale", "600", "-f", "mov", output.path,
        ], output: report)
    }

    public static func thumbnail(_ clip: URL, to output: URL) throws {
        try run("ffmpeg", [
            "-loglevel", "error", "-y", "-i", clip.path, "-frames:v", "1",
            "-vf", "scale=900:506", "-pix_fmt", "rgb24", output.path,
        ])
    }
}
