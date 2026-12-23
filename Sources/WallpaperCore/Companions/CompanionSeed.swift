import CoreGraphics
import Foundation

/// Deterministic per-display hashing so multi-monitor companions diverge cleanly (#17).
public enum CompanionSeed {
    /// 64-bit FNV-1a hash of a display identifier string.
    public static func hash(_ displayID: String) -> UInt64 {
        var result: UInt64 = 14695981039346656037
        let prime: UInt64 = 1099511628211
        for byte in displayID.utf8 {
            result ^= UInt64(byte)
            result &*= prime
        }
        return result
    }
}

/// Deterministic SplitMix64 pseudo-random generator for per-monitor companion seeding.
public struct CompanionRNG: Equatable, Sendable {
    private var state: UInt64

    public init(seed: UInt64, monitorIndex: Int, salt: UInt64 = 0) {
        let indexMix = UInt64(bitPattern: Int64(monitorIndex &+ 1)) &* 0x9E3779B97F4A7C15
        let mixed = seed ^ indexMix ^ salt
        self.state = mixed == 0 ? 0x9E3779B97F4A7C15 : mixed
    }

    public mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// Uniform value in `[0, 1)`.
    public mutating func nextDouble() -> Double {
        Double(nextUInt64() >> 11) / Double(1 << 53)
    }

    public mutating func nextDouble(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * nextDouble()
    }

    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(bitPattern: Int64(range.upperBound &- range.lowerBound))
        if span == UInt64.max {
            return Int(bitPattern: UInt(truncatingIfNeeded: nextUInt64()))
        }
        let offset = nextUInt64() % (span &+ 1)
        return range.lowerBound &+ Int(bitPattern: UInt(truncatingIfNeeded: offset))
    }

    public mutating func nextBool() -> Bool {
        (nextUInt64() & 1) == 0
    }
}

/// Shared angle & scale math utilities across desktop companions.
public enum CompanionMath {
    public static func blendAngle(_ a: Double, _ b: Double, weight: Double) -> Double {
        let diff = atan2(sin(b - a), cos(b - a))
        return a + diff * min(1, max(0, weight))
    }

    public static func stepAngle(from current: Double, to target: Double, maxDelta: Double) -> Double {
        let diff = atan2(sin(target - current), cos(target - current))
        if abs(diff) <= maxDelta { return target }
        return current + (diff >= 0 ? maxDelta : -maxDelta)
    }

    /// Maps `InteractiveWallpaper.size` (`140...600`, default `320`) smoothly onto `0.65...1.45` (`1.0` at `320`).
    public static func scaleFactor(for sizeSetting: Double) -> Double {
        let clamped = min(600, max(140, sizeSetting))
        if clamped <= 320 {
            return 0.65 + (clamped - 140) / 180.0 * 0.35
        } else {
            return 1.0 + (clamped - 320) / 280.0 * 0.45
        }
    }
}
