import SwiftUI
import WallpaperCore

/// Quick controls behind the menu bar icon, so the gallery window is needed only to add videos.
/// The home page stays short: what each monitor plays, then tiles that open the rest.
struct MenuBarView: View {
    enum Page: String, CaseIterable {
        case companion, toys, weather, evening, dayScenes, windows, lockScreen, edgeGlow, recap, settings

        var title: String {
            switch self {
            case .companion: "Companions and click effects"
            case .toys: "Toys"
            case .weather: "Weather"
            case .evening: "Evening lighting"
            case .dayScenes: "Day scenes"
            case .windows: "Window focus"
            case .lockScreen: "Lock screen"
            case .edgeGlow: "Edge glow"
            case .recap: "Daily recap"
            case .settings: "Settings"
            }
        }
    }

    let store: GalleryStore
    let openGallery: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Pages keep the home page's height, so the popover does not jump.
    @State private var homeHeight: CGFloat = 440

    init(store: GalleryStore, openGallery: @escaping () -> Void) {
        self.store = store
        self.openGallery = openGallery
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let page = store.popoverPage {
                detail(page).transition(slide(from: 28))
            } else {
                home.transition(slide(from: -28)).onGeometryChange(for: CGFloat.self, of: \.size.height) { homeHeight = $0 }
            }
        }
        .animation(.snappy(duration: 0.22), value: store.popoverPage)
        .frame(width: 340)
        .clipped()
        .font(.callout)
    }

    /// Pages come from the right and home from the left; with Reduce Motion they only fade.
    private func slide(from x: CGFloat) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(x: x))
    }

    // MARK: - Home

    private var home: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            monitors
            tiles
            footer
        }
        .padding(14)
    }

    private var header: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Video Wallpaper").font(.headline)
                Text(store.playbackSummary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            PauseAllButton(store: store)
            Button { store.popoverPage = .settings } label: {
                Image(systemName: "gearshape").frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .help("Settings")
            .accessibilityLabel("Settings")
        }
        .buttonStyle(.borderless)
        .imageScale(.large)
    }

    private var monitors: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.displays.isEmpty {
                Text("No monitors found.").foregroundStyle(.secondary)
            }
            if store.displays.count > 1 {
                HStack {
                    GroupHeading("Desktop")
                    Spacer()
                    LayoutPicker(store: store)
                }
            }
            if let panorama = store.panorama {
                PanoramaRow(store: store, video: panorama, addVideos: addVideos).card()
            }
            ForEach(store.displays.filter { !store.spannedIDs.contains($0.id) }) {
                MonitorRow(store: store, display: $0, addVideos: addVideos).card()
            }
        }
    }

    /// The open panel belongs to the gallery window, so that comes up first.
    private func addVideos() {
        openGallery()
        store.addVideos()
    }

    private var tiles: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                tile(.companion, store.interactive.style.isCompanion ? "Companion" : "Click effect",
                     icon: store.interactive.style.isCompanion ? "pawprint.fill" : "cursorarrow.rays",
                     state: !store.interactive.isOn ? "Off" : store.effectsProblem ?? store.interactive.style.title)
                tile(.evening, "Evening lighting", icon: "moon.stars.fill", state: store.evening.isOn ? eveningWord : "Off")
            }
            GridRow {
                tile(.windows, "Window focus", icon: "macwindow.on.rectangle",
                     state: !store.windowAwareness.isOn ? "Off" : store.effectsProblem
                        ?? (store.windowAwareness.style == .backdrop ? "Backdrop" : "Halo"))
                tile(.lockScreen, "Lock screen", icon: "lock.fill", state: lockWord)
            }
            GridRow {
                tile(.toys, "Toys", icon: "volleyball.fill", state: !store.toys.isOn ? "Off" : store.effectsProblem ?? toysWord)
                tile(.weather, "Weather", icon: "cloud.snow.fill",
                     state: weatherWord)
            }
            GridRow {
                tile(.edgeGlow, "Edge glow", icon: "rectangle.dashed",
                     state: store.edgeGlow.isOn ? store.edgeGlowStatus : "Off")
                tile(.dayScenes, "Day scenes", icon: "sun.horizon.fill",
                     state: store.dayScenes.isOn ? store.dayScenesStatus.components(separatedBy: " · ")[0] : "Off")
            }
            tile(.recap, "Daily recap", icon: "flag.checkered", state: recapWord)
        }
    }

    private var recapWord: String {
        store.recap.isOn ? "Your day in numbers, at \(EveningLighting.clockText(store.recap.minute))" : "Off"
    }

    private var eveningWord: String {
        switch store.clock.phase {
        case .day: "From \(EveningLighting.clockText(store.evening.start))"
        case .evening: "Warm now"
        case .beforeBed: "Dimming"
        case .windDown: "Bedtime look"
        case .morning: "Fading back"
        }
    }

    private var weatherWord: String {
        guard store.weather.isOn || store.devWeather.isOn else { return "Off" }
        // The user's own weather shows whenever the projects are calm
        let ownShows = store.weather.isOn && !(store.devWeather.isOn && store.showsDevWeather)
        return store.effectsProblem ?? (ownShows ? store.weather.kind.title : store.devWeatherStatus)
    }

    private var toysWord: String { store.toys.kinds.map(\.title).joined(separator: ", ") }

    private var lockWord: String {
        if store.progress != nil { return "Working…" }
        let looks = store.displays.compactMap(store.lockLook)
        guard store.lockProblem == nil, let first = looks.first else { return "Needs setup" }
        if looks.contains(where: \.differsBySpace) { return "Differs by Space" }
        let count = Set(looks.map(\.name)).count
        return count == 1 ? first.name : "\(count) videos"
    }

    /// One feature: its state, and a switch where there is one. The rest of the tile opens its page.
    private func tile(_ target: Page, _ title: String, icon: String, state: String) -> some View {
        let isOn = isOn(target)
        let active = isOn?.wrappedValue == true
        return Button { store.popoverPage = target } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(active ? Color.accentColor : .secondary)
                    .frame(height: 16)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(title).fontWeight(.medium)
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    Text(state).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .card(highlighted: active)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(state). Open")
        .overlay(alignment: .topTrailing) {
            if let isOn {
                Toggle(title, isOn: isOn).toggleStyle(.switch).controlSize(.mini).labelsHidden().padding(10)
            }
        }
    }

    /// The switch of a feature; the lock screen and settings pages have none.
    private func isOn(_ page: Page) -> Binding<Bool>? {
        switch page {
        case .companion: Binding(get: { store.interactive.isOn }, set: { on in store.setInteractive { $0.isOn = on } })
        case .weather: Binding(get: { store.weather.isOn }, set: { on in store.setWeather { $0.isOn = on } })
        case .toys: Binding(get: { store.toys.isOn }, set: { store.switchToys(on: $0) })
        case .evening: Binding(get: { store.evening.isOn }, set: { on in store.setEvening { $0.isOn = on } })
        case .dayScenes: Binding(get: { store.dayScenes.isOn }, set: { on in store.setDayScenes { $0.isOn = on } })
        case .windows: Binding(get: { store.windowAwareness.isOn }, set: { on in store.setWindowAwareness { $0.isOn = on } })
        case .edgeGlow: Binding(get: { store.edgeGlow.isOn }, set: { on in store.setEdgeGlow { $0.isOn = on } })
        case .recap: Binding(get: { store.recap.isOn }, set: { store.switchRecap(on: $0) })
        case .lockScreen, .settings: nil
        }
    }

    private var footer: some View {
        HStack {
            Button("Open Gallery…", action: openGallery)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("o", modifiers: .command)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .keyboardShortcut("q", modifiers: .command)
        }
    }

    // MARK: - Pages

    private func detail(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button { store.popoverPage = nil } label: {
                    Image(systemName: "chevron.left").frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .help("Back")
                .accessibilityLabel("Back")
                Text(page.title).font(.headline)
                Spacer()
                if let isOn = isOn(page) {
                    Toggle(page.title, isOn: isOn).toggleStyle(.switch).controlSize(.small).labelsHidden()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content(page) }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: max(440, homeHeight))
    }

    @ViewBuilder private func content(_ page: Page) -> some View {
        switch page {
        case .companion:
            if store.interactive.isOn, let problem = store.effectsProblem { Notice(problem) }
            InteractiveControls(store: store)
        case .toys:
            banner(.toys, isOn: store.toys.isOn)
            if store.toys.isOn, let problem = store.effectsProblem { Notice(problem) }
            Text("Drag and throw them on the empty desktop. Companions play with them.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ToyControls(store: store)
        case .weather:
            banner(.weather, isOn: store.weather.isOn)
            if store.weather.isOn, let problem = store.effectsProblem { Notice(problem) }
            WeatherControls(store: store)
        case .evening:
            banner(.evening, isOn: store.evening.isOn)
            Text(store.evening.isOn ? store.eveningStatus : "Warms and dims desktop videos toward bedtime.")
                .foregroundStyle(.secondary)
            EveningControls(store: store)
        case .dayScenes:
            Text(store.dayScenes.isOn ? "\(store.dayScenesStatus)."
                 : "Scenes with a dawn, day, dusk or night version play the one that fits the sun, and fade into the next.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            DaySceneControls(store: store)
        case .windows:
            banner(.windows, isOn: store.windowAwareness.isOn)
            if store.windowAwareness.isOn, let problem = store.effectsProblem { Notice(problem) }
            Text(store.windowAwareness.style.explanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            WindowAwareControls(store: store)
        case .lockScreen:
            LockScreenPage(store: store) {
                store.side = .lockScreen
                openGallery()
            }
        case .edgeGlow:
            Text(store.edgeGlow.isOn ? "\(store.edgeGlowStatus)."
                 : "A thin line along the screen edges, above all windows, shows how your projects are doing.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            EdgeGlowControls(store: store)
        case .recap:
            Text("A card with your commits, focus time and tests, shown once a day when you finish work.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            RecapControls(store: store)
        case .settings:
            SettingsControls(store: store)
        }
    }

    /// Shows what the feature does, moving while it is on.
    private func banner(_ effect: EffectChoice, isOn: Bool) -> some View {
        EffectPreview(effect: effect, animates: isOn, isWide: true, weather: store.weather.kind)
            .frame(height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .saturation(isOn ? 1 : 0.35)
    }
}

/// Pauses or resumes every monitor.
struct PauseAllButton: View {
    let store: GalleryStore

    var body: some View {
        Button { store.setPaused(!store.isPaused) } label: {
            Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .disabled(store.playingCount == 0 && !store.isPaused)
        .help(store.isPaused ? "Resume all monitors" : "Pause all monitors")
        .accessibilityLabel(store.isPaused ? "Resume all monitors" : "Pause all monitors")
    }
}

/// A video per monitor, or one across them. Only for two monitors or more.
struct LayoutPicker: View {
    let store: GalleryStore

    var body: some View {
        Picker("Layout", selection: Binding(
            get: { store.isSpanning },
            set: { $0 ? store.startSpanning() : store.stopSpanning() })) {
            Text("Separate").tag(false)
            Text("Spanned").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .controlSize(.small)
        .disabled(!store.isSpanning && store.desktopVideos.isEmpty)
        .help("Separate: a video per monitor. Spanned: one video across your monitors.")
    }
}

/// A small still beside a monitor's name.
private struct RowPicture: View {
    let url: URL?
    var missing = false
    var isDimmed = false

    var body: some View {
        Group {
            if let url {
                VideoFrame(url: url)
            } else {
                Color.secondary.opacity(0.18).overlay {
                    Image(systemName: missing ? "exclamationmark.triangle" : "photo").foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 64, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.15)))
        .opacity(isDimmed ? 0.55 : 1)
        .accessibilityHidden(true)
    }
}

/// Where a monitor stands, then its model.
private struct MonitorName: View {
    let store: GalleryStore
    let display: GalleryStore.Display

    var body: some View {
        HStack(spacing: 5) {
            Text(store.title(display)).fontWeight(.medium).layoutPriority(1)
            if store.title(display) != display.name { Text(display.name).font(.caption).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
    }
}

/// A menu that reads as the chosen video's name.
private struct VideoMenu<Items: View>: View {
    let label: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: {
            Text(label).lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 200, alignment: .leading)
        // The borderless menu draws its label a little to the right of text above it
        .padding(.leading, -3)
    }
}

/// One monitor: what it plays, a menu to change it, and its own pause button.
private struct MonitorRow: View {
    let store: GalleryStore
    let display: GalleryStore.Display
    let addVideos: () -> Void

    private var isPaused: Bool { store.pausedDisplays.contains(display.id) }

    var body: some View {
        let note = store.pauseNote(display)
        HStack(spacing: 10) {
            RowPicture(url: display.isMissing ? nil : display.video, missing: display.isMissing, isDimmed: note != nil)
            VStack(alignment: .leading, spacing: 1) {
                MonitorName(store: store, display: display)
                picker
                // "Paused" alone says no more than the button beside it
                if let note, note != "Paused" {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button {
                store.setPaused(!isPaused, display: display.id)
            } label: {
                Image(systemName: isPaused ? "play.fill" : "pause.fill").frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(display.video == nil || display.isMissing || store.isPaused)
            .help(isPaused ? "Resume this monitor" : "Pause this monitor")
            .accessibilityLabel(isPaused ? "Resume \(store.title(display))" : "Pause \(store.title(display))")
        }
    }

    private var picker: some View {
        VideoMenu(label: label) {
            ForEach(store.desktopVideos) { item in
                Toggle(item.name, isOn: Binding(get: { item.path == display.video?.path },
                                                set: { if $0 { store.setOnDesktop(item, display: display.id) } }))
            }
            if !store.desktopVideos.isEmpty { Divider() }
            Toggle("System Wallpaper", isOn: Binding(get: { display.video == nil },
                                                     set: { if $0 { store.clearDesktop(display.id) } }))
            Button("Add Videos…", action: addVideos)
        }
    }

    private var label: String {
        guard let video = display.video else { return "System wallpaper" }
        let name = video.deletingPathExtension().lastPathComponent
        return display.isMissing ? "\(name) (not found)" : name
    }
}

/// The one video spread across the chosen monitors, with a menu to pick another.
private struct PanoramaRow: View {
    let store: GalleryStore
    let video: URL
    let addVideos: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RowPicture(url: video, isDimmed: store.isPaused || !store.powerPauses.isEmpty)
            VStack(alignment: .leading, spacing: 1) {
                Text(store.names(store.spannedIDs)).fontWeight(.medium).lineLimit(1)
                VideoMenu(label: video.deletingPathExtension().lastPathComponent) {
                    ForEach(store.desktopVideos) { item in
                        Toggle(item.name, isOn: Binding(get: { item.isPanorama }, set: { if $0 { store.span(item) } }))
                    }
                    Divider()
                    Button("Add Videos…", action: addVideos)
                }
                if let fit = store.fit(video.path) {
                    Text(fit.isGood ? "\(Int((fit.visible * 100).rounded()))% of the picture shows"
                         : "\(Int(((1 - fit.visible) * 100).rounded()))% cut off; change it in the gallery")
                        .font(.caption)
                        .foregroundStyle(fit.isGood ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .help(store.fitText(video.path) ?? "")
    }
}

/// Each monitor's lock screen, with a menu to change it here.
private struct LockScreenPage: View {
    let store: GalleryStore
    let openGallery: () -> Void

    var body: some View {
        if let steps = store.steps {
            StepTracker(steps: steps, compact: true).card()
        } else if store.progress != nil {
            ProgressLine(store: store).card()
        }
        if let problem = store.lockProblem {
            Notice(problem)
        } else {
            VStack(spacing: 8) {
                ForEach(store.displays.sorted { $0.number < $1.number }) { row($0).card() }
            }
            Text("The first time a video is used, a copy is converted for macOS. That can take a few minutes, and you can keep working.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Preview in Gallery…", action: openGallery)
        }
        Button("Open Wallpaper Settings") { store.openWallpaperSettings() }
            .buttonStyle(.link)
    }

    private func row(_ display: GalleryStore.Display) -> some View {
        let look = store.lockLook(display)
        let choices = store.items.filter { !store.isMissing($0) }
        return HStack(spacing: 10) {
            RowPicture(url: look?.picture)
            VStack(alignment: .leading, spacing: 1) {
                MonitorName(store: store, display: display)
                VideoMenu(label: look?.name ?? "Unknown") {
                    ForEach(choices) { item in
                        Toggle(item.name, isOn: Binding(
                            get: { store.isLockScreen(item, on: display) },
                            set: { if $0 { store.showOnLockScreen(item, displays: [display.id]) } }))
                    }
                    if choices.isEmpty { Text("Add videos in the gallery first") }
                }
                .disabled(store.progress != nil)
                if look?.differsBySpace == true {
                    Text("Differs by Space").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
