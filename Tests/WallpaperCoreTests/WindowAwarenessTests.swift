import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

struct WindowAwarenessTests {
    let main = CGRect(x: 0, y: 0, width: 1000, height: 500)
    let side = CGRect(x: 1000, y: -200, width: 800, height: 600)

    func window(_ id: Int, pid: pid_t = 10, _ rect: CGRect) -> WindowInfo {
        WindowInfo(id: CGWindowID(id), ownerPID: pid, ownerName: "App", layer: 0, bounds: rect, alpha: 1)
    }

    @Test func settingsDefaultOffAndDecodeOldFiles() throws {
        let oldJSON = #"{"videos":{},"library":[],"lockScreen":{},"showsInDock":false}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(oldJSON.utf8))
        #expect(decoded.windowAwareness == .standard)
        #expect(!decoded.windowAwareness.isOn)
    }

    @Test func powerConditionsDisableHeavyEffectsOnBatteryOrSeriousHeat() {
        #expect(!PowerConditions(onBattery: false, thermalState: .nominal).disablesHeavyEffects)
        #expect(!PowerConditions(onBattery: false, thermalState: .fair).disablesHeavyEffects)
        #expect(PowerConditions(onBattery: true, thermalState: .nominal).disablesHeavyEffects)
        #expect(PowerConditions(onBattery: false, thermalState: .serious).disablesHeavyEffects)
        #expect(PowerConditions(onBattery: false, thermalState: .critical).disablesHeavyEffects)
    }

    @Test func coordinateConversionHandlesScaleAndNegativeOrigins() {
        let rect = WindowAwareness.localPixelRect(CGRect(x: 1100, y: -150, width: 200, height: 100), on: side, scale: 2)
        #expect(rect == CGRect(x: 200, y: 100, width: 400, height: 200))
    }

    @Test func focusFadesInSnapsWhenFreshAndFadesOutWhenLost() {
        var reaction = WindowReaction()
        let settings = WindowAwareness(isOn: true, blur: 6, dimming: 0.25, reveal: 0)
        let focused = window(1, CGRect(x: 100, y: 50, width: 400, height: 200))

        reaction.update(snapshot: WindowSnapshot(windows: [focused]), focusedWindow: focused,
                        displayBounds: main, scale: 2, settings: settings)
        let first = reaction.step(dt: 0.016, settings: settings)
        // Snaps immediately to the focused window's pixel rect instead of sliding from (0,0).
        #expect(first.focusRect == CGRect(x: 200, y: 100, width: 800, height: 400))
        #expect(first.focusStrength > 0 && first.focusStrength < 1)
        #expect(first.focusBlur == 12)
        #expect(first.focusDim == 0.25)

        var settled = first
        for _ in 0..<120 { settled = reaction.step(dt: 0.016, settings: settings) }
        #expect(settled.focusStrength == 1)
        #expect(reaction.isSettled)

        // Focus moves to bare desktop (nil focused window): fades cleanly back to 0.
        reaction.update(snapshot: WindowSnapshot(windows: [focused]), focusedWindow: nil,
                        displayBounds: main, scale: 2, settings: settings)
        var afterClear = settled
        for _ in 0..<120 { afterClear = reaction.step(dt: 0.016, settings: settings) }
        #expect(afterClear.focusStrength == 0)
        #expect(reaction.isSettled)
    }

    @Test func uncoveringTriggersRevealAndDecaysToSettled() {
        var reaction = WindowReaction()
        let settings = WindowAwareness(isOn: true, blur: 6, dimming: 0.25, reveal: 0.8)
        let big = window(1, CGRect(x: 0, y: 0, width: 500, height: 500))

        reaction.update(snapshot: WindowSnapshot(windows: [big]), focusedWindow: big,
                        displayBounds: main, scale: 1, settings: settings)
        _ = reaction.step(dt: 0.016, settings: settings)

        // Window closes: half of the display is uncovered.
        reaction.update(snapshot: WindowSnapshot(windows: []), focusedWindow: nil,
                        displayBounds: main, scale: 1, settings: settings)
        let pulse = reaction.step(dt: 0.05, settings: settings)
        #expect(pulse.revealRect == CGRect(x: 0, y: 0, width: 500, height: 500))
        #expect(pulse.revealStrength > 0)
        #expect(pulse.zoom >= 1 && pulse.zoom <= 1.04)

        var end = pulse
        for _ in 0..<700 { end = reaction.step(dt: 0.016, settings: settings) }
        #expect(end.revealStrength == 0)
        #expect(end.zoom >= 1 && end.zoom <= 1.06)
        // Anchor settles back to display center after the reveal pulse fades out.
        #expect(abs(end.zoomAnchor.x - 500) < 2 && abs(end.zoomAnchor.y - 250) < 2)
        #expect(reaction.isSettled)
    }

    @Test func presetsSnapAndDisableZoomForPanoramas() {
        var settings = WindowAwareness.standard
        #expect(settings.preset == .balanced)
        settings.apply(.dramatic)
        #expect(settings.preset == .dramatic)
        settings.blur = 11
        #expect(settings.preset == .custom)

        var reaction = WindowReaction()
        let focused = window(1, CGRect(x: 100, y: 50, width: 400, height: 200))
        reaction.update(snapshot: WindowSnapshot(windows: [focused]), focusedWindow: focused,
                        displayBounds: main, scale: 1, settings: settings)
        let snapped = reaction.snap(settings: settings, allowZoom: false)
        #expect(snapped.focusStrength == 1)
        #expect(snapped.zoom == 1)
        #expect(snapped.focusRect == focused.bounds)
    }

    @Test func spaceSwitchDoesNotTriggerSpuriousUncoverReveal() {
        var reaction = WindowReaction()
        let settings = WindowAwareness(isOn: true, blur: 14, dimming: 0.5, glow: 0.3, reveal: 1)
        let big = window(1, CGRect(x: 0, y: 0, width: 1000, height: 500))

        reaction.update(snapshot: WindowSnapshot(windows: [big]), focusedWindow: big,
                        displayBounds: main, scale: 1, settings: settings, spaceGeneration: 1)
        _ = reaction.step(dt: 0.016, settings: settings)

        // Switching to an empty Space bumps spaceGeneration: no reveal pulse should fire.
        reaction.update(snapshot: WindowSnapshot(windows: []), focusedWindow: nil,
                        displayBounds: main, scale: 1, settings: settings, spaceGeneration: 2)
        let afterSwitch = reaction.step(dt: 0.05, settings: settings)
        #expect(afterSwitch.revealStrength == 0)
    }
}
