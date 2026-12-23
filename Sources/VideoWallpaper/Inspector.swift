import SwiftUI
import WallpaperCore

/// The right-hand column: what is selected on the shelf, and everything that can be done with it.
struct Inspector: View {
    let store: GalleryStore
    let shelf: GalleryView.Shelf
    let companion: InteractiveWallpaper.Style
    let effect: EffectChoice

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // A running change stays in view whatever is selected
                if let steps = store.steps {
                    StepTracker(steps: steps, compact: true).card()
                } else if store.progress != nil {
                    ProgressLine(store: store).foregroundStyle(.secondary).card()
                }
                switch shelf {
                case .videos: VideoInspector(store: store)
                case .companions: CompanionInspector(store: store, style: companion)
                case .effects: EffectInspector(store: store, effect: effect)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}

/// Picture, name (with a switch for things that are on or off) and one line about it.
private struct InspectorHeading<Preview: View>: View {
    let title: String
    let detail: String
    var isOn: Binding<Bool>?
    /// Height over width of the picture.
    var shape: CGFloat = 10 / 16
    @ViewBuilder let preview: Preview

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear
                .aspectRatio(1 / shape, contentMode: .fit)
                .overlay { preview }
                .clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title).font(.headline).lineLimit(2).truncationMode(.middle)
                    Spacer(minLength: 8)
                    if let isOn { Toggle(title, isOn: isOn).toggleStyle(.switch).controlSize(.small).labelsHidden() }
                }
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Video

private struct VideoInspector: View {
    let store: GalleryStore

    var body: some View {
        if let item = store.selected {
            // Lower than the others: its card shows the picture too, and all its places should fit below.
            InspectorHeading(title: item.name, detail: detail(item), shape: 0.46) {
                if let path = item.path, !store.isMissing(item) {
                    VideoFrame(url: URL(fileURLWithPath: path))
                } else if item.path == nil, let id = item.lockID {
                    VideoFrame(url: store.lockThumbnail(id))
                } else {
                    Color.black.opacity(0.35).overlay {
                        Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) { more(item) }
            if store.isMissing(item) {
                Notice("The file was moved or deleted.")
                HStack {
                    Button("Find File…") { store.locate(item) }.buttonStyle(.borderedProminent)
                    Button("Remove…") { store.remove(item) }.disabled(store.progress != nil)
                }
            } else {
                // What the gallery shows above comes first
                if store.side == .desktop {
                    if item.path != nil { DesktopPlaces(store: store, item: item) }
                    LockPlaces(store: store, item: item)
                } else {
                    LockPlaces(store: store, item: item)
                    if item.path != nil { DesktopPlaces(store: store, item: item) }
                }
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "sidebar.right").font(.title2).foregroundStyle(.tertiary)
                Text(store.items.isEmpty ? "Added videos can be set from here."
                     : "Select a video to put it on a monitor or the lock screen.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        }
    }

    private func detail(_ item: GalleryItem) -> String {
        guard let path = item.path else { return "Lock screen copy only, with no file in My Videos" }
        let kind = WallpaperScene.isBundle(URL(fileURLWithPath: path)) ? "Scene"
            : URL(fileURLWithPath: path).pathExtension.uppercased()
        return [store.sizeText(path), kind].compactMap { $0 }.joined(separator: " · ")
    }

    /// Rare things to do with the file, kept apart from the places it can play.
    private func more(_ item: GalleryItem) -> some View {
        Menu {
            if let path = item.path, !store.isMissing(item) {
                if !WallpaperScene.isBundle(URL(fileURLWithPath: path)) {
                    Button("Make Scene…") { store.openStudio(URL(fileURLWithPath: path)) }
                }
                Button("Show in Finder") { store.showInFinder(item) }
                Divider()
            }
            Button("Remove from My Videos…", role: .destructive) { store.remove(item) }
                .disabled(store.progress != nil)
        } label: {
            Image(systemName: "ellipsis.circle").imageScale(.large)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Make a scene, show in Finder, or remove")
        .accessibilityLabel("More")
    }
}

/// One place a video can go: a check and what undoes it once it is there, else a button.
private struct PlaceRow: View {
    let title: String
    var detail: String?
    let isShown: Bool
    /// The one Return and double-click use.
    var isMain = false
    var verb = "Set"
    var isEnabled = true
    let set: () -> Void
    var remove: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(title).fontWeight(.medium)
                    if isShown {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.accentColor)
                            .accessibilityLabel("Showing here")
                    }
                }
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            if !isShown {
                button(verb, set).prominent(isMain).disabled(!isEnabled)
            } else if let remove {
                button("Remove", remove)
            }
        }
        .controlSize(.small)
        .frame(minHeight: 24)
    }

    private func button(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(name).frame(minWidth: 44) }.accessibilityLabel("\(name), \(title)")
    }
}

