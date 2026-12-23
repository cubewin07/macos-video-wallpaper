import Foundation

/// What a subscription delivers.
public struct PulseEvent: Sendable, Hashable {
    public enum Kind: Sendable {
        /// Something was published.
        case event
        /// Events were lost or the daemon went away. Forget all state collected
        /// so far; the current values follow as soon as they are known.
        case reset
        /// All current values have been delivered.
        case ready
    }

    public enum Sensitivity: String, Sendable, Codable {
        case normal, `private`, secret
    }

    public var kind = Kind.event
    /// Empty unless `kind` is `.event`, so code that compares topics can ignore
    /// the other kinds.
    public var topic = ""
    public var data: [String: JSONValue] = [:]
    public var id = ""
    /// When it happened: RFC 3339, UTC, milliseconds.
    public var ts = ""
    public var src = ""
    public var sens = Sensitivity.normal
    public var retain = false
    public var ttl = 0
    /// The current value from before the subscription. Update displays, but do
    /// not animate it as if it had just happened.
    public var isReplay = false
    /// The topic's current value was removed.
    public var isCleared = false
}

public enum PulseError: Error, Equatable {
    /// The daemon is not running or did not answer.
    case unavailable(String)
    /// The daemon refused a request, for example because of an invalid topic.
    case rejected(code: String, message: String)
}

struct Envelope: Codable {
    var topic: String
    var id: String?
    var ts: String?
    var src: String?
    var data: [String: JSONValue]?
    var sens: String?
    var retain: Bool?
    var ttl: Int?
}

struct ClientFrame: Encodable {
    var op: String
    var ref: String?
    var proto: Int?
    var client: String?
    var event: Envelope?
    var topic: String?
    var topics: [String]?
    var state: Bool?

    /// One line of the protocol.
    func line() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return try encoder.encode(self) + [UInt8(ascii: "\n")]
    }
}

/// Decoding ignores unknown fields, which newer daemons may send.
struct ServerFrame: Decodable {
    var op: String
    var ref: String?
    var event: Envelope?
    var replay: String?
    var code: String?
    var msg: String?
}

extension PulseEvent {
    init(_ envelope: Envelope, replay: String?) {
        topic = envelope.topic
        data = envelope.data ?? [:]
        id = envelope.id ?? ""
        ts = envelope.ts ?? ""
        src = envelope.src ?? ""
        // An unknown value can only come from a newer daemon: be careful with it.
        sens = envelope.sens.map { Sensitivity(rawValue: $0) ?? .secret } ?? .normal
        retain = envelope.retain ?? false
        ttl = envelope.ttl ?? 0
        isReplay = replay != nil
        isCleared = retain && envelope.data == nil // an empty object is a value
    }
}
