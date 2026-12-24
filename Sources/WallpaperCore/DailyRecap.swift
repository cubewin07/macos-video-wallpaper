import Foundation

/// Settings for the daily recap (issue #20): a card that shows once a day, above all windows, what
/// the day held.
public struct DailyRecap: Codable, Equatable, Sendable {
    public var isOn: Bool
    /// When it plays, in minutes after midnight.
    public var minute: Int
    /// Names the repositories worked on. Off for people who share their screen a lot.
    public var showsProjects: Bool
    /// Counts pull requests with GitHub's `gh`, because Pulse has no events for them.
    public var countsPullRequests: Bool
    /// The last day whose moment has passed, such as "2026-12-24".
    public var playedOn: String?

    public static let standard = DailyRecap()

    public init(isOn: Bool = false, minute: Int = 18 * 60, showsProjects: Bool = true,
                countsPullRequests: Bool = false, playedOn: String? = nil) {
        self.isOn = isOn
        self.minute = minute
        self.showsProjects = showsProjects
        self.countsPullRequests = countsPullRequests
        self.playedOn = playedOn
    }

    /// Keys added in later versions may be missing.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        let saved = try values.decodeIfPresent(Int.self, forKey: .minute) ?? Self.standard.minute
        minute = min(max(saved, 0), 1439)
        showsProjects = try values.decodeIfPresent(Bool.self, forKey: .showsProjects) ?? true
        countsPullRequests = try values.decodeIfPresent(Bool.self, forKey: .countsPullRequests) ?? false
        playedOn = try values.decodeIfPresent(String.self, forKey: .playedOn)
    }

    /// Times offered in the interface, with the chosen one among them.
    public var choices: [Int] {
        let usual = Array(stride(from: 15 * 60, through: 23 * 60 + 30, by: 30))
        return usual.contains(minute) ? usual : (usual + [minute]).sorted()
    }

    /// Whether today's moment has come and was not used. It stays due until midnight, so a recap
    /// that had to wait for the user still plays.
    public func isDue(at date: Date, calendar: Calendar = .current) -> Bool {
        isOn && hasPassed(at: date, calendar: calendar) && playedOn != Self.day(date, calendar: calendar)
    }

    /// Call when it is switched on or its time changes: a time already past today waits for tomorrow,
    /// a time still to come plays today.
    public mutating func reschedule(at date: Date, calendar: Calendar = .current) {
        playedOn = hasPassed(at: date, calendar: calendar) ? Self.day(date, calendar: calendar) : nil
    }

    private func hasPassed(at date: Date, calendar: Calendar) -> Bool {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return (time.hour ?? 0) * 60 + (time.minute ?? 0) >= minute
    }

    /// The day a recap is about when asked for at `date`: until 4 in the morning, the one before.
    public static func subject(at date: Date, calendar: Calendar = .current) -> Date {
        calendar.component(.hour, from: date) < 4 ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date
    }

    /// `YYYY-MM-DD` in the local time zone, as Pulse writes days.
    public static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// What `pulse query --summary` prints for one day (section 11 of Pulse's spec). Later versions of
/// Pulse may add fields, which are ignored.
public struct DaySummary: Decodable, Equatable, Sendable {
    public struct Runs: Decodable, Equatable, Sendable {
        public var pass = 0
        public var fail = 0
        var total: Int { pass + fail }
    }

    public struct Work: Decodable, Equatable, Sendable {
        public var commits: Int
        public var pushes: Int
        public var tests: Runs
        public var builds: Runs
    }

    public struct Agents: Decodable, Equatable, Sendable {
        public var sessions: Int
        public var runningMin: Int
        public var waitingMin: Int
    }

    public struct Focus: Decodable, Equatable, Sendable {
        public var sessions: Int
        public var min: Int
    }

    public struct Presence: Decodable, Equatable, Sendable {
        public var activeMin: Int
    }

    public var date: String
    public var commits: Int
    public var tests: Runs
    public var builds: Runs
    public var repos: [String: Work]
    public var agents: Agents
    public var focus: Focus
    public var presence: Presence