private extension View {
    @ViewBuilder func prominent(_ isProminent: Bool) -> some View {
        if isProminent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
    }
}

private struct DesktopPlaces: View {
    let store: GalleryStore
    let item: GalleryItem

    var body: some View {
        let isFront = store.side == .desktop
        VStack(alignment: .leading, spacing: 6) {
            GroupHeading("Desktop")
            VStack(spacing: 6) {
                if store.isSpanning {
                    PlaceRow(title: store.names(store.spannedIDs), detail: item.path.flatMap(store.fitShort) ?? "Spanned",
                             isShown: item.isPanorama, isMain: isFront && store.targetIsSpanned, verb: "Span",
                             set: { store.span(item) }, remove: store.stopSpanning)
                }
                ForEach(store.displays.filter { !store.spannedIDs.contains($0.id) }.sorted { $0.number < $1.number }) { display in
                    PlaceRow(title: store.title(display),
                             isShown: item.displays.contains(display.id),
                             isMain: isFront && display.id == store.targetID,
                             set: { store.setOnDesktop(item, display: display.id) },
                             remove: { store.clearDesktop(display.id) })
                }
                if !store.isSpanning, store.displays.count > 1 {
                    PlaceRow(title: "Across all monitors", detail: item.path.flatMap(store.fitShort), isShown: false,
                             verb: "Span", set: { store.span(item) })
                }
            }
            .card()
        }
    }
}

private struct LockPlaces: View {
    let store: GalleryStore
    let item: GalleryItem

