import AppKit
import WallpaperCore

/// The remembered choices and the player that follows them.
@MainActor
final class AppModel {
    let player = Player()
    let library = Library.standard()
    let power = PowerMonitor()
    let windows = WindowGeometry()
    let clicks = ClickMonitor()
    let companions = CompanionStage()
    let lockScreenRefresher = LockScreenRefresher()
    /// Shown only by features that draw above other apps.
    let overlays = OverlayWindows()
    private(set) lazy var edgeGlow = EdgeGlowController(overlays: overlays)
    /// Called after power conditions or covered monitors change, so open views can update.
    var onPlaybackChange: (() -> Void)?
    private let file: URL
    private(set) var settings: AppSettings
    /// What evening lighting says now (#11); updated every minute while it is on.
    private(set) var clock = SceneClock.state(atMinute: 0, lighting: .standard)
    private var clockTimer: Timer?
    /// `VWALL_EFFECTS`, a developer switch that replaces the clock's look (docs/render-pipeline.md).
    private var fixedEffects: VideoEffects?
    /// Shows the bedtime look now, while the user tunes it.
    var previewsBedtime = false { didSet { if previewsBedtime != oldValue { applyClock() } } }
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
        if let text = ProcessInfo.processInfo.environment["VWALL_EFFECTS"] {
            fixedEffects = VideoEffects(parsing: text)
            if fixedEffects == nil { player.log("VWALL_EFFECTS not understood: \(text)") }
        }
        player.observeSystem()
        player.onPlayingChange = { [weak self] in
            self?.applyWindowWatching()
            self?.applyInteractive()
        }
        player.onDisplaysChange = { [weak self] in self?.syncCompanions() }
        applyClock()
        applySettings()
        applyDockPolicy()
        power.onChange = { [weak self] in
            self?.applyPowerPauses()
            self?.applyWindowWatching()
            self?.applyInteractive()
            self?.applyEdgeGlow()
            self?.onPlaybackChange?()
        }
        power.start()
        applyEdgeGlow()
        applyPowerPauses()
        windows.onChange = { [weak self] in self?.applyWindowState() }
        companions.readWindows = { [weak self] in
            guard let self, self.windows.isRunning else { return }
            self.windows.read()
        }
        applyWindowWatching()
        clicks.onBareDesktopClick = { [weak self] point, displayID in
            guard let self else { return }
            self.companions.puff(at: point, displayID: displayID)
            if self.companionEffectsActive {
                self.companions.handleClick(at: point, displayID: displayID)
            } else {
                self.player.triggerDesktopClick(at: point, displayID: displayID)
            }
        }
        applyInteractive()
        lockScreenRefresher.canReset = { [weak self] in
            guard let self else { return false }
            return !self.isChangingLockScreen && !self.isQuitting
        }
        lockScreenRefresher.onReset = { [weak self] reason in
            guard let self else { return false }
            let library = self.library
            let reloaded = await Task.detached(priority: .utility) {
                library.reloadIfActive()
            }.value
            if reloaded {
                self.player.log("lock screen auto-reset (\(reason))")
            }
            return reloaded
        }
        lockScreenRefresher.start()
    }

    var windowEffectsActive: Bool {
        settings.windowAwareness.isOn && !power.conditions.disablesHeavyEffects && settings.hasDesktopVideo
    }

    var interactiveEffectsActive: Bool {
        settings.interactive.isOn && !power.conditions.disablesHeavyEffects && settings.hasDesktopVideo
    }

    var companionEffectsActive: Bool {
        interactiveEffectsActive && settings.interactive.style.isCompanion
    }

    var toysActive: Bool {
        settings.toys.isOn && !power.conditions.disablesHeavyEffects && settings.hasDesktopVideo
    }

    var weatherActive: Bool {
        settings.weather.isOn && !power.conditions.disablesHeavyEffects && settings.hasDesktopVideo
    }

    /// Works without a desktop video, and on battery too, only calmer.
    private func applyEdgeGlow() { previewEdgeGlow(settings.edgeGlow) }

    /// Applies slider edits live without writing settings or refreshing.
    func previewEdgeGlow(_ value: EdgeGlow) {
        edgeGlow.sync(value, savesPower: power.conditions.disablesHeavyEffects)
    }

    /// Reads windows only while it can matter: full-screen pause or window-aware effects are on,
    /// a desktop has a video, and playback is active (stops polling while locked, sleeping or paused).
    private func applyWindowWatching() {
        // Also to tell bare desktop from windows under the pointer
        let companionsNeedWindows = toysActive || weatherActive || companionEffectsActive
            && (settings.interactive.usesWindows || settings.interactive.followsCursor)
        let needed = (settings.pausesWhenCovered || windowEffectsActive || companionsNeedWindows)
            && settings.hasDesktopVideo && player.isPlaying
        windows.interval = windowEffectsActive ? 0.15 : companionsNeedWindows ? 0.25 : 1.0
        if needed && !windows.isRunning { windows.start() }
        if !needed && windows.isRunning { windows.stop() }
        applyWindowState()
    }

    private func applyWindowState() {
        applyCoveredDisplays()
        applyWindowAwareness()
        companions.updateWindows(windows.snapshot)
    }

    private func applyCoveredDisplays() {
        let covered = (settings.pausesWhenCovered && windows.isRunning) ? windows.coveredDisplays() : []
        guard covered != player.coveredDisplays else { return }
        player.coveredDisplays = covered
        onPlaybackChange?()
    }

    private func applyWindowAwareness() {
        player.windowAwareness = settings.windowAwareness
        player.windowEffectsActive = windowEffectsActive
        if windowEffectsActive {
            player.updateWindows(snapshot: windows.snapshot, focusedWindow: windows.focusedWindow,
                                 spaceGeneration: windows.spaceGeneration)
        }
    }

    /// Applies slider edits live in the shader without writing settings or refreshing the gallery.
    func previewWindowAwareness(_ value: WindowAwareness) {
        player.windowAwareness = value
    }

    private func applyInteractive() {
        player.interactive = settings.interactive
        player.interactiveEffectsActive = interactiveEffectsActive
        let shouldListen = (interactiveEffectsActive || toysActive || weatherActive) && player.isPlaying
        if shouldListen && !clicks.isRunning { clicks.start() }
        if !shouldListen && clicks.isRunning { clicks.stop() }
        syncCompanions()
    }

    private func syncCompanions() {
        companions.sync(
            companion: companionEffectsActive,
            toys: toysActive ? settings.toys : .standard,
            weather: weatherActive ? settings.weather : .standard,
            displayIDs: player.activeDisplayIDs,
            pausedDisplays: player.pausedOrHiddenDisplays,
            settings: settings.interactive
        )
    }

    /// Applies interactive slider edits live without writing settings or refreshing.
    func previewInteractive(_ value: InteractiveWallpaper) {
        player.interactive = value
        companions.settings = value
    }

    /// Shows slider edits live, as `previewInteractive` does.
    func previewToys(_ value: DeskToys) {
        if toysActive { companions.toys = value }
    }

    func previewWeather(_ value: DeskWeather) {
        if weatherActive { companions.weather = value }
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
        let eveningChanged = changed.evening != settings.evening
        settings = changed
        if eveningChanged { applyClock() }
        if desktopsChanged { applySettings() }
        applyPowerPauses()
        applyWindowWatching()
        applyInteractive()
        applyEdgeGlow()
    }

    /// Battery and heat each pause playback until they clear; the user's own pause is separate.
    private func applyPowerPauses() {
        let pauses = settings.powerPauses(power.conditions)
        player.log("power: battery=\(power.conditions.onBattery) thermal=\(power.conditions.thermalState.rawValue)")
        for pause in PowerPause.allCases { player.set(pause.rawValue, paused: pauses.contains(pause)) }
    }

    /// Sets the look and scene variant for the time of day, and checks again each minute while
    /// evening lighting is on. Off, the timer stops and videos keep the plain, free layers.
    private func applyClock() {
        let now = Date()
        let phase = clock.phase
        clock = SceneClock.state(at: now, lighting: settings.evening)
        var bedtime = settings.evening
        bedtime.isOn = true
        let shown = previewsBedtime ? SceneClock.state(atMinute: Double(bedtime.bedtime), lighting: bedtime) : clock
        let effects = fixedEffects ?? shown.effects
        if effects != player.effects || shown.preferredVariant != player.preferredVariant {
            player.log("clock: \(shown.phase.rawValue)\(previewsBedtime ? " (preview)" : "") at \(now.formatted(date: .omitted, time: .shortened))")
        }
        player.effects = effects
        player.preferredVariant = shown.preferredVariant
        if clock.phase != phase { onPlaybackChange?() }

        if settings.evening.isOn, clockTimer == nil {
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.applyClock() }
            }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            clockTimer = timer
        } else if !settings.evening.isOn {
            clockTimer?.invalidate()
            clockTimer = nil
        }
    }

    /// Picks up video files that were missing and are back.
    func refreshPlayer() { applySettings() }

    private func applySettings() {
        // Drawing the interface to files must not put windows on the desktop.
        guard !Snapshots.isActive else { return }
        // Panorama first, so per-monitor windows are not opened just to be closed.
        player.panoramaDisplays = settings.panoramaDisplays.map(Set.init)
        player.panorama = settings.panorama.map { URL(fileURLWithPath: $0) }
        player.videos = settings.videos.mapValues { URL(fileURLWithPath: $0) }
    }
}
