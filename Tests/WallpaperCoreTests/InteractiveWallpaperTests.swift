import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

struct InteractiveWallpaperTests {
    @Test func defaultsAndBackwardCompatibleDecoding() throws {
        let standard = InteractiveWallpaper.standard
        #expect(!standard.isOn)
        #expect(standard.style == .ripple)
        #expect(standard.strength == 0.8)
        #expect(standard.size == 320)

        for style in InteractiveWallpaper.Style.allCases {
            let entry = InteractiveWallpaper(isOn: true, style: style, strength: 1.1, size: 420)
            let encoded = try JSONEncoder().encode(entry)
            let decoded = try JSONDecoder().decode(InteractiveWallpaper.self, from: encoded)
            #expect(decoded == entry)
        }

        let empty = try JSONDecoder().decode(InteractiveWallpaper.self, from: Data("{}".utf8))
        #expect(empty == standard)

        let legacySettings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(legacySettings.interactive == standard)
    }

    @Test func usingAStyleTurnsItOnAndOnlyItOff() {
        var settings = InteractiveWallpaper(style: .fox, variant: 0)
        settings.use(.koi)
        #expect(settings.isOn && settings.style == .koi && settings.variant == 0)
        // Turning off one that is not running leaves the running one alone
        settings.use(.fox, on: false)
        #expect(settings.isOn && settings.style == .koi)
        settings.use(.koi, on: false)
        #expect(!settings.isOn && settings.style == .koi)
        // A click effect has no coats, so an old choice must not linger
        settings.use(.ripple)
        #expect(settings.isOn && settings.variant == nil)
    }

    @Test func quartzPointConvertsPrimaryAndSecondaryDisplays() {
        // Primary display 1920x1080: AppKit bottom-left (0, 0) -> Quartz bottom-left (0, 1080).
        #expect(InteractiveWallpaper.quartzPoint(fromAppKit: CGPoint(x: 500, y: 200), primaryHeight: 1080)
            == CGPoint(x: 500, y: 880))

        // Secondary display stacked above primary (AppKit y > primaryHeight -> negative Quartz y).
        #expect(InteractiveWallpaper.quartzPoint(fromAppKit: CGPoint(x: 300, y: 1280), primaryHeight: 1080)
            == CGPoint(x: 300, y: -200))

        // Secondary display to the right (x >= primaryWidth).
        #expect(InteractiveWallpaper.quartzPoint(fromAppKit: CGPoint(x: 2400, y: 540), primaryHeight: 1080)
            == CGPoint(x: 2400, y: 540))
    }

    @Test func simulationAdvancesScalesCapsAndExpires() {
        var sim = InteractiveSimulation()
        var settings = InteractiveWallpaper(isOn: true, style: .ripple, strength: 1.0, size: 300)

        sim.trigger(at: CGPoint(x: 400, y: 300))
        #expect(sim.hasActiveImpulses)

        // Frame step at 2x backing scale.
        let effect = sim.step(dt: 0.1, settings: settings, scale: 2)
        #expect(effect.impulses.count == 1)
        #expect(abs(effect.impulses[0].age - 0.1) < 0.0001)
        #expect(effect.maxRadius == 600)
        #expect(effect.scale == 2)
        #expect(effect.duration == InteractiveSimulation.duration(for: .ripple))

        // Huge dt spike is clamped to 0.1s.
        let spike = sim.step(dt: 5.0, settings: settings, scale: 2)
        #expect(abs(spike.impulses[0].age - 0.2) < 0.0001)

        // Advance past lifetime until expired.
        for _ in 0..<15 {
            _ = sim.step(dt: 0.1, settings: settings, scale: 2)
        }
        #expect(!sim.hasActiveImpulses)
        #expect(sim.step(dt: 0.016, settings: settings, scale: 2) == .none)

        // Cap at 6 simultaneous impulses by evicting oldest.
        settings.style = .bloom
        for i in 1...8 {
            sim.trigger(at: CGPoint(x: i * 100, y: 100))
        }
        #expect(sim.impulses.count == InteractiveEffect.maxImpulses)
        #expect(sim.impulses.first?.center.x == 300)
        #expect(sim.impulses.last?.center.x == 800)

        sim.clear()
        #expect(!sim.hasActiveImpulses)
    }

    @Test func stylePropertiesDistinguishShaderAndCompanions() {
        #expect(InteractiveWallpaper.Style.ripple.usesMetalShader)
        #expect(InteractiveWallpaper.Style.bloom.usesMetalShader)
        #expect(InteractiveWallpaper.Style.sparks.usesMetalShader)
        #expect(!InteractiveWallpaper.Style.fox.usesMetalShader)
        #expect(!InteractiveWallpaper.Style.koi.usesMetalShader)
        #expect(!InteractiveWallpaper.Style.jellyfish.usesMetalShader)
        #expect(!InteractiveWallpaper.Style.butterflies.usesMetalShader)
        #expect(!InteractiveWallpaper.Style.dragon.usesMetalShader)
        #expect(InteractiveWallpaper.Style.fox.isCompanion)
        #expect(InteractiveWallpaper.Style.koi.isCompanion)
        #expect(InteractiveWallpaper.Style.jellyfish.isCompanion)
        #expect(InteractiveWallpaper.Style.butterflies.isCompanion)
        #expect(InteractiveWallpaper.Style.dragon.isCompanion)
        #expect(!InteractiveWallpaper.Style.ripple.isCompanion)
    }
}