    /// Throws for a `summary_v` this app does not know.
    public init(json: Data) throws {
        struct Version: Decodable { var summaryV: Int }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard try decoder.decode(Version.self, from: json).summaryV == 1 else {
            throw ToolError("This version of Pulse writes a summary the app cannot read yet")
        }
        self = try decoder.decode(DaySummary.self, from: json)
    }
}

/// Pull requests the user opened and merged on a day.
public struct PullRequests: Equatable, Sendable {
    public var opened: Int
    public var merged: Int

    public init(opened: Int, merged: Int) {
        self.opened = opened
        self.merged = merged
    }
}

/// The words on the recap card. Only what happened is mentioned: no zeros and no goals missed.
public struct RecapContent: Equatable, Sendable {
    public struct Stat: Equatable, Sendable, Identifiable {
        public enum Kind: String, Sendable { case commits, pullRequests, focus, tests, active, builds }
        public var kind: Kind
        public var value: String
        public var label: String
        public var id: Kind { kind }
    }

    public struct Project: Equatable, Sendable, Identifiable {
        /// `owner/name`, which tells two projects of the same name apart.
        public var id: String
        public var name: String
        public var detail: String
    }

    /// The most telling first, four at most.
    public var stats: [Stat]
    public var projects: [Project]
    public var agents: String?

    public var isEmpty: Bool { stats.isEmpty && agents == nil }

    public init(_ day: DaySummary, pullRequests: PullRequests? = nil, showsProjects: Bool = true) {
        func plural(_ count: Int, _ word: String) -> String { count == 1 ? word : word + "s" }
        var stats: [Stat] = []
        func add(_ kind: Stat.Kind, _ value: String, _ label: String) {
            stats.append(Stat(kind: kind, value: value, label: label))
        }
        func add(_ kind: Stat.Kind, _ runs: DaySummary.Runs, _ word: String) {
            guard runs.total > 0 else { return }
            add(kind, runs.fail == 0 ? "\(runs.pass)" : "\(runs.pass) of \(runs.total)", "\(plural(runs.total, word)) passed")
        }
        if day.commits > 0 { add(.commits, "\(day.commits)", plural(day.commits, "commit")) }
        if let pulls = pullRequests, pulls.merged + pulls.opened > 0 {
            let (count, verb) = pulls.merged > 0 ? (pulls.merged, "merged") : (pulls.opened, "opened")
            add(.pullRequests, "\(count)", "\(plural(count, "pull request")) \(verb)")
        }
        if day.focus.min > 0 { add(.focus, Self.duration(day.focus.min), "in focus") }
        add(.tests, day.tests, "test run")
        if day.presence.activeMin > 0 { add(.active, Self.duration(day.presence.activeMin), "at your Mac") }
        add(.builds, day.builds, "build")
        self.stats = Array(stats.prefix(4))

        let ranked = day.repos.sorted {
            let (a, b) = ($0.value, $1.value)
            return (b.commits, b.tests.total + b.builds.total + b.pushes, $0.key)
                < (a.commits, a.tests.total + a.builds.total + a.pushes, $1.key)
        }
        projects = !showsProjects ? [] : ranked.prefix(3).map { repo, work in
            let (count, word) = work.commits > 0 ? (work.commits, "commit") : work.tests.total > 0 ? (work.tests.total, "test run")
                : work.builds.total > 0 ? (work.builds.total, "build") : (work.pushes, "push")
            let words = word == "push" && count != 1 ? "pushes" : plural(count, word)
            return Project(id: repo, name: repo.split(separator: "/").last.map(String.init) ?? repo, detail: "\(count) \(words)")
        }

        if day.agents.runningMin > 0 {
            var text = "Coding agents worked \(Self.duration(day.agents.runningMin)) in \(day.agents.sessions) "
                + plural(day.agents.sessions, "session")
            if day.agents.waitingMin > 0 { text += " and waited \(Self.duration(day.agents.waitingMin)) for you" }
            agents = text + "."
        }
    }

    /// "45 min", "2 h", "1 h 50 min".
    static func duration(_ minutes: Int) -> String {
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
