import Foundation

/// When evening lighting warms and dims the desktop (issue #11). Times are minutes after
/// midnight in the Mac's time zone.
public struct EveningLighting: Codable, Equatable, Sendable {
    public var isOn: Bool
    /// Warmth fades in from here over `fadeIn` minutes.
    public var evening: Int
    /// Dimming fades in over the hour before; from here until `wake` is the wind-down.
    public var bedtime: Int
    /// Everything fades back over `fadeOut` minutes from here.
    public var wake: Int
    /// 0 to 1: how warm the evening gets.
    public var warmth: Double
    /// 0 to 0.6: how much darker the picture gets at bedtime.
    public var dimming: Double

    public static let fadeIn = 90
    public static let dimLead = 60
    public static let fadeOut = 30

    public init(isOn: Bool = false, evening: Int = 19 * 60, bedtime: Int = 23 * 60, wake: Int = 7 * 60,
                warmth: Double = 0.6, dimming: Double = 0.3) {
        self.isOn = isOn
        self.evening = evening
        self.bedtime = bedtime
        self.wake = wake
        self.warmth = warmth
        self.dimming = dimming
    }

    public static let standard = EveningLighting()

    /// When the evening really starts. Both menus allow an evening after bedtime (22:00 with bed
    /// at 21:00); counted from the evening, that bedtime would be the next day's and the warm look
    /// would last almost all day. A bedtime more than 12 hours after `evening` is taken as before
    /// it, and the evening then starts an hour before bed so bedtime still eases in.
    public var start: Int {
        let gap = ((bedtime - evening) % 1440 + 1440) % 1440
        return gap > 720 ? bedtime - Self.dimLead : evening
    }

