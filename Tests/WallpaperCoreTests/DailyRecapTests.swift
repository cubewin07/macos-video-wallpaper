import Foundation
import Testing
@testable import WallpaperCore

@Suite struct DailyRecapTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Pacific/Auckland")!
        return calendar
    }()

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 24) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    // MARK: When it plays

    @Test func playsOnceFromItsTimeUntilMidnight() {
        var recap = DailyRecap(isOn: true, minute: 18 * 60)
        #expect(!recap.isDue(at: at(17, 59), calendar: calendar))
        #expect(recap.isDue(at: at(18), calendar: calendar))
        #expect(recap.isDue(at: at(23, 59), calendar: calendar), "It waits for a user who was away")
        recap.playedOn = "2026-12-24"
        #expect(!recap.isDue(at: at(19), calendar: calendar))
        #expect(!recap.isDue(at: at(9, day: 25), calendar: calendar))
        #expect(recap.isDue(at: at(18, day: 25), calendar: calendar))
        recap.isOn = false
        #expect(!recap.isDue(at: at(18, day: 25), calendar: calendar))
    }

    @Test func switchingItOnLateWaitsForTomorrow() {
        var recap = DailyRecap(isOn: true, minute: 18 * 60)
        recap.reschedule(at: at(20), calendar: calendar)
        #expect(!recap.isDue(at: at(20, 1), calendar: calendar))
        #expect(recap.isDue(at: at(18, day: 25), calendar: calendar))
        // A later time today still counts, although today was given up before
        recap.minute = 22 * 60
        recap.reschedule(at: at(20, 5), calendar: calendar)
        #expect(recap.isDue(at: at(22), calendar: calendar))
    }

    @Test func atNightItIsAboutTheDayBefore() {
        #expect(DailyRecap.day(DailyRecap.subject(at: at(1), calendar: calendar), calendar: calendar) == "2026-12-23")
        #expect(DailyRecap.day(DailyRecap.subject(at: at(4), calendar: calendar), calendar: calendar) == "2026-12-24")
    }

    @Test func settingsSurviveSavingAndOlderFiles() throws {
        var settings = AppSettings()
        settings.recap = DailyRecap(isOn: true, minute: 1050, showsProjects: false, countsPullRequests: true, playedOn: "2026-12-24")
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(AppSettings.self, from: saved) == settings)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).recap == .standard)
        #expect(try JSONDecoder().decode(DailyRecap.self, from: Data(#"{"minute":9999}"#.utf8)).minute == 1439)
        #expect(settings.recap.choices.contains(1050))
        #expect(DailyRecap(minute: 1000).choices.contains(1000), "A time set by hand stays in the menu")
    }

    // MARK: What it says

    private func summary(_ changes: [String: Any] = [:]) throws -> DaySummary {
        let runs = ["pass": 0, "fail": 0]
        var json: [String: Any] = [
            "summary_v": 1, "date": "2026-12-22", "from": "", "to": "", "commits": 0, "pushes": 0, "tests": runs, "builds": runs,
            "repos": [:] as [String: Any], "agents": ["sessions": 0, "running_min": 0, "waiting_min": 0],
            "focus": ["sessions": 0, "min": 0],
            "presence": ["active_min": 0, "idle_min": 0, "away_min": 0, "untracked_min": 1440], "added_later": true,
        ]
        json.merge(changes) { $1 }
        return try DaySummary(json: JSONSerialization.data(withJSONObject: json))
    }

    private func work(_ commits: Int, pushes: Int = 0, tests: Int = 0) -> [String: Any] {
        ["commits": commits, "pushes": pushes, "tests": ["pass": tests, "fail": 0], "builds": ["pass": 0, "fail": 0]]
    }

    @Test func anEmptyDayHasNothingToSay() throws {
        #expect(RecapContent(try summary()).isEmpty)
        #expect(RecapContent(try summary(), pullRequests: PullRequests(opened: 0, merged: 0)).isEmpty)
    }

    @Test func mentionsTheMostTellingFour() throws {
        let day = try summary([
            "commits": 1, "tests": ["pass": 3, "fail": 1], "builds": ["pass": 1, "fail": 0],
            "focus": ["sessions": 2, "min": 110], "presence": ["active_min": 630],
            "agents": ["sessions": 3, "running_min": 50, "waiting_min": 30],
        ])
        let content = RecapContent(day)
        #expect(content.stats.map { "\($0.value) \($0.label)" }
            == ["1 commit", "1 h 50 min in focus", "3 of 4 test runs passed", "10 h 30 min at your Mac"])
        #expect(content.agents == "Coding agents worked 50 min in 3 sessions and waited 30 min for you.")
        let pulls = RecapContent(day, pullRequests: PullRequests(opened: 5, merged: 2)).stats[1]
        #expect("\(pulls.value) \(pulls.label)" == "2 pull requests merged")
        let opened = RecapContent(day, pullRequests: PullRequests(opened: 1, merged: 0)).stats[1]
        #expect("\(opened.value) \(opened.label)" == "1 pull request opened")
    }

    @Test func ranksProjectsAndCanLeaveThemOut() throws {
        let day = try summary(["commits": 6, "repos": [
            "me/b": work(2), "me/a": work(2), "local/notes": work(0, pushes: 2), "me/app": work(0, tests: 4), "me/top": work(2, tests: 1),
        ]])
        #expect(RecapContent(day).projects.map { "\($0.name): \($0.detail)" } == ["top: 2 commits", "a: 2 commits", "b: 2 commits"])
        #expect(RecapContent(day, showsProjects: false).projects.isEmpty)
        let quiet = try summary(["repos": ["local/notes": work(0, pushes: 2), "me/app": work(0, tests: 1)]])
        #expect(RecapContent(quiet).projects.map(\.detail) == ["2 pushes", "1 test run"])
    }

    @Test func aProjectKeepsTheUnderscoresInItsName() throws {
        #expect(RecapContent(try summary(["repos": ["me/my_side_app": work(2)]])).projects.map(\.name) == ["my_side_app"])
    }

    @Test func refusesASummaryItDoesNotKnow() {
        #expect(throws: ToolError.self) { try DaySummary(json: Data(#"{"summary_v":2}"#.utf8)) }
    }

    // MARK: Reading the tools

    @Test func saysWhyThereIsNoHistory() {
        #expect(DayHistory.problem(status: 0, error: "") == nil)
        #expect(DayHistory.problem(status: 127, error: "env: pulse: No such file or directory")?.contains("not installed") == true)
        #expect(DayHistory.problem(status: 2, error: "pulse: unknown command \"query\"")?.contains("update") == true)
        #expect(DayHistory.problem(status: 1, error: "pulse query: nothing has been recorded yet: stat …")?.contains("recorded anything") == true)
        #expect(DayHistory.problem(status: 1, error: "boom") != nil)
    }

    @Test func knowsARunningFocusSession() {
        let start = #"{"topic":"user/focus/start","data":{"until":"2026-12-24T18:30:00+13:00"}}"#
        let end = #"{"topic":"user/focus/end","data":{"reason":"expired"}}"#
        #expect(DayHistory.focusEnd(events: end + "\n" + start + "\n", now: at(18)) == at(18, 30))
        #expect(DayHistory.focusEnd(events: start, now: at(19)) == nil)
        #expect(DayHistory.focusEnd(events: start + "\n" + end, now: at(18)) == nil)
        #expect(DayHistory.focusEnd(events: "", now: at(18)) == nil)
    }

    @Test func asksGitHubForTheLocalDay() {
        #expect(DayHistory.searchRange(at(15), calendar: calendar) == "2026-12-24T00:00:00+13:00..2026-12-24T23:59:59+13:00")
    }
}
