import Foundation

extension Pulse {
    /// Returns an endless stream of matching events.
    ///
    ///     for try await event in pulse.subscribe(["state/dev/agents"]) {
    ///         switch event.kind {
    ///         case .reset: agents = [:]
    ///         case .event: agents = event.data
    ///         case .ready: break
    ///         }
    ///     }
    ///
    /// Filters may contain `+` (one level) and a final `#` (the rest). With
    /// `state`, the current values come first. The stream waits for a missing
    /// daemon and reconnects by itself, delivering `.reset` when that makes
    /// collected state unreliable. It throws only if the daemon rejects a filter.
    ///
    /// Canceling the task, or leaving the loop, closes the connection.
    public func subscribe(_ filters: [String], state: Bool = true) -> AsyncThrowingStream<PulseEvent, any Error> {
        let subscriber = Subscriber(
            path: path, hello: hello, request: ClientFrame(op: "sub", ref: "sub", topics: filters, state: state))
        // Pulling one event at a time leaves a backlog in the daemon, which
        // limits it, instead of in this process.
        return AsyncThrowingStream { try await subscriber.next() }
    }
}

private actor Subscriber {
    private static let firstBackoff = Duration.milliseconds(500)
    private static let maxBackoff = Duration.seconds(10)

    private let path: String
    private let hello: ClientFrame
    private let request: ClientFrame
    private var connection: Connection?
    private var refreshing = false // waiting for the snapshot that repairs a gap
    private var afterReset: PulseEvent?

    init(path: String, hello: ClientFrame, request: ClientFrame) {
        (self.path, self.hello, self.request) = (path, hello, request)
    }

    /// Returns nil when the task is canceled.
    func next() async throws -> PulseEvent? {
        if let event = afterReset {
            afterReset = nil
            return event
        }
        var backoff = Self.firstBackoff
        while !Task.isCancelled {
            do {
                if connection == nil { connection = try await connect() }
                if let event = try await handle(connection!.read()) { return event }
            } catch let error as PulseError where error.isRejection {
                disconnect() // asking again would not help
                throw error
            } catch {
                if Task.isCancelled { break }
                if connection != nil {
                    disconnect()
                    return PulseEvent(kind: .reset) // tell the caller first, then reconnect
                }
                try? await Task.sleep(for: backoff)
                backoff = min(backoff * 2, Self.maxBackoff)
            }
        }
        disconnect()
        return nil
    }

    private func connect() async throws -> Connection {
        try await withTimeout(Pulse.requestTimeout) { [path, hello, request] in
            let connection = try await Connection(path: path, hello: hello, extra: try request.line())
            _ = try await connection.read() // hello
            return connection
        }
    }

    private func disconnect() {
        connection?.close()
        connection = nil
        refreshing = false
    }

    private func handle(_ frame: ServerFrame) async throws -> PulseEvent? {
        let event: PulseEvent
        switch frame.op {
        case "dropped":
            // Ask for the current values. Until they arrive, live events go on.
            if !refreshing {
                refreshing = true
                try await connection?.send(try request.line())
            }
            return nil
        case "ok":
            event = PulseEvent(kind: .ready)
        case "event":
            guard let envelope = frame.event else { return nil }
            event = PulseEvent(envelope, replay: frame.replay)
            if !event.isReplay { return event }
        default:
            return nil
        }
        guard refreshing else { return event }
        refreshing = false
        afterReset = event
        return PulseEvent(kind: .reset)
    }
}

extension PulseError {
    fileprivate var isRejection: Bool { if case .rejected = self { true } else { false } }
}