    /// Keys added later may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = EveningLighting.standard
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? standard.isOn
        evening = try values.decodeIfPresent(Int.self, forKey: .evening) ?? standard.evening
        bedtime = try values.decodeIfPresent(Int.self, forKey: .bedtime) ?? standard.bedtime
        wake = try values.decodeIfPresent(Int.self, forKey: .wake) ?? standard.wake
        warmth = try values.decodeIfPresent(Double.self, forKey: .warmth) ?? standard.warmth
        dimming = try values.decodeIfPresent(Double.self, forKey: .dimming) ?? standard.dimming
    }

    /// Ready-made warmth and dimming, so most people need no sliders.
    public enum Strength: String, CaseIterable, Sendable {
        case gentle, medium, strong

        public var title: String { rawValue.capitalized }
        public var warmth: Double { [Strength.gentle: 0.35, .medium: 0.6, .strong: 0.85][self]! }
        public var dimming: Double { [Strength.gentle: 0.15, .medium: 0.3, .strong: 0.5][self]! }
    }

    /// The preset these values match, or nil for values set some other way.
    public var strength: Strength? {
        get { Strength.allCases.first { abs($0.warmth - warmth) < 0.005 && abs($0.dimming - dimming) < 0.005 } }
        set {
            guard let newValue else { return }
            warmth = newValue.warmth
            dimming = newValue.dimming
        }
    }

    /// The three times a person sets.
    public enum Time: Sendable {
        case evening, bedtime, wake
    }

    public subscript(time: Time) -> Int {
        get { switch time { case .evening: evening; case .bedtime: bedtime; case .wake: wake } }
        set { switch time { case .evening: evening = newValue; case .bedtime: bedtime = newValue; case .wake: wake = newValue } }
    }

    /// One moment in the evening, in plain words.
    public struct Step: Equatable, Sendable {
        /// Minutes after midnight.
        public let minute: Int
        public let title: String
        public let detail: String
        /// The setting this time comes from, or nil when it follows from another (the hour before bed).
        public let setting: Time?
        /// While the clock is in this phase, this step is the one happening now.
        public let phase: SceneClockState.Phase
    }

    /// What happens at each time, in order through the night.
    public var steps: [Step] {
        let text = Self.clockText
        return [
            Step(minute: start, title: "Evening",
                 detail: "Videos start turning warmer, fully warm by \(text(start + Self.fadeIn)).",
                 setting: .evening, phase: .evening),
            Step(minute: bedtime - Self.dimLead, title: "Hour before bed",
                 detail: "Videos slowly get darker, darkest at bedtime.", setting: nil, phase: .beforeBed),
            Step(minute: bedtime, title: "Bedtime",
                 detail: "Warm and dark until you wake. Scenes with a night version play it.",
                 setting: .bedtime, phase: .windDown),
            Step(minute: wake, title: "Wake up",
                 detail: "Back to the normal look by \(text(wake + Self.fadeOut)); night versions switch back.",
                 setting: .wake, phase: .morning),
        ]
    }

    /// Times offered for a setting, every 30 minutes, plus the current value if it is in between.
    public func choices(for setting: Time) -> [Int] {
        let range: (from: Int, count: Int) = switch setting {
        case .evening: (15 * 60, 15)
        case .bedtime: (20 * 60, 15)
        case .wake: (4 * 60, 15)
        }
        var minutes = (0..<range.count).map { (range.from + $0 * 30) % 1440 }
        let current = self[setting]
        if !minutes.contains(current) {
            minutes.append(current)
            minutes.sort { ($0 - range.from + 1440) % 1440 < ($1 - range.from + 1440) % 1440 }
        }
        return minutes
    }

    /// "19:00" for 1140.
    public static func clockText(_ minutes: Int) -> String {
        let minutes = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

/// What the scene clock says for a moment: the look for desktop videos, and which scene variant
/// to prefer. Shared by evening lighting (#11) and, later, time-of-day scenes (#10).
public struct SceneClockState: Equatable, Sendable {
    public enum Phase: String, Sendable {
        /// No grade.
        case day
        /// Warmth fading in or full.
        case evening
        /// The hour before bedtime: warm and getting dimmer.
        case beforeBed
        /// Bedtime until wake: warm, dim, and scenes play their `night` variant.
        case windDown
        /// Fading back to the day look after wake.
        case morning
    }

    public let phase: Phase
    public let effects: VideoEffects
    /// The scene variant kind to play when a scene has it, such as "night"; nil for the default.
    public var preferredVariant: String? { phase == .windDown ? "night" : nil }
}

public enum SceneClock {
    /// The state at `date`. Off, it is always the day look.
    public static func state(at date: Date, lighting: EveningLighting, calendar: Calendar = .current) -> SceneClockState {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let minute = Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
        return state(atMinute: minute, lighting: lighting)
    }

    /// The state at a minute of the day (0 to 1440).
    public static func state(atMinute minute: Double, lighting: EveningLighting) -> SceneClockState {
        guard lighting.isOn else { return SceneClockState(phase: .day, effects: .none) }
        // Count everything from the evening start, so a bedtime after midnight needs no special case.
        func since(_ start: Int) -> Double { (minute - Double(start)).truncatingRemainder(dividingBy: 1440) }
        func wrap(_ value: Double) -> Double { value < 0 ? value + 1440 : value }
        let evening = lighting.start
        let now = wrap(since(evening))
        let bed = wrap(Double(lighting.bedtime - evening).truncatingRemainder(dividingBy: 1440))
        // Wake comes after bedtime; a wake set before it is taken as bedtime itself.
        let wake = max(bed, wrap(Double(lighting.wake - evening).truncatingRemainder(dividingBy: 1440)))
        let fadeOutEnd = wake + Double(EveningLighting.fadeOut)

        let warm: Double
        let dim: Double
        let phase: SceneClockState.Phase
        if now < wake {
            warm = smooth(now / Double(EveningLighting.fadeIn))
            let dimStart = bed - Double(EveningLighting.dimLead)
            dim = now >= bed ? 1 : smooth((now - dimStart) / Double(EveningLighting.dimLead))
            phase = now >= bed ? .windDown : (now >= dimStart ? .beforeBed : .evening)
        } else if now < fadeOutEnd {
            let left = 1 - smooth((now - wake) / Double(EveningLighting.fadeOut))
            warm = left
            dim = left
            phase = .morning
        } else {
            return SceneClockState(phase: .day, effects: .none)
        }

        let strength = min(1, max(0, lighting.warmth))
        let darkness = min(0.6, max(0, lighting.dimming))
        // Too faint to see: keep the plain look, which costs nothing (the Metal path does).
        guard strength * warm >= visible || darkness * dim >= visible else {
            return SceneClockState(phase: phase, effects: .none)
        }
        let effects = VideoEffects(saturation: 1 - 0.2 * dim, brightness: 1 - darkness * dim, warmth: strength * warm)
        return SceneClockState(phase: phase, effects: rounded(effects))
    }

    /// The next minute (after `minute`) at which the look starts changing, for a short caption.
    public static func nextChange(after minute: Int, lighting: EveningLighting) -> (minute: Int, what: String)? {
        guard lighting.isOn else { return nil }
        let events = [(lighting.start, "warmer from"), (lighting.bedtime - EveningLighting.dimLead, "dimmer from"),
                      (lighting.wake, "back to normal from")]
        return events.map { (minute: (($0.0 % 1440) + 1440) % 1440, what: $0.1) }
            .min { distance(from: minute, to: $0.minute) < distance(from: minute, to: $1.minute) }
    }

    private static func distance(from: Int, to: Int) -> Int { ((to - from) % 1440 + 1440) % 1440 }

    /// Smaller warmth or dimming than this is drawn as no grade at all.
    static let visible = 0.03

    /// 0 to 1 with soft ends, so ramps start and finish gently.
    private static func smooth(_ value: Double) -> Double {
        let x = min(1, max(0, value))
        return x * x * (3 - 2 * x)
    }

    private static func rounded(_ effects: VideoEffects) -> VideoEffects {
        func round(_ value: Double) -> Double { (value * 100).rounded() / 100 }
        return VideoEffects(saturation: round(effects.saturation), brightness: round(effects.brightness),
                            warmth: round(effects.warmth), blur: effects.blur)
    }
}
