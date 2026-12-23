import Foundation
import Testing
@testable import WallpaperCore

struct SceneClockTests {
    /// 19:00 evening, 23:00 bedtime, 07:00 wake, full warmth, 0.4 dimming.
    let lighting = EveningLighting(isOn: true, warmth: 1, dimming: 0.4)

    private func at(_ hour: Int, _ minute: Int = 0, _ lighting: EveningLighting? = nil) -> SceneClockState {
        SceneClock.state(atMinute: Double(hour * 60 + minute), lighting: lighting ?? self.lighting)
    }

    @Test func dayIsExactlyNeutral() {
        for hour in [8, 12, 18] {
            #expect(at(hour).phase == .day)
            #expect(at(hour).effects.isNeutral)
        }
        #expect(at(18, 59).effects.isNeutral)
    }

    @Test func offIsAlwaysNeutral() {
        var off = lighting
        off.isOn = false
        #expect(at(23, 30, off) == SceneClockState(phase: .day, effects: .none))
    }

    @Test func eveningWarmsWithoutDimming() {
        #expect(at(19).effects.isNeutral, "the ramp starts at zero")
        #expect(at(19).phase == .evening)
        let half = at(19, 45).effects
        #expect(half.warmth > 0.3 && half.warmth < 0.7)
        #expect(half.brightness == 1 && half.saturation == 1)
        #expect(at(20, 30).effects == VideoEffects(warmth: 1))
        #expect(at(21, 59).effects == VideoEffects(warmth: 1))
    }

    @Test func hourBeforeBedDims() {
        #expect(at(22).phase == .beforeBed)
        let halfway = at(22, 30).effects
        #expect(halfway.brightness < 1 && halfway.brightness > 0.6)
        #expect(at(22, 30).preferredVariant == nil)
    }

    @Test func windDownCrossesMidnight() {
        for (hour, minute) in [(23, 0), (0, 0), (3, 30), (6, 59)] {
            let state = at(hour, minute)
            #expect(state.phase == .windDown, "\(hour):\(minute)")
            #expect(state.effects == VideoEffects(saturation: 0.8, brightness: 0.6, warmth: 1))
            #expect(state.preferredVariant == "night")
        }
    }

    @Test func morningFadesBack() {
        #expect(at(7).phase == .morning)
        #expect(at(7).effects == VideoEffects(saturation: 0.8, brightness: 0.6, warmth: 1))
        let half = at(7, 15).effects
        #expect(half.warmth > 0.3 && half.warmth < 0.7)
        #expect(at(7, 30).phase == .day)
        #expect(at(7, 30).effects.isNeutral)
        // The last minutes of the fade are too faint to pay for the Metal path.
        #expect(at(7, 29).phase == .morning && at(7, 29).effects.isNeutral)
        #expect(at(19, 1).effects.isNeutral && !at(19, 10).effects.isNeutral)
    }

    @Test func eveningAfterMidnightAndLateWake() {
        // A night owl: warm from 22:00, bed at 02:00, up at 10:00.
        let owl = EveningLighting(isOn: true, evening: 22 * 60, bedtime: 2 * 60, wake: 10 * 60, warmth: 1, dimming: 0.4)
        #expect(at(21, 0, owl).phase == .day)
        #expect(at(1, 0, owl).phase == .beforeBed)
        #expect(at(2, 0, owl).phase == .windDown)
        #expect(at(9, 59, owl).phase == .windDown)
        #expect(at(10, 40, owl).phase == .day)
    }

    @Test func strengthsAreClamped() {
        let strong = EveningLighting(isOn: true, warmth: 3, dimming: 2)
        #expect(at(0, 0, strong).effects == VideoEffects(saturation: 0.8, brightness: 0.4, warmth: 1))
    }

    @Test func nextChangeNamesTheComingEdge() {
        #expect(SceneClock.nextChange(after: 12 * 60, lighting: lighting)?.minute == 19 * 60)
        #expect(SceneClock.nextChange(after: 20 * 60, lighting: lighting)?.minute == 22 * 60)
        #expect(SceneClock.nextChange(after: 23 * 60, lighting: lighting)?.minute == 7 * 60)
        #expect(EveningLighting.clockText(7 * 60 + 5) == "07:05")
    }

