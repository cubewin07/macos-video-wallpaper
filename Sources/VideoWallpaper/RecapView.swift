import SwiftUI
import WallpaperCore

/// The recap itself (#20): the day's numbers, the projects behind them, and the agents' share.
struct RecapCard: View {
    let content: RecapContent
    let day: Date
    /// Shows everything at once, for Reduce Motion and pictures of the interface.
    var isStill = false
    var close: () -> Void = {}
    @State private var isShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Calendar.current.isDateInToday(day) ? "Your day" : "Your day, looking back").font(.title.weight(.semibold))
                    Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide))).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close")
                .accessibilityLabel("Close")
            }
            if !content.stats.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(content.stats.enumerated()), id: \.element.id) { index, stat in
                        self.stat(stat).modifier(Arrival(isShown: isStill || isShown, order: index))
                    }
                }
            }
            if !content.projects.isEmpty {
                VStack(spacing: 8) {
                    ForEach(content.projects) { project in
                        HStack {
                            Text(project.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(project.detail).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .modifier(Arrival(isShown: isStill || isShown, order: content.stats.count))
            }
            if let agents = content.agents {
                Label(agents, systemImage: "terminal")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(Arrival(isShown: isStill || isShown, order: content.stats.count + 1))
            }
        }
        .font(.title3)
        .padding(28)
        .frame(width: 620)
        .background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.12)))
        .contentShape(shape)
        // Room for the shadow inside the window
        .shadow(color: .black.opacity(0.3), radius: 24, y: 10)
        .padding(44)
        .onAppear { isShown = true }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 24, style: .continuous) }

    private func stat(_ stat: RecapContent.Stat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: stat.kind.symbol).foregroundStyle(stat.kind.color).frame(height: 20).accessibilityHidden(true)
            Text(stat.value)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(stat.label).font(.callout).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One after the other, each part fades in and settles.
private struct Arrival: ViewModifier {
    let isShown: Bool
    let order: Int

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown ? 0 : 14)
            .animation(.smooth(duration: 0.6).delay(0.25 + Double(order) * 0.14), value: isShown)
    }
}

extension RecapContent {
    /// The card in one breath, for VoiceOver.
    var spoken: String {
        (["Your day"] + stats.map { "\($0.value) \($0.label)" } + [agents].compactMap { $0 }).joined(separator: ", ")
    }

    /// Stands in for a real day in pictures of the interface.
    static var example: RecapContent {
        let json = """
        {"summary_v":1,"date":"2026-12-22","commits":9,"pushes":4,"tests":{"pass":23,"fail":2},"builds":{"pass":6,"fail":0},
        "repos":{"me/macos-video-wallpaper":{"commits":6,"pushes":2,"tests":{"pass":12,"fail":1},"builds":{"pass":6,"fail":0}},
        "me/pulse":{"commits":3,"pushes":2,"tests":{"pass":11,"fail":1},"builds":{"pass":0,"fail":0}},
        "local/notes":{"commits":0,"pushes":1,"tests":{"pass":0,"fail":0},"builds":{"pass":0,"fail":0}}},
        "agents":{"sessions":3,"running_min":95,"waiting_min":12},"focus":{"sessions":2,"min":110},
        "presence":{"active_min":412,"idle_min":8,"away_min":312,"untracked_min":490}}
        """
        // Checked by the snapshots, the only place that uses it
        return RecapContent(try! DaySummary(json: Data(json.utf8)), pullRequests: PullRequests(opened: 1, merged: 3))
    }
}

extension RecapContent.Stat.Kind {
    fileprivate var symbol: String {
        switch self {
        case .commits: "point.topleft.down.to.point.bottomright.curvepath"
        case .pullRequests: "arrow.triangle.merge"
        case .focus: "scope"
        case .tests: "checkmark.circle"
        case .active: "desktopcomputer"
        case .builds: "hammer"
        }
    }

    fileprivate var color: Color {
        switch self {
        case .commits: .orange
        case .pullRequests: .purple
        case .focus: .indigo
        case .tests: .green
        case .active: .blue
        case .builds: .brown
        }
    }
}

/// When the recap plays, what it may mention, and a button to see it now.
struct RecapControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(store.recapState == .reading ? "Reading Your Day…" : "Play Now") { store.playRecap() }
                    .disabled(store.recapState == .reading)
                Spacer()
                Text("Every day at")
                Menu(EveningLighting.clockText(store.recap.minute)) {
                    ForEach(store.recap.choices, id: \.self) { minute in
                        Button(EveningLighting.clockText(minute)) { store.setRecapTime(minute) }
                    }
                }
                .monospacedDigit()
                .fixedSize()
                .accessibilityLabel("Recap time")
                .disabled(!store.recap.isOn)
            }
            switch store.recapState {
            case .failed(let problem): Notice("\(problem).")
            case .nothing: Text("Nothing to show for today yet.").font(.caption).foregroundStyle(.secondary)
            case .idle, .reading: EmptyView()
            }
            SwitchRow(title: "Name projects", detail: "Turn this off if you often share your screen.",
                      isOn: Binding(get: { store.recap.showsProjects }, set: { on in store.setRecap { $0.showsProjects = on } }))
            SwitchRow(title: "Count pull requests",
                      detail: "Asks GitHub for the ones you opened and merged, using the gh command you are signed in to.",
                      isOn: Binding(get: { store.recap.countsPullRequests },
                                    set: { on in store.setRecap { $0.countsPullRequests = on } }))
            Text("The numbers come from Pulse 0.4 or later, which keeps your days on this Mac. The recap waits while you are away, in a focus session or in a full-screen app.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