    var body: some View {
        let monitors = store.displays.sorted { $0.number < $1.number }
        VStack(alignment: .leading, spacing: 6) {
            GroupHeading("Lock screen")
            if let problem = store.lockProblem {
                Notice(problem)
                Button("Open Wallpaper Settings") { store.openWallpaperSettings() }.buttonStyle(.link)
            } else {
                VStack(spacing: 6) {
                    ForEach(monitors) { display in
                        PlaceRow(title: store.title(display), detail: detail(display),
                                 isShown: store.isLockScreen(item, on: display),
                                 isMain: store.side == .lockScreen && display.id == store.targetID,
                                 isEnabled: store.canChooseLockScreen(item),
                                 set: { store.showOnLockScreen(item, displays: [display.id]) })
                    }
                    if monitors.count > 1, !monitors.allSatisfy({ store.isLockScreen(item, on: $0) }) {
                        PlaceRow(title: "All monitors", isShown: false, isEnabled: store.canChooseLockScreen(item),
                                 set: { store.showOnLockScreen(item, displays: monitors.map(\.id)) })
                    }
                }
                .card()
                if item.lockID == nil {
                    Text("A copy is converted for macOS the first time. That can take a few minutes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// What it shows now, so it is clear what setting another replaces.
    private func detail(_ display: GalleryStore.Display) -> String? {
        guard !store.isLockScreen(item, on: display), let look = store.lockLook(display) else { return nil }
        return look.differsBySpace ? "Differs by Space" : "Now \(look.name)"
    }
}

// MARK: - Companions and effects

private struct CompanionInspector: View {
    let store: GalleryStore
    let style: InteractiveWallpaper.Style
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        // Its tuning is shown for the chosen one only; the others keep none of their own.
        let isChosen = store.interactive.style == style
        InspectorHeading(title: style.title, detail: style.summary,
                         isOn: Binding(get: { store.isUsing(style) }, set: { store.use(style, on: $0) })) {
            ZStack {
                PreviewBackdrop()
                CompanionPreview(style: style, variant: isChosen ? store.interactive.variant : nil,
                                 energy: store.interactive.strength, size: store.interactive.size, animates: true,
                                 plays: !reducesMotion)
            }
            .overlay(alignment: .bottomTrailing) {
                if !reducesMotion { PlayHint("Click, drag or throw") }
            }
        }
        DesktopState(store: store, style: style)
        if isChosen {
            VStack(alignment: .leading, spacing: 12) {
                InteractiveSliders(store: store)
                CompanionOptions(store: store)
            }
            .disabled(!store.interactive.isOn)
        }
        Hint(style.hint)
    }
}

/// What the switch above does to the desktop, when that is not plain.
private struct DesktopState: View {
    let store: GalleryStore
    let style: InteractiveWallpaper.Style

    var body: some View {
        if store.isUsing(style) {
            if let problem = store.effectsProblem { Notice(problem) }
        } else if store.interactive.isOn {
            Hint("Turning this on replaces \(store.interactive.style.title).")
        }
    }
}

/// Says that a preview can be played with.
private struct PlayHint: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption2).foregroundStyle(.white.opacity(0.7)).padding(7).allowsHitTesting(false)
    }
}

private struct Hint: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct EffectInspector: View {
    let store: GalleryStore
    let effect: EffectChoice
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// What the switches below say, also while the toys are off, so they can be tried here first.
    private var shownToys: DeskToys {
        var toys = store.toys
        toys.isOn = true
        return toys
    }

    private var shownWeather: DeskWeather {
        var weather = store.weather
        weather.isOn = true
        return weather
    }

    var body: some View {
        InspectorHeading(title: effect.title, detail: detail,
                         isOn: Binding(get: { store.isOn(effect) }, set: { store.set(effect, on: $0) })) {
            ZStack {
                PreviewBackdrop()
                if effect == .toys {
                    CompanionPreview(style: nil, toys: shownToys, animates: true, plays: !reducesMotion)
                } else if effect == .weather {
                    CompanionPreview(style: nil, weather: shownWeather, animates: true, plays: !reducesMotion)
                } else {
                    EffectPreview(effect: effect, animates: true)
                }
            }
            .overlay(alignment: .topTrailing) {
                if effect == .toys, !reducesMotion { PlayHint("Drag, throw or click") }
            }
        }
        switch effect {
        case .ripple, .bloom, .sparks:
            if let style = effect.style {
                DesktopState(store: store, style: style)
                if store.interactive.style == style {
                    InteractiveSliders(store: store).disabled(!store.interactive.isOn)
                }
                Hint(style.hint)
            }
        case .toys:
            if store.toys.isOn, let problem = store.effectsProblem { Notice(problem) }
            ToyControls(store: store)
            Hint("They bounce off windows and the Dock, ride a window you move, and companions play with them.")
        case .weather:
            if store.weather.isOn, let problem = store.effectsProblem { Notice(problem) }
            WeatherControls(store: store)
        case .windows:
            if store.windowAwareness.isOn, let problem = store.effectsProblem { Notice(problem) }
            WindowAwareControls(store: store)
        case .evening:
            EveningControls(store: store)
        }
    }

    private var detail: String {
        switch effect {
        case .evening where store.evening.isOn: store.eveningStatus
        case .windows: store.windowAwareness.style.explanation
        default: effect.explanation
        }
    }
}
