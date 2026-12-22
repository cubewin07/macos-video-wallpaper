import SwiftUI
import WallpaperCore

/// Quick controls behind the menu bar icon, so the gallery window is needed only to add videos.
/// The home page stays short: what each monitor plays, then four tiles that open the rest.
struct MenuBarView: View {
    enum Page: String, CaseIterable {
        case companion, evening, windows, lockScreen, settings

        var title: String {
            switch self {
            case .companion: "Companions and click effects"
            case .evening: "Evening lighting"
            case .windows: "Window focus"
            case .lockScreen: "Lock screen"
            case .settings: "Settings"
            }
        }
    }

    let store: GalleryStore
    let openGallery: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Page?
    /// Pages keep the home page's height, so the popover does not jump.
    @State private var homeHeight: CGFloat = 440

    init(store: GalleryStore, page: Page? = nil, openGallery: @escaping () -> Void) {
        self.store = store
        self.openGallery = openGallery
        _page = State(initialValue: page)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let page {
                detail(page).transition(slide(from: 28))
            } else {
                home.transition(slide(from: -28)).onGeometryChange(for: CGFloat.self, of: \.size.height) { homeHeight = $0 }
            }
        }
        .animation(.snappy(duration: 0.22), value: page)
        .frame(width: 340)
        .clipped()
        .font(.callout)
    }

    /// Pages come from the right and home from the left; with Reduce Motion they only fade.
    private func slide(from x: CGFloat) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(x: x))
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            monitors
            tiles
            footer
        }
        .padding(14)
    }

    private var monitors: some View {
        VStack(spacing: 8) {
            if store.displays.isEmpty {
                Text("No monitors found.").foregroundStyle(.secondary)
            }
            if store.displays.count > 1 {
                Picker("Layout", selection: Binding(
                    get: { store.isSpanning },
                    set: { $0 ? store.startSpanning() : store.stopSpanning() })) {
                    Text("Separate").tag(false)
                    Text("Spanned").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(!store.isSpanning && store.desktopVideos.isEmpty)
            }
            if let panorama = store.panorama {
                PanoramaRow(store: store, video: panorama).card()
            }
            ForEach(store.displays.filter { !store.spannedIDs.contains($0.id) }) {
                MonitorRow(store: store, display: $0).card()
            }
        }
    }

    private var tiles: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                tile(.companion, "Companion", icon: "pawprint.fill",
                     state: store.interactive.isOn ? store.interactive.style.title : "Off",
                     isOn: Binding(get: { store.interactive.isOn },
                                   set: { on in store.setInteractive { $0.isOn = on } }))
                tile(.evening, "Evening", icon: "moon.stars.fill",
                     state: store.evening.isOn ? eveningWord : "Off",
                     isOn: Binding(get: { store.evening.isOn }, set: { on in store.setEvening { $0.isOn = on } }))
            }
            GridRow {
                tile(.windows, "Windows", icon: "macwindow.on.rectangle",
                     state: !store.windowAwareness.isOn ? "Off"
                        : store.windowAwareness.style == .backdrop ? "Backdrop" : "Halo",
                     isOn: Binding(get: { store.windowAwareness.isOn },
                                   set: { on in store.setWindowAwareness { $0.isOn = on } }))
                tile(.lockScreen, "Lock screen", icon: "lock.fill", state: lockWord, isOn: nil)
            }
        }
    }

    private var eveningWord: String {
        switch store.clock.phase {
        case .day: "Day look"
        case .evening: "Warm now"
        case .beforeBed: "Dimming"
        case .windDown: "Bedtime"
        case .morning: "Fading back"
        }
    }

    private var lockWord: String {
        if store.progress != nil { return "Working…" }
        if store.isCatalogUnreadable || store.lockSummary.isEmpty { return "Not readable" }
        let names = Set(store.lockSummary.map(\.video))
        return names.count == 1 ? names.first! : "\(names.count) videos"
    }

    /// One feature: its state, a switch where there is one, and its page behind the rest.
    private func tile(_ target: Page, _ title: String, icon: String, state: String,
                      isOn: Binding<Bool>?) -> some View {
        let active = isOn?.wrappedValue == true
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(active ? Color.accentColor : .secondary)
                    .frame(height: 16)
                Spacer()
                if let isOn {
                    Toggle(title, isOn: isOn).toggleStyle(.switch).controlSize(.mini).labelsHidden()
                } else {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
            Button { page = target } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(title).fontWeight(.medium)
                        if isOn != nil {
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    Text(state).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(state). Open")
        }
        .card(highlighted: active)
    }

    private func detail(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { self.page = nil } label: { Image(systemName: "chevron.left").frame(width: 18, height: 18) }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
                    .help("Back")
                    .accessibilityLabel("Back")
                Text(page.title).font(.headline)
                Spacer()
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { content(page) }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: max(440, homeHeight))
    }

    @ViewBuilder private func content(_ page: Page) -> some View {
        switch page {
        case .companion:
            switchRow(store.interactive.style.title, store.interactive.isOn ? store.interactiveStatus : "Off", isOn: Binding(
                get: { store.interactive.isOn }, set: { on in store.setInteractive { $0.isOn = on } }))
            InteractiveControls(store: store).disabled(!store.interactive.isOn)
        case .evening:
            EveningControls(store: store)
        case .windows:
            switchRow("React to windows",
                      store.windowAwareness.isOn ? store.windowAwarenessStatus : "Off", isOn: Binding(
                get: { store.windowAwareness.isOn }, set: { on in store.setWindowAwareness { $0.isOn = on } }))
            WindowAwareControls(store: store).disabled(!store.windowAwareness.isOn)
        case .lockScreen:
            LockScreenStatus(store: store)
        case .settings:
            SettingsControls(store: store)
            Divider()
            Button("Open Data Folder") { store.openDataFolder() }
                .buttonStyle(.link)
                .help("Settings, lock screen video copies and catalog backups")
        }
    }

    private func switchRow(_ title: String, _ detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Video Wallpaper").font(.headline)
                Text(summary).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                store.setPaused(!store.isPaused)
            } label: {
                Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(playingCount == 0 && !store.isPaused)
            .help(store.isPaused ? "Resume all monitors" : "Pause all monitors")
            .accessibilityLabel(store.isPaused ? "Resume all monitors" : "Pause all monitors")
            Button { page = .settings } label: { Image(systemName: "gearshape").frame(width: 18, height: 18) }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .help("Settings")
                .accessibilityLabel("Settings")
        }
    }

    private var playingCount: Int {
        (store.isSpanning ? 1 : 0) + store.displays.filter {
            !store.spannedIDs.contains($0.id) && $0.video != nil && !$0.isMissing
        }.count
    }

    private var summary: String {
        if store.isPaused { return "Paused" }
        if store.powerPauses.contains(.heat) { return "Paused while your Mac is hot" }
        if store.powerPauses.contains(.battery) { return "Paused on battery power" }
        let spanned = store.spannedIDs
        let playing = store.displays.filter {
            !spanned.contains($0.id) && $0.video != nil && !$0.isMissing
                && !store.pausedDisplays.contains($0.id) && !store.coveredDisplays.contains($0.id)
        }
        // A hidden span falls through to the count of the other monitors.
        if store.isSpanning, !spanned.isEmpty, !spanned.allSatisfy(store.coveredDisplays.contains) {
            let rest = playing.isEmpty ? "" : " + \(playing.count) more"
            return "Spanning \(store.names(spanned))\(rest)"
        }
        let hidden = store.displays.contains {
            ($0.video != nil || spanned.contains($0.id)) && store.coveredDisplays.contains($0.id)
        }
        switch playing.count {
        case 0 where hidden: return "Paused behind a full-screen app"
        case 0: return "No desktop videos playing"
        case 1: return "Playing on 1 monitor"
        default: return "Playing on \(playing.count) monitors"
        }
    }

    private var footer: some View {
        HStack {
            Button("Open Gallery…", action: openGallery)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(",", modifiers: .command)
            Spacer()
            Text(verbatim: "v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
        }
    }
}

