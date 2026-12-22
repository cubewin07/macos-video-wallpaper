import SwiftUI
import WallpaperCore

/// The right-hand column: what is selected on the shelf, and everything that can be done with it.
struct Inspector: View {
    let store: GalleryStore
    let shelf: GalleryView.Shelf
    let effect: EffectChoice

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // A running change stays in view whatever is selected
                if let steps = store.steps {
                    StepTracker(steps: steps, compact: true)
                } else if store.progress != nil {
                    ProgressLine(store: store).foregroundStyle(.secondary)
                }
                switch shelf {
                case .videos: VideoInspector(store: store)
                case .companions: CompanionInspector(store: store)
                case .effects: EffectInspector(store: store, effect: effect)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}

/// Picture, name and one line about it.
private struct InspectorHeading<Preview: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let preview: Preview

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay { preview }
                .clipShape(RoundedRectangle(cornerRadius: 9))
            Text(title).font(.headline).lineLimit(2).truncationMode(.middle)
            Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct VideoInspector: View {
    let store: GalleryStore

    var body: some View {
        if let item = store.selected {
            InspectorHeading(title: item.name, detail: detail(item)) {
                if let path = item.path, !store.isMissing(item) {
                    VideoFrame(url: URL(fileURLWithPath: path))
                } else if item.path == nil, let id = item.lockID {
                    VideoFrame(url: store.lockThumbnail(id))
                } else {
                    Color.black.opacity(0.35)
                }
            }
            VStack(spacing: 8) { buttons(item) }
                .controlSize(.large)
                .padding(.top, 4)
        } else {
            Text(store.items.isEmpty ? "Added videos are listed on the left."
                 : "Select a video to put it on a monitor or the lock screen.")
                .foregroundStyle(.secondary)
        }
    }

    private func detail(_ item: GalleryItem) -> String {
        if store.isMissing(item) { return "File not found. Move it back, or remove it here." }
        if let places = item.lockID.flatMap(store.lockPlaces) {
            return (item.displays.isEmpty ? "" : "On your desktop · ") + "Lock screen on \(places)"
        }
        if item.isPanorama { return item.path.flatMap(store.fitText) ?? "Spread across your monitors" }
        if store.isSpanning && item.displays.isEmpty {
            return item.path.flatMap(store.fitText).map { "If spanned: \($0)" } ?? "Not in use"
        }
        return item.displays.isEmpty ? "Not in use" : "On your desktop"
    }

    @ViewBuilder private func buttons(_ item: GalleryItem) -> some View {
        if item.path != nil, store.isSpanning {
            if item.isPanorama {
                wide("Spanning", icon: "checkmark") {}.disabled(true)
            } else {
                wide("Span Across Monitors") { store.span(item) }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isMissing(item))
            }
            if let display = store.target, !store.spannedIDs.contains(display.id), !item.displays.contains(display.id) {
                wide("Set on \(store.labels[display.id] ?? display.name)") {
                    store.setOnDesktop(item, display: display.id)
                }
                .disabled(store.isMissing(item))
            }
        } else if item.path != nil, let display = store.target {
            if item.displays.contains(display.id) {
                wide("On \(display.name)", icon: "checkmark") {}.disabled(true)
            } else {
                wide("Set on \(display.name)") { store.setOnDesktop(item, display: display.id) }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isMissing(item))
            }
        }
        LockScreenMenu(store: store, item: item)
            .frame(maxWidth: .infinity)
        if item.path != nil {
            wide("Remove from My Videos", icon: "trash") { store.remove(item) }
                .disabled(store.progress != nil)
        }
    }

    private func wide(_ title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon) }
                Text(title).lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct CompanionInspector: View {
    let store: GalleryStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let style = store.interactive.style
        if style.isCompanion {
            InspectorHeading(title: style.title,
                             detail: store.interactive.isOn ? store.interactiveStatus : "Off") {
                ZStack {
                    PreviewBackdrop()
                    CompanionPreview(style: style, variant: store.interactive.variant,
                                     energy: store.interactive.strength, size: store.interactive.size, animates: true,
                                     plays: !reducesMotion)
                }
                .overlay(alignment: .bottomTrailing) {
                    if !reducesMotion {
                        Text("Click, drag or throw")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(7)
                            .allowsHitTesting(false)
                    }
                }
            }
            TurnOnButton(store: store)
            InteractiveSliders(store: store)
            CompanionOptions(store: store)
            Text(style.hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Choose a companion to see it here.").foregroundStyle(.secondary)
        }
    }
}

private struct TurnOnButton: View {
    let store: GalleryStore

    var body: some View {
        let isOn = store.interactive.isOn
        Button {
            store.setInteractive { $0.isOn = !isOn }
        } label: {
            Text(isOn ? "Turn Off" : "Turn On").frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .prominent(!isOn)
    }
}

private extension View {
    @ViewBuilder func prominent(_ isProminent: Bool) -> some View {
        if isProminent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
    }
}

private struct EffectInspector: View {
    let store: GalleryStore
    let effect: EffectChoice

    var body: some View {
        InspectorHeading(title: effect.title, detail: effect.explanation) {
            ZStack {
                PreviewBackdrop()
                EffectPreview(effect: effect, animates: true)
            }
        }
        switch effect {
        case .ripple, .bloom, .sparks:
            if store.interactive.style == effect.style {
                TurnOnButton(store: store)
                InteractiveSliders(store: store)
            } else {
                Button("Use \(effect.title)") {
                    store.setInteractive { if let style = effect.style { $0.style = style } }
                }
            }
        case .windows:
            Toggle(isOn: Binding(get: { store.windowAwareness.isOn },
                                 set: { on in store.setWindowAwareness { $0.isOn = on } })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("React to windows")
                    Text(store.windowAwareness.isOn ? store.windowAwarenessStatus : "Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            WindowAwareControls(store: store).disabled(!store.windowAwareness.isOn)
        case .evening:
            EveningControls(store: store)
        }
    }
}
