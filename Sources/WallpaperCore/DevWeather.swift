import Foundation

/// Settings for dev weather (issue #14): the desktop reacts to what happens in the user's projects.
public struct DevWeather: Codable, Equatable, Sendable {
    public var isOn: Bool

    public init(isOn: Bool = false) { self.isOn = isOn }

    public static let standard = DevWeather()

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
    }

    /// How strong each mood is right now, from 0 to 1.
    public struct Look: Equatable, Sendable {
        /// A test, a build or CI failed.
        public var storm: Double
        /// CI passed, or what had failed passes again.
        public var clear: Double
        /// A coding agent or CI is working.
        public var working: Double

        public init(storm: Double = 0, clear: Double = 0, working: Double = 0) {
            self.storm = storm
            self.clear = clear
            self.working = working
        }

        public static let calm = Look()
    }

    /// What one mood does at full strength.
    public struct Mood: Equatable, Sendable {
        /// Nil brings nothing down.
        public var weather: DeskWeather.Kind?
        public var amount: Double
        public var wind: Double
        public var saturation: Double
        public var brightness: Double
        public var warmth: Double

        public init(weather: DeskWeather.Kind? = nil, amount: Double = 0.5, wind: Double = 0,
                    saturation: Double = 1, brightness: Double = 1, warmth: Double = 0) {
            self.weather = weather
            self.amount = amount
            self.wind = wind
            self.saturation = saturation
            self.brightness = brightness
            self.warmth = warmth
        }

        /// This mood with the values a scene gives; the others and odd ones stay.
        func changed(by json: JSONValue?) -> Mood {
            guard case .object(let values)? = json else { return self }
            func number(_ key: String, _ old: Double, _ range: ClosedRange<Double>) -> Double {
                guard case .number(let value)? = values[key], value.isFinite else { return old }
                return min(max(value, range.lowerBound), range.upperBound)
            }
            var mood = self
            if case .string(let kind)? = values["weather"] {
                if kind == "none" { mood.weather = nil } else if let known = DeskWeather.Kind(rawValue: kind) { mood.weather = known }
            }
            mood.amount = number("amount", amount, 0...1)
            mood.wind = number("wind", wind, -1...1)
            mood.saturation = number("saturation", saturation, 0...2)
            mood.brightness = number("brightness", brightness, 0.3...1.3)
            mood.warmth = number("warmth", warmth, -1...1)
            return mood
        }
    }

    /// What each mood looks like. A scene can bring its own in the `effects` part of `scene.json`.
    public struct Mapping: Equatable, Sendable {
        public var storm = Mood(weather: .rain, amount: 0.95, wind: 0.55, saturation: 0.6, brightness: 0.72, warmth: -0.25)
        public var clear = Mood(saturation: 1.1, brightness: 1.06, warmth: 0.12)
        public var working = Mood(weather: .leaves, amount: 0.3, wind: 0.12)

        public init() {}

        public init(_ json: JSONValue?) {
            guard case .object(let moods)? = json else { return }
            storm = storm.changed(by: moods["storm"])
            clear = clear.changed(by: moods["clear"])
            working = working.changed(by: moods["working"])
        }

        /// The video's look with the moods on top of `base`, which evening lighting may have set.
        public func effects(_ look: Look, over base: VideoEffects) -> VideoEffects {
            var result = base
            for (mood, level) in [(storm, look.storm), (clear, look.clear), (working, look.working)] where level > 0 {
                result.saturation *= 1 + (mood.saturation - 1) * level
                result.brightness *= 1 + (mood.brightness - 1) * level
                result.warmth = min(1, max(-1, result.warmth + mood.warmth * level))
            }
            func round(_ value: Double) -> Double { (value * 200).rounded() / 200 }
            // A rest too faint to see must not keep the Metal path on
            return VideoEffects(saturation: round(result.saturation), brightness: round(result.brightness),
                                warmth: round(result.warmth), blur: base.blur)
        }

        /// What falls: the strongest mood that brings weather, else the user's own weather.
        public func weather(_ look: Look, over own: DeskWeather) -> DeskWeather {
            for (mood, level) in [(storm, look.storm), (working, look.working)] where level > 0 {
                guard let kind = mood.weather else { continue }
                // The amount goes all the way to nothing, so the last pieces land instead of vanishing
                return DeskWeather(isOn: true, kind: kind, amount: mood.amount * level, wind: mood.wind * level)
            }
            return own
        }
    }
}