private extension View {
    /// The rounded panel behind a monitor or a tile.
    func card(highlighted: Bool = false) -> some View {
        padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(highlighted ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// One monitor: what it plays, a menu to change it, and its own pause button.
private struct MonitorRow: View {
    let store: GalleryStore
    let display: GalleryStore.Display

    private var isPaused: Bool { store.pausedDisplays.contains(display.id) }
    private var isCovered: Bool { store.coveredDisplays.contains(display.id) && display.video != nil }
    private var current: String? { display.video?.path }

    var body: some View {
        HStack(spacing: 10) {
            thumbnail
                .frame(width: 64, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.15)))
                .opacity(isPaused || isCovered || store.isPaused || !store.powerPauses.isEmpty ? 0.55 : 1)

            VStack(alignment: .leading, spacing: 1) {
                Text(display.name).fontWeight(.medium).lineLimit(1)
                picker
                if isCovered {
                    Text("Paused, hidden by a full-screen window")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button {
                store.setPaused(!isPaused, display: display.id)
            } label: {
                Image(systemName: isPaused ? "play.fill" : "pause.fill").frame(width: 14)
            }
            .buttonStyle(.borderless)
            .disabled(display.video == nil || display.isMissing || store.isPaused)
            .help(isPaused ? "Resume this monitor" : "Pause this monitor")
            .accessibilityLabel(isPaused ? "Resume \(display.name)" : "Pause \(display.name)")
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let video = display.video, !display.isMissing {
            VideoFrame(url: video)
        } else {
            Color.secondary.opacity(0.18).overlay {
                Image(systemName: display.isMissing ? "exclamationmark.triangle" : "photo")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var picker: some View {
        Menu {
            ForEach(store.desktopVideos) { item in
                Button {
                    store.setOnDesktop(item, display: display.id)
                } label: {
                    if item.path == current { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                }
            }
            if !store.desktopVideos.isEmpty { Divider() }
            Button("System Wallpaper") { store.clearDesktop(display.id) }
                .disabled(display.video == nil)
        } label: {
            Text(label).lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 190, alignment: .leading)
        .foregroundStyle(.secondary)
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

    var body: some View {
        HStack(spacing: 10) {
            VideoFrame(url: video)
                .frame(width: 64, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.15)))
                .opacity(store.isPaused || !store.powerPauses.isEmpty ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text("Spanned: \(store.names(store.spannedIDs))").fontWeight(.medium).lineLimit(1)
                Menu {
                    ForEach(store.desktopVideos) { item in
                        Button {
                            store.span(item)
                        } label: {
                            if item.isPanorama { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                        }
                    }
                } label: {
                    Text(video.deletingPathExtension().lastPathComponent).lineLimit(1).truncationMode(.middle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 190, alignment: .leading)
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

private struct LockScreenStatus: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let steps = store.steps {
                StepTracker(steps: steps, compact: true)
            } else {
                ProgressLine(store: store)
            }
            if store.isCatalogUnreadable {
                Text("Open Wallpaper Settings once so macOS creates its video list.")
                    .foregroundStyle(.secondary)
            } else if store.lockSummary.isEmpty {
                Text("Could not read the lock screen settings.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.lockSummary, id: \.id) { line in
                    Text("\(line.monitor): \(line.video)").lineLimit(2)
                }
                Text("To change one, use Lock Screen on a video in the gallery.")
                    .foregroundStyle(.secondary)
            }
            Button("Open Wallpaper Settings") { store.openWallpaperSettings() }
                .buttonStyle(.link)
        }
    }
}
