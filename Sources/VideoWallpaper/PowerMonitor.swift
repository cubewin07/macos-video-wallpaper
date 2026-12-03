import Foundation
import IOKit.ps
import notify
import WallpaperCore

/// Watches the power source and thermal state, and reports every change on the main actor.
@MainActor
final class PowerMonitor {
    private(set) var conditions = PowerMonitor.read()
    var onChange: (() -> Void)?
    private var token: Int32 = 0

    func start() {
        // Posted when the Mac switches between battery and power adapter.
        notify_register_dispatch(kIOPSNotifyPowerSource, &token, .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // Posted on any thread.
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    private func update() {
        let now = Self.read()
        guard now != conditions else { return }
        conditions = now
        onChange?()
    }

    nonisolated static func read() -> PowerConditions {
        let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue()
        let source = info.flatMap { IOPSGetProvidingPowerSourceType($0)?.takeUnretainedValue() as String? }
        return PowerConditions(onBattery: source == kIOPMBatteryPowerKey,
                               thermalState: ProcessInfo.processInfo.thermalState)
    }
}
