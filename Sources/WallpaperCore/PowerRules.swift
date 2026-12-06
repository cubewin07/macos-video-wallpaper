import Foundation

/// What the Mac is running on and how hot it is, as far as playback cares.
public struct PowerConditions: Equatable, Sendable {
    public var onBattery: Bool
    public var thermalState: ProcessInfo.ThermalState

    public init(onBattery: Bool, thermalState: ProcessInfo.ThermalState) {
        self.onBattery = onBattery
        self.thermalState = thermalState
    }

    /// Window-aware Metal effects and fast window polling turn off automatically on battery
    /// or under serious thermal pressure (issues #6, #12), even if playback itself keeps going.
    public var disablesHeavyEffects: Bool {
        onBattery || thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }
}

/// Why desktop videos stop to save power. Each one clears on its own.
public enum PowerPause: String, CaseIterable, Sendable {
    case battery
    case heat
}

extension AppSettings {
    /// macOS asks apps to cut work from `.serious` on; `.fair` is normal warm running.
    public func powerPauses(_ conditions: PowerConditions) -> Set<PowerPause> {
        var pauses: Set<PowerPause> = []
        if pausesOnBattery && conditions.onBattery { pauses.insert(.battery) }
        if pausesWhenHot && conditions.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
            pauses.insert(.heat)
        }
        return pauses
    }
}
