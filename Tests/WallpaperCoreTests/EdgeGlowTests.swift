import Foundation
import Testing
@testable import WallpaperCore

@Suite struct EdgeGlowTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let ci = "state/repo/me/app/ci"

    private func activity(_ events: DevEvent...) -> DevActivity {
        var activity = DevActivity()
        activity.ready()
        events.forEach { activity.apply($0) }
        return activity
    }

    @Test func nothingShowsUntilAllCurrentValuesArrived() {
        var activity = DevActivity()
        activity.apply(DevEvent("state/dev/agents", at: now, isReplay: true, waiting: 1))
        #expect(activity.look(at: now) == .calm)
        activity.ready()
        #expect(activity.look(at: now) == .init(.attention, pulses: true))
    }

    @Test func theMostUrgentThingWins() {
        var activity = activity(DevEvent("state/dev/agents", at: now, running: 1))
        #expect(activity.look(at: now) == .init(.running))
        activity.apply(DevEvent("dev/test/fail", at: now))
        #expect(activity.look(at: now) == .init(.failed, pulses: true))
        activity.apply(DevEvent(ci, at: now, status: "fail"))
        #expect(activity.look(at: now) == .init(.failed))
        activity.apply(DevEvent("state/dev/agents", at: now, running: 1, waiting: 1))
        #expect(activity.look(at: now) == .init(.attention, pulses: true))
        activity.apply(DevEvent("state/user/focus", at: now, active: true))
        #expect(activity.look(at: now) == .calm)
        activity.apply(DevEvent("state/user/focus", at: now)) // cleared
        #expect(activity.look(at: now) == .init(.attention, pulses: true))
    }

    @Test(arguments: ["dev/test/fail", "dev/build/fail"])
    func aFailureShowsForAMoment(topic: String) {
        let activity = activity(DevEvent(topic, at: now))
        #expect(activity.look(at: now + 4.9) == .init(.failed, pulses: true))
        #expect(activity.nextChange(after: now) == now + 5)
        #expect(activity.look(at: now + 5) == .calm)
        #expect(activity.nextChange(after: now + 5) == nil)
        #expect(self.activity(DevEvent(topic, at: now, isReplay: true)).look(at: now) == .calm)
    }

    @Test func aFailedCIFadesUntilItsStatusChanges() {
        var activity = activity(DevEvent(ci, at: now, isReplay: true, status: "fail"))
        #expect(activity.look(at: now + 299) == .init(.failed))
        activity.apply(DevEvent(ci, at: now + 200, status: "fail")) // the same status again
        #expect(activity.nextChange(after: now) == now + 300)
        #expect(activity.look(at: now + 300) == .calm)
        activity.apply(DevEvent(ci, at: now + 400, status: "running"))
        #expect(activity.look(at: now + 400) == .init(.running))
        activity.apply(DevEvent(ci, at: now + 500, status: "fail"))
        #expect(activity.look(at: now + 500) == .init(.failed))
        activity.apply(DevEvent(ci, at: now + 501)) // cleared
        #expect(activity.look(at: now + 501) == .calm)
    }

    @Test func repositoriesAreSeparate() {
        let activity = activity(DevEvent(ci, at: now, status: "fail"),
                                DevEvent("state/repo/me/other/ci", at: now + 60, status: "pass"),
                                DevEvent("state/repo/me/third/ci", at: now + 60, status: "running"))
        #expect(activity.look(at: now + 60) == .init(.failed))
        #expect(activity.look(at: now + 300) == .init(.running))
    }

    @Test func losingPulseMeansCalm() {
        var activity = activity(DevEvent("state/dev/agents", at: now, waiting: 2))
        activity.reset()
        #expect(activity == DevActivity())
        #expect(activity.look(at: now) == .calm)
    }

    @Test func otherTopicsAreIgnored() {
        let quiet = activity()
        #expect(activity(DevEvent("dev/test/pass", at: now), DevEvent("state/repo/me/app/activity", at: now, status: "fail")) == quiet)
    }

    @Test func settingsFromEarlierVersionsAndOddValuesLoad() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(EdgeGlow.self, from: Data("{}".utf8)) == .standard)
        #expect(!EdgeGlow.standard.isOn)
        #expect(try decoder.decode(EdgeGlow.self, from: Data(#"{"isOn":true,"thickness":90}"#.utf8))
            == EdgeGlow(isOn: true, thickness: 6))
        #expect(try decoder.decode(AppSettings.self, from: Data("{}".utf8)).edgeGlow == .standard)
        var settings = AppSettings()
        settings.edgeGlow = EdgeGlow(isOn: true, thickness: 3, activeDisplayOnly: true)
        #expect(try decoder.decode(AppSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }
}
