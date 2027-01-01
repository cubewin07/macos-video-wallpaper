import Foundation
import WallpaperCore

/// Knows whether it is dawn, day, dusk or night outside and, if asked to, whether it rains (#10).
/// The sun is worked out here; only the rain needs the network, every half hour.
@MainActor
final class SkyWatch {
    /// Called when the variants to play change, or asking about the rain starts or stops failing.
    var onChange: (() -> Void)?
    /// Scene variants to play now, best first; empty while off.
    private(set) var variants: [String] = [] {
        didSet { if variants != oldValue { onChange?() } }
    }
    private(set) var isRaining = false
    private(set) var rainFailed = false { didSet { if rainFailed != oldValue { onChange?() } } }
    private var settings = DayScenes.standard
    private var timer: Timer?
    private var asking: Task<Void, Never>?
    private var askedAt: Date?

    /// The chosen place, or the main city of the time zone.
    static func place(_ settings: DayScenes) -> (name: String, place: Place)? {
        if let place = settings.place { return ("your place", place) }
        return Place.cityOfThisMac()
    }

    func sync(_ settings: DayScenes) {
        if settings.place != self.settings.place || settings.followsRain != self.settings.followsRain {
            asking?.cancel()
            (asking, askedAt, isRaining, rainFailed) = (nil, nil, false, false)
        }
        self.settings = settings
        if settings.isOn, timer == nil {
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !settings.isOn {
            timer?.invalidate()
            timer = nil
            asking?.cancel()
            // Switched on again, it asks at once
            (asking, askedAt) = (nil, nil)
        }
        look()
    }

    private func look() {
        guard settings.isOn, let place = Self.place(settings)?.place else { return variants = [] }
        variants = DayScenes.variants(Sun.part(at: .now, place: place), isRaining: settings.followsRain && isRaining)
        // Drawing the interface to files must not go online.
        guard settings.followsRain, asking == nil, !Snapshots.isActive,
              RainReport.isDue(at: .now, askedAt: askedAt, failed: rainFailed) else { return }
        askedAt = .now
        asking = Task { [weak self] in
            var request = URLRequest(url: RainReport.url(for: place), timeoutInterval: 20)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let answer = try? await URLSession.shared.data(for: request).0
            guard let self, !Task.isCancelled else { return }
            asking = nil
            let rain = answer.flatMap(RainReport.isRaining)
            rainFailed = rain == nil
            // Offline, the last known weather would soon be wrong.
            isRaining = rain ?? false
            look()
        }
    }
}