    @Test func oldSettingsDecodeWithEveningOff() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"videos":{}}"#.utf8))
        #expect(settings.evening == .standard)
        #expect(!settings.evening.isOn)
        let partial = try JSONDecoder().decode(EveningLighting.self, from: Data(#"{"isOn":true,"bedtime":1380}"#.utf8))
        #expect(partial.isOn && partial.evening == 19 * 60 && partial.warmth == EveningLighting.standard.warmth)
    }

    @Test func scenePrefersTheNightVariant() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "vwall-tests-\(UUID().uuidString)/Sea.wallpaperscene")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let scene = WallpaperScene(name: "Sea", variants: [.init(kind: "any", video: "day.mov"),
                                                           .init(kind: "night", video: "night.mov")])
        try scene.save(to: folder)
        #expect(try WallpaperScene.Playback.of(folder).video.lastPathComponent == "day.mov")
        #expect(try WallpaperScene.Playback.of(folder, preferring: ["night"]).video.lastPathComponent == "night.mov")
        #expect(try WallpaperScene.Playback.of(folder, preferring: ["rain"]).video.lastPathComponent == "day.mov")
    }

    @Test func presetsMatchTheirValues() {
        var lighting = EveningLighting.standard
        #expect(lighting.strength == .medium)
        lighting.strength = .strong
        #expect(lighting.warmth == 0.85 && lighting.dimming == 0.5)
        lighting.warmth = 0.7
        #expect(lighting.strength == nil)
    }

    @Test func stepsSayWhatHappensAndWhen() {
        let steps = EveningLighting.standard.steps
        #expect(steps.map(\.minute) == [19 * 60, 22 * 60, 23 * 60, 7 * 60])
        #expect(steps[0].detail == "Videos start turning warmer, fully warm by 20:30.")
        #expect(steps[1].setting == nil)
        #expect(steps[3].detail.contains("07:30"))
    }

    @Test func timeChoicesAreHalfHoursAroundTheSetting() {
        var lighting = EveningLighting.standard
        #expect(lighting.choices(for: .bedtime).first == 20 * 60)
        #expect(lighting.choices(for: .bedtime).contains(30))
        lighting.bedtime = 23 * 60 + 10
        let choices = lighting.choices(for: .bedtime)
        #expect(choices.firstIndex(of: 23 * 60 + 10) == choices.firstIndex(of: 23 * 60)! + 1)
    }
}

struct EveningOrderTests {
    /// Both menus allow an evening after bedtime: 22:00 evening, 21:00 bedtime, 07:00 wake.
    let late = EveningLighting(isOn: true, evening: 22 * 60, bedtime: 21 * 60, wake: 7 * 60, warmth: 1, dimming: 0.4)

    @Test func eveningAfterBedtimeDoesNotLastAllDay() {
        // Midday must be the plain look, not a warm evening that runs until the next bedtime.
        #expect(SceneClock.state(atMinute: 12 * 60, lighting: late) == SceneClockState(phase: .day, effects: .none))
        #expect(SceneClock.state(atMinute: 18 * 60, lighting: late).phase == .day)
        // The evening then starts an hour before bed, so bedtime still eases in.
        #expect(late.start == 20 * 60)
        #expect(SceneClock.state(atMinute: 20 * 60 + 30, lighting: late).phase == .beforeBed)
        #expect(SceneClock.state(atMinute: 23 * 60, lighting: late).phase == .windDown)
        #expect(SceneClock.state(atMinute: 23 * 60, lighting: late).preferredVariant == "night")
        #expect(SceneClock.nextChange(after: 12 * 60, lighting: late)?.minute == 20 * 60)
    }

    @Test func bedtimeAfterMidnightIsStillAfterTheEvening() {
        let owl = EveningLighting(isOn: true, evening: 15 * 60, bedtime: 3 * 60, wake: 10 * 60)
        #expect(owl.start == 15 * 60)
    }
}
