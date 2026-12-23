import Foundation
import Testing
@testable import WallpaperCore

@Suite struct DevWeatherTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let ci = "state/repo/me/app/ci"

    private func climate(_ events: DevEvent...) -> DevClimate {
        var climate = DevClimate()
        climate.ready()
        events.forEach { climate.apply($0) }
        return climate
    }

    @Test(arguments: ["dev/test/fail", "dev/build/fail"])
    func aFailureBringsAStormThatPasses(topic: String) {
        let climate = climate(DevEvent(topic, at: now))
        #expect(climate.look(at: now).storm == 0)
        #expect(climate.look(at: now + 3).storm == 1)
        #expect(climate.look(at: now + 60).storm == 1)
        let fading = climate.look(at: now + 123).storm
        #expect(fading > 0.3 && fading < 0.7)
        #expect(climate.look(at: now + 183) == .calm)
        #expect(climate.nextLook(after: now + 183) == nil)
    }

    @Test func passingClearsTheStormWithoutAJump() {
        var climate = climate(DevEvent("dev/test/fail", at: now))
        let before = climate.look(at: now + 100).storm
        climate.apply(DevEvent("dev/test/pass", at: now + 100))
        #expect(climate.look(at: now + 100).storm == before)
        #expect(climate.look(at: now + 108).storm == 0)
        #expect(climate.look(at: now + 108).clear == 1)
        #expect(climate.look(at: now + 124) == .calm)
    }

    @Test func passingTestsAreNotNewsOnACalmDay() {
        #expect(climate(DevEvent("dev/test/pass", at: now)).look(at: now + 5) == .calm)
        #expect(climate(DevEvent(ci, at: now, status: "pass")).look(at: now + 5).clear == 1)
    }

    @Test func whatHappenedBeforeIsNotPlayedAgain() {
        let climate = climate(DevEvent("dev/test/fail", at: now, isReplay: true),
                              DevEvent(ci, at: now, isReplay: true, status: "fail"))
        #expect(climate.look(at: now + 5) == .calm)
    }

    @Test func aRepeatedStatusDoesNotRestartTheStorm() {
        var climate = climate(DevEvent(ci, at: now, status: "fail"))
        climate.apply(DevEvent(ci, at: now + 150, status: "fail"))
        #expect(climate.look(at: now + 183).storm == 0)
    }

    @Test func workDriftsInAndOut() {
        var climate = climate(DevEvent("state/dev/agents", at: now, isReplay: true, running: 1))
        #expect(climate.look(at: now + 5).working == 1)
        #expect(climate.nextLook(after: now + 5) == nil)
        climate.apply(DevEvent(ci, at: now + 10, status: "running"))
        climate.apply(DevEvent("state/dev/agents", at: now + 20)) // CI still runs
        #expect(climate.look(at: now + 40).working == 1)
        climate.apply(DevEvent(ci, at: now + 50))
        #expect(climate.look(at: now + 59) == .calm)
    }

    @Test func focusStopsEverythingAndWorkComesBack() {
        var climate = climate(DevEvent("state/dev/agents", at: now, running: 1), DevEvent("dev/test/fail", at: now))
        climate.apply(DevEvent("state/user/focus", at: now + 10, active: true))
        climate.apply(DevEvent("dev/test/fail", at: now + 12))
        #expect(climate.look(at: now + 30) == .calm)
        climate.apply(DevEvent("state/user/focus", at: now + 40))
        #expect(climate.look(at: now + 50) == .init(working: 1))
    }

    @Test func nothingShowsWithoutPulse() {
        var early = DevClimate()
        early.apply(DevEvent("state/dev/agents", at: now, running: 1))
        #expect(early.look(at: now + 9) == .calm)
        var lost = climate(DevEvent("dev/test/fail", at: now))
        lost.reset()
        #expect(lost.look(at: now + 5) == .calm)
    }

    @Test func calmLeavesTheUsersOwnLookAlone() {
        let evening = VideoEffects(saturation: 0.9, brightness: 0.8, warmth: 0.5)
        let snow = DeskWeather(isOn: true, kind: .snow)
        #expect(DevWeather.Mapping().effects(.calm, over: evening) == evening)
        #expect(DevWeather.Mapping().effects(.calm, over: .none).isNeutral)
        #expect(DevWeather.Mapping().effects(.init(working: 1), over: .none).isNeutral) // no Metal while an agent works
        #expect(DevWeather.Mapping().weather(.calm, over: snow) == snow)
    }

    @Test func aStormRainsAndDarkens() {
        let effects = DevWeather.Mapping().effects(.init(storm: 1), over: .none)
        #expect(effects.brightness < 0.8 && effects.saturation < 0.7 && effects.warmth < 0)
        let weather = DevWeather.Mapping().weather(.init(storm: 1, working: 1), over: .standard)
        #expect(weather.isOn && weather.kind == .rain && weather.amount > 0.9)
        #expect(DevWeather.Mapping().weather(.init(storm: 0.01), over: .standard).amount < 0.02)
    }

    @Test func aSceneBringsItsOwnMapping() throws {
        let json = #"{"storm":{"weather":"snow","amount":9,"wind":"odd"},"working":{"weather":"none"},"clear":{"warmth":0.4},"later":1}"#
        let mapping = DevWeather.Mapping(try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)))
        #expect(mapping.storm.weather == .snow && mapping.storm.amount == 1)
        #expect(mapping.storm.wind == DevWeather.Mapping().storm.wind)
        #expect(mapping.weather(.init(working: 1), over: .standard) == .standard)
        #expect(mapping.clear.warmth == 0.4)
        #expect(DevWeather.Mapping(nil) == DevWeather.Mapping())
        #expect(DevWeather.Mapping(.object([:])) == DevWeather.Mapping())
    }
}
