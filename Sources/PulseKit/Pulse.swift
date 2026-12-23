import Foundation

/// A client for Pulse, the local event bus.
///
///     let pulse = Pulse(client: "my-app/1.0")
///     await pulse.publish("dev/test/fail", data: ["repo": "me/project"])
///
/// Apps in the App Sandbox cannot reach the daemon's socket.
public struct Pulse: Sendable {
    static let publishTimeout = Duration.milliseconds(50)
    static let requestTimeout = Duration.seconds(2)
    static let maxData = 8 * 1024

    let path: String
    let hello: ClientFrame
    private let src: String

    /// - Parameters:
    ///   - client: Identifies the program as "name/version".
    ///   - socketPath: Overrides the path of the daemon's socket.
    public init(client: String, socketPath: String? = nil) {
        path = socketPath ?? Self.defaultSocketPath()
        hello = ClientFrame(op: "hello", proto: 1, client: client)
        src = "\(client.prefix { $0 != "/" })@\(Self.hostName())"
    }

    /// Sends an event without waiting for an answer.
    ///
    /// Takes at most about 50 ms. Returns false if the daemon is unavailable or
    /// `data` exceeds 8 KiB. An event that the daemon rejects still returns
    /// true: try it once with `pulse emit --strict`. Two quick events may
    /// arrive swapped.
    ///
    /// - Parameters:
    ///   - retain: Makes the event the topic's current value. Without `data`, it
    ///     clears the value instead.
    ///   - ttl: Seconds until a retained value expires; 0 means never.
    @discardableResult
    public func publish(
        _ topic: String, data: [String: JSONValue]? = nil, retain: Bool = false, ttl: Int = 0,
        sens: PulseEvent.Sensitivity? = nil
    ) async -> Bool {
        let event = Envelope(
            topic: topic, ts: Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)), src: src,
            data: data, sens: sens?.rawValue, retain: retain ? true : nil, ttl: ttl == 0 ? nil : ttl)
        do {
            if let data, try JSONEncoder().encode(data).count > Self.maxData { return false }
            // One write: the daemon handles all of it even after we hang up.
            let line = try ClientFrame(op: "pub", event: event).line()
            try await withTimeout(Self.publishTimeout) { [path, hello] in
                try await Connection(path: path, hello: hello, extra: line).close()
            }
            return true
        } catch {
            return false
        }
    }

    /// Returns the current values whose topic matches, oldest first.
    public func get(_ pattern: String = "state/#") async throws -> [PulseEvent] {
        try await withTimeout(Self.requestTimeout) { [path, hello] in
            let request = try ClientFrame(op: "get", ref: "get", topic: pattern).line()
            let connection = try await Connection(path: path, hello: hello, extra: request)
            defer { connection.close() }
            var values: [PulseEvent] = []
            while true {
                let frame = try await connection.read()
                if frame.op == "ok", frame.ref == "get" { return values }
                if frame.op == "event", let event = frame.event {
                    values.append(PulseEvent(event, replay: frame.replay))
                }
            }
        }
    }

    /// The daemon's socket path, by the same rules as the `pulse` command.
    static func defaultSocketPath(_ env: [String: String] = ProcessInfo.processInfo.environment) -> String {
        func absolute(_ path: String) -> String { URL(fileURLWithPath: path).standardizedFileURL.path }
        if let path = env["PULSED_SOCKET"], !path.isEmpty { return absolute(path) }
        if let dir = env["PULSED_STATE_DIR"], !dir.isEmpty { return absolute(dir) + "/pulsed.sock" }
        return (env["HOME"] ?? NSHomeDirectory()) + "/.local/state/pulsed/pulsed.sock"
    }

    /// ProcessInfo.hostName may wait for DNS.
    private static func hostName() -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        guard gethostname(&buffer, buffer.count - 1) == 0 else { return "unknown" }
        let name = String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
        return name.prefix { $0 != "." }.lowercased()
    }
}
