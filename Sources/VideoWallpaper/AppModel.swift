import AppKit
import WallpaperCore

/// The remembered choices and the player that follows them.
@MainActor
final class AppModel {
    let player = Player()
    let library = Library.standard()
    let power = PowerMonitor()
    let windows = WindowGeometry()
    /// Shown only by features that draw above other apps.
    let overlays = OverlayWindows()
    /// Called after power conditions or covered monitors change, so open views can update.
    var onPlaybackChange: (() -> Void)?
    private let file: URL
    private(set) var settings: AppSettings
    /// True while a lock screen video is being added or removed. Quitting waits for it.
    var isChangingLockScreen = false {
        didSet {
            guard !isChangingLockScreen else { return }
            let waiting = whenIdle
            whenIdle = []
            waiting.forEach { $0() }
        }
    }
    var whenIdle: [@MainActor () -> Void] = []
    /// Set once the user chose to quit during a change, so its cancellation is not shown as an error.
    var isQuitting = false

    init() {
        file = AppSettings.file(in: library.support)
        settings = AppSettings.load(from: file)
    }

    func start() {
        // A developer switch until a feature (screen-time lighting, #11) sets effects; see docs/render-pipeline.md.
        if let text = ProcessInfo.processInfo.environment["VWALL_EFFECTS"] {
            if let effects = VideoEffects(parsing: text) { player.effects = effects }
            else { player.log("VWALL_EFFECTS not understood: \(text)") }
        }
        player.observeSystem()
        applySettings()
        applyDockPolicy()
        power.onChange = { [weak self] in
            self?.applyPowerPauses()
            self?.onPlaybackChange?()
        }
        power.start()
        applyPowerPauses()
        windows.onChange = { [weak self] in self?.applyCoveredDisplays() }
        applyWindowWatching()
    }

    /// Reads windows only while it can matter: the setting is on and a desktop has a video.
    private func applyWindowWatching() {
        let needed = settings.pausesWhenCovered && settings.hasDesktopVideo
        if needed && !windows.isRunning { windows.start() }
        if !needed && windows.isRunning { windows.stop() }
        applyCoveredDisplays()
    }

    private func applyCoveredDisplays() {
        let covered = windows.isRunning ? windows.coveredDisplays() : []
        guard covered != player.coveredDisplays else { return }
        player.coveredDisplays = covered
        onPlaybackChange?()
    }

    func applyDockPolicy() {
        NSApp.setActivationPolicy(settings.showsInDock ? .regular : .accessory)
    }

    /// Saves the change before it takes effect.
    func update(_ change: (inout AppSettings) -> Void) throws {
        var changed = settings
        change(&changed)
        try changed.save(to: file)
        let desktopsChanged = changed.videos != settings.videos || changed.panorama != settings.panorama
            || changed.panoramaDisplays != settings.panoramaDisplays
        settings = changed
        if desktopsChanged { applySettings() }
        applyPowerPauses()
        applyWindowWatching()
    }

    /// Battery and heat each pause playback until they clear; the user's own pause is separate.
    private func applyPowerPauses() {
        let pauses = settings.powerPauses(power.conditions)
        player.log("power: battery=\(power.conditions.onBattery) thermal=\(power.conditions.thermalState.rawValue)")
        for pause in PowerPause.allCases { player.set(pause.rawValue, paused: pauses.contains(pause)) }
    }

    /// Picks up video files that were missing and are back.
    func refreshPlayer() { applySettings() }

    private func applySettings() {
        // Panorama first, so per-monitor windows are not opened just to be closed.
        player.panoramaDisplays = settings.panoramaDisplays.map(Set.init)
        player.panorama = settings.panorama.map { URL(fileURLWithPath: $0) }
        player.videos = settings.videos.mapValues { URL(fileURLWithPath: $0) }
    }
}
