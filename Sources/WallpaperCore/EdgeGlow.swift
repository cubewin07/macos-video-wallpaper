import Foundation

/// Settings for the edge glow (issue #15): a thin line along the screen edges, above all windows,
/// that shows what coding agents, tests and CI are doing.
public struct EdgeGlow: Codable, Equatable, Sendable {
    public static let thicknessRange = 2.0...6.0

    public var isOn: Bool
    /// In points.
    public var thickness: Double
    /// Only on the monitor in use instead of on all of them.
    public var activeDisplayOnly: Bool

    public init(isOn: Bool = false, thickness: Double = 4, activeDisplayOnly: Bool = false) {
        self.isOn = isOn
        self.thickness = thickness
        self.activeDisplayOnly = activeDisplayOnly
    }

    public static let standard = EdgeGlow()

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        let saved = try values.decodeIfPresent(Double.self, forKey: .thickness) ?? Self.standard.thickness
        thickness = min(max(saved, Self.thicknessRange.lowerBound), Self.thicknessRange.upperBound)
        activeDisplayOnly = try values.decodeIfPresent(Bool.self, forKey: .activeDisplayOnly) ?? false
    }

    /// What the glow says.
    public enum Status: String, CaseIterable, Sendable {
        /// Nothing to show: no glow.
        case calm
        /// An agent or CI is working: blue, slowly drifting.
        case running
        /// An agent waits for the user: amber, pulsing.
        case attention
        /// CI, a test or a build failed: red.
        case failed
    }

    public struct Look: Equatable, Sendable {
        public var status: Status
        public var pulses: Bool

        public init(_ status: Status, pulses: Bool = false) {
            self.status = status
            self.pulses = pulses
        }

        public static let calm = Look(.calm)
    }
}

/// One event from Pulse, the local event bus, reduced to what the glow reads. A cleared value has
/// no data, so its fields keep their defaults.
public struct DevEvent: Sendable {
    public var topic: String
    public var date: Date
    /// The value from before the app connected, not news.
    public var isReplay: Bool
    public var status: String?
    public var running: Int
    public var waiting: Int
    public var active: Bool

    public init(_ topic: String, at date: Date, isReplay: Bool = false, status: String? = nil,
                running: Int = 0, waiting: Int = 0, active: Bool = false) {
        self.topic = topic
        self.date = date
        self.isReplay = isReplay
        self.status = status
        self.running = running
        self.waiting = waiting
        self.active = active
    }
}

/// What is going on in the user's projects, collected from Pulse events, and how the glow shows it.
/// The mapping is agreed on in docs/consumers.md of the Pulse repository.
public struct DevActivity: Equatable, Sendable {
    /// What to subscribe to.
    public static let topics = ["state/dev/agents", "state/repo/+/+/ci", "state/user/focus",
                                "dev/test/fail", "dev/build/fail"]
    /// A test or build that just failed is news for this long.
    public static let failureLasts: TimeInterval = 5
    /// Pulse remembers a CI status for a day, but a red edge all day is too much.
    public static let ciFailureLasts: TimeInterval = 5 * 60

    private struct CI: Equatable, Sendable {
        var status: String
        var since: Date
    }

    private var isReady = false
    private var running = 0
    private var waiting = 0
    private var ci: [String: CI] = [:]
    private var lastFailure: Date?
    /// A Pulse focus session is running, so nothing may glow.
    public private(set) var isFocused = false

    public init() {}

    /// All current values have arrived. Before that, every one of them would flicker by.
    public mutating func ready() { isReady = true }

    /// The connection is gone or events were lost: what is known may be wrong.
    public mutating func reset() { self = DevActivity() }

    public mutating func apply(_ event: DevEvent) {
        switch event.topic {
        case "state/dev/agents":
            (running, waiting) = (event.running, event.waiting)
        case "state/user/focus":
            isFocused = event.active
        case "dev/test/fail", "dev/build/fail":
            if !event.isReplay { lastFailure = event.date }
        case let topic where topic.hasPrefix("state/repo/") && topic.hasSuffix("/ci"):
            // Pulse repeats a status now and then; only a different one starts the clock again.
            guard event.status != ci[topic]?.status else { return }
            ci[topic] = event.status.map { CI(status: $0, since: event.date) }
        default:
            break
        }
    }

    /// The most urgent thing wins.
    public func look(at now: Date) -> EdgeGlow.Look {
        guard isReady, !isFocused else { return .calm }
        if waiting > 0 { return .init(.attention, pulses: true) }
        if ends.ci.contains(where: { $0 > now }) { return .init(.failed) }
        if let end = ends.failure, end > now { return .init(.failed, pulses: true) }
        if running > 0 || ci.values.contains(where: { $0.status == "running" }) { return .init(.running) }
        return .calm
    }

    /// When the look may change without a new event.
    public func nextChange(after now: Date) -> Date? {
        (ends.ci + [ends.failure].compactMap { $0 }).filter { $0 > now }.min()
    }

    private var ends: (ci: [Date], failure: Date?) {
        (ci.values.filter { $0.status == "fail" }.map { $0.since + Self.ciFailureLasts },
         lastFailure.map { $0 + Self.failureLasts })
    }
}