/// Turns Pulse events into moods that rise quickly and decay back to calm.
public struct DevClimate: Equatable, Sendable {
    /// What to subscribe to.
    public static let topics = ["state/dev/agents", "state/repo/+/+/ci", "state/user/focus",
                                "dev/test/pass", "dev/test/fail", "dev/build/pass", "dev/build/fail"]
    /// A storm rages, then passes by itself.
    public static let stormLasts: TimeInterval = 60
    public static let stormFades: TimeInterval = 120

    /// A strength over time: eased from one point to the next, and steady after the last.
    struct Curve: Equatable, Sendable {
        struct Point: Equatable, Sendable {
            var date: Date
            var level: Double
        }

        private(set) var points: [Point] = []

        func level(at now: Date) -> Double {
            guard let next = points.firstIndex(where: { $0.date > now }) else { return points.last?.level ?? 0 }
            guard next > 0 else { return points[0].level }
            let (from, to) = (points[next - 1], points[next])
            let x = now.timeIntervalSince(from.date) / to.date.timeIntervalSince(from.date)
            return from.level + (to.level - from.level) * x * x * (3 - 2 * x)
        }

        /// Goes on from the level it has now through these, given as seconds from now.
        mutating func go(_ steps: [(after: TimeInterval, level: Double)], from now: Date) {
            points = [Point(date: now, level: level(at: now))] + steps.map { Point(date: now + $0.after, level: $0.level) }
        }

        /// When to look again: often while it moves fast, seldom while slow, never once it is steady.
        func nextLook(after now: Date) -> TimeInterval? {
            guard let next = points.firstIndex(where: { $0.date > now }) else { return nil }
            let left = points[next].date.timeIntervalSince(now)
            guard next > 0, points[next - 1].level != points[next].level else { return left }
            return points[next].date.timeIntervalSince(points[next - 1].date) > 30 ? min(1, left) : min(0.1, left)
        }
    }

    private var isReady = false
    private var agents = 0
    private var ci: [String: String] = [:]
    private var storm = Curve()
    private var clear = Curve()
    private var working = Curve()
    private var isWorking = false
    /// A Pulse focus session is running, so nothing may move.
    public private(set) var isFocused = false

    public init() {}

    /// All current values have arrived.
    public mutating func ready() { isReady = true }

    /// The connection is gone or events were lost: what is known may be wrong.
    public mutating func reset() { self = DevClimate() }

    public mutating func apply(_ event: DevEvent) {
        let now = event.date
        switch event.topic {
        case "state/dev/agents":
            agents = event.running
        case "state/user/focus":
            guard event.active != isFocused else { return }
            isFocused = event.active
            if isFocused {
                storm.go([(2, 0)], from: now)
                clear.go([(2, 0)], from: now)
            }
        case "dev/test/fail", "dev/build/fail":
            if !event.isReplay { fail(at: now) }
        case "dev/test/pass", "dev/build/pass":
            // Passing is the normal case; only the end of a storm is worth showing.
            if !event.isReplay, storm.level(at: now) > 0 { pass(at: now) }
        case let topic where topic.hasPrefix("state/repo/") && topic.hasSuffix("/ci"):
            guard event.status != ci[topic] else { return }
            ci[topic] = event.status
            guard !event.isReplay else { break }
            if event.status == "fail" { fail(at: now) }
            if event.status == "pass" { pass(at: now) }
        default:
            return
        }
        let works = !isFocused && (agents > 0 || ci.values.contains("running"))
        guard works != isWorking else { return }
        isWorking = works
        working.go(works ? [(5, 1)] : [(9, 0)], from: now)
    }

    private mutating func fail(at now: Date) {
        guard !isFocused else { return }
        storm.go([(3, 1), (3 + Self.stormLasts, 1), (3 + Self.stormLasts + Self.stormFades, 0)], from: now)
        clear.go([(2, 0)], from: now)
    }

    private mutating func pass(at now: Date) {
        guard !isFocused else { return }
        if storm.level(at: now) > 0 { storm.go([(8, 0)], from: now) }
        clear.go([(4, 1), (14, 1), (24, 0)], from: now)
    }

    public func look(at now: Date) -> DevWeather.Look {
        guard isReady else { return .calm }
        return .init(storm: storm.level(at: now), clear: clear.level(at: now), working: working.level(at: now))
    }

    /// How long the look may be kept without a new event; nil when it no longer changes.
    public func nextLook(after now: Date) -> TimeInterval? {
        [storm, clear, working].compactMap { $0.nextLook(after: now) }.min()
    }
}
