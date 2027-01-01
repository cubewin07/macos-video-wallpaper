import Foundation

/// Reads the day from the tools that know it: Pulse's recorder and, if asked, GitHub.
/// These wait for a program, so call them off the main thread.
public enum DayHistory {
    /// Apps started from Finder or at login get a minimal PATH; Pulse installs itself in `~/.local/bin`.
    private static var environment: [String: String] {
        var environment = Encode.environment
        environment["PATH", default: ""] += ":" + FileManager.default.homeDirectoryForCurrentUser.path + "/.local/bin"
        return environment
    }

    /// `day` is `YYYY-MM-DD`. Works while Pulse itself is not running.
    public static func summary(of day: String) throws -> DaySummary {
        let result = try run("pulse", ["query", "--day", day, "--summary"])
        if let problem = problem(status: result.status, error: result.error) { throw ToolError(problem) }
        return try DaySummary(json: result.output)
    }

    /// When the running focus session ends, or nil without one.
    public static func focusEnd(on day: String, now: Date) -> Date? {
        guard let result = try? run("pulse", ["query", "--day", day, "--topic", "user/focus/+", "--format", "json"]),
              result.status == 0 else { return nil }
        return focusEnd(events: String(decoding: result.output, as: UTF8.self), now: now)
    }

    /// Nil if `gh` is missing, signed out or offline: the recap then plays without them.
    public static func pullRequests(on date: Date, calendar: Calendar = .current) -> PullRequests? {
        let span = searchRange(date, calendar: calendar)
        func count(_ filter: String) -> Int? {
            guard let result = try? run("gh", ["search", "prs", "--author=@me", filter, span, "--limit", "100", "--json", "number"]),
                  result.status == 0 else { return nil }
            return (try? JSONSerialization.jsonObject(with: result.output) as? [Any])?.count
        }
        guard let opened = count("--created"), let merged = count("--merged-at") else { return nil }
        return PullRequests(opened: opened, merged: merged)
    }

    // MARK: - Reading what the tools say

    /// Why there is no summary, in words for the interface.
    static func problem(status: Int32, error: String) -> String? {
        if status == 0 { return nil }
        if status == 127 { return "Pulse is not installed" }
        if error.contains("unknown command") { return "Your version of Pulse keeps no history; update it to 0.4 or later" }
        if error.contains("nothing has been recorded") { return "Pulse has not recorded anything yet" }
        return "Pulse could not read its history"
    }

    static func focusEnd(events: String, now: Date) -> Date? {
        struct Event: Decodable {
            struct Payload: Decodable { var until: String? }
            var topic: String
            var data: Payload?
        }
        guard let line = events.split(separator: "\n").last,
              let event = try? JSONDecoder().decode(Event.self, from: Data(line.utf8)),
              event.topic == "user/focus/start", let text = event.data?.until else { return nil }
        let end = (try? Date(text, strategy: .iso8601))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        return end.flatMap { $0 > now ? $0 : nil }
    }

    /// The whole local day as GitHub's search takes it, with the offset it has then.
    static func searchRange(_ date: Date, calendar: Calendar) -> String {
        let start = calendar.startOfDay(for: date)
        let end = (calendar.date(byAdding: .day, value: 1, to: start) ?? start).addingTimeInterval(-1)
        let style = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: calendar.timeZone)
        return "\(start.formatted(style))..\(end.formatted(style))"
    }

    // MARK: - Running them

    private static func run(_ tool: String, _ arguments: [String], timeout: TimeInterval = 20) throws
        -> (status: Int32, output: Data, error: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let (output, errors) = (Pipe(), Pipe())
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        // A tool that hangs must not leave the recap waiting for ever
        let stop = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: stop)
        defer { stop.cancel() }
        // Errors are a line or two, which fit in the pipe while the output is read
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let error = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, data, error)
    }
}
