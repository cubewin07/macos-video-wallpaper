import Foundation
import Network
import os

/// A connection after the handshake. Canceling the calling task closes it.
actor Connection {
    private nonisolated let connection: NWConnection
    private var buffer = Data()

    /// The daemon's lines stay below 32 KiB; this only bounds memory.
    private static let maxLine = 1 << 20
    private static let maxSocketPath = 103

    /// Connects and says hello. Lines in `extra` go out in the same write.
    init(path: String, hello: ClientFrame, extra: Data = Data()) async throws {
        guard path.utf8.count <= Self.maxSocketPath else {
            throw PulseError.unavailable("the socket path is too long: \(path)")
        }
        connection = NWConnection(to: .unix(path: path), using: .tcp)
        do {
            try await start()
            try await send(try hello.line() + extra)
        } catch {
            connection.cancel()
            throw error
        }
    }

    deinit { connection.cancel() }

    /// Closes the connection after everything sent so far has gone out.
    nonisolated func close() { connection.cancel() }

    private func start() async throws {
        let once = Once()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        if once.first() { c.resume() }
                    // "Waiting" means that connecting failed and might work
                    // later. Whether to try again is the caller's decision.
                    case .waiting(let error), .failed(let error):
                        if once.first() { c.resume(throwing: PulseError.unavailable("\(error)")) }
                    case .cancelled:
                        if once.first() { c.resume(throwing: CancellationError()) }
                    default:
                        break
                    }
                }
                connection.start(queue: DispatchQueue(label: "PulseKit"))
            }
        } onCancel: {
            connection.cancel()
        }
    }

    func send(_ data: Data) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error {
                        c.resume(throwing: PulseError.unavailable("\(error)"))
                    } else {
                        c.resume()
                    }
                })
            }
        } onCancel: {
            connection.cancel()
        }
    }

    /// Returns the next frame. An `err` frame is thrown as `.rejected`. Only
    /// one task may read at a time.
    func read() async throws -> ServerFrame {
        while true {
            if let end = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                let line = buffer[buffer.startIndex..<end]
                buffer = Data(buffer[(end + 1)...])
                guard let frame = try? JSONDecoder().decode(ServerFrame.self, from: line) else {
                    throw PulseError.unavailable("the daemon sent an invalid line")
                }
                if frame.op == "err" {
                    throw PulseError.rejected(code: frame.code ?? "", message: frame.msg ?? "")
                }
                return frame
            }
            guard buffer.count < Self.maxLine else {
                throw PulseError.unavailable("the daemon sent an endless line")
            }
            buffer.append(try await receive())
        }
    }

    private func receive() async throws -> Data {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, _, error in
                    if let data, !data.isEmpty {
                        c.resume(returning: data)
                    } else {
                        c.resume(throwing: PulseError.unavailable(error.map { "\($0)" } ?? "the daemon closed the connection"))
                    }
                }
            }
        } onCancel: {
            connection.cancel()
        }
    }
}

/// Lets only the first of several callbacks resume a continuation.
private final class Once: Sendable {
    private let done = OSAllocatedUnfairLock(initialState: false)

    func first() -> Bool {
        done.withLock { done in
            defer { done = true }
            return !done
        }
    }
}

/// Runs `body` and cancels it after `limit`.
func withTimeout<T: Sendable>(_ limit: Duration, _ body: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask(operation: body)
        group.addTask {
            try await Task.sleep(for: limit)
            throw PulseError.unavailable("the daemon did not answer in time")
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
