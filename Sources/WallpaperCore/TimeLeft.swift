import Foundation

/// Estimates the time left of a step from the share done so far and when it started.
public struct TimeLeft: Sendable {
    private var start: Date?

    public init() {}

    /// Seconds left (rounded up), or nil until there is enough to go on: a second of work and 3% done.
    public mutating func update(done: Double, now: Date = Date()) -> Int? {
        guard let start else {
            start = now
            return nil
        }
        let elapsed = now.timeIntervalSince(start)
        guard elapsed >= 1, done >= 0.03 else { return nil }
        // The average rate since the start is steadier than the latest one.
        return Int((elapsed * (1 - min(done, 1)) / done).rounded(.up))
    }

    /// "about 12 s left", "about 2 min left", or "a few seconds left".
    public static func text(_ seconds: Int) -> String {
        switch seconds {
        case ..<5: "a few seconds left"
        case ..<60: "about \(seconds) s left"
        default: "about \((seconds + 59) / 60) min left"
        }
    }
}
