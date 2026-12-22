import SwiftUI
import WallpaperCore

/// Which companion or click effect, and its tuning (#17).
struct InteractiveControls: View {
    private static let styles = InteractiveWallpaper.Style.allCases.filter(\.isCompanion)
        + InteractiveWallpaper.Style.allCases.filter { !$0.isCompanion }
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 8) {
                ForEach(Self.styles, id: \.self) {
                    choice($0)
                }
            }
            Group {
                InteractiveSliders(store: store)
                if store.interactive.style.isCompanion { CompanionOptions(store: store) }
            }
            .disabled(!store.interactive.isOn)
            Text(store.interactive.style.hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choice(_ style: InteractiveWallpaper.Style) -> some View {
        let selected = store.interactive.style == style
        // Choosing one also turns it on, so a picture never seems to do nothing.
        return Button { store.use(style) } label: {
            VStack(spacing: 3) {
                ZStack {
                    PreviewBackdrop()
                    if style.isCompanion {
                        CompanionPreview(style: style, variant: selected ? store.interactive.variant : nil,
                                         isPortrait: true)
                    } else if let effect = EffectChoice.allCases.first(where: { $0.style == style }) {
                        EffectPreview(effect: effect)
                    }
                }
                .frame(height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .padding(2)
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(store.interactive.isOn ? Color.accentColor : .secondary, lineWidth: 2)
                    .opacity(selected ? 1 : 0))
                Text(style.title)
                    .font(.caption)
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension InteractiveWallpaper.Style {
    /// What clicking does.
    var hint: String {
        switch self {
        case .fox: "Click empty space to drop a firefly to chase. Click the fox to pet it, twice for a flip."
        case .koi: "Click empty space to drop a treat. Click a koi and it splashes away."
        case .jellyfish: "Click empty space to release plankton. Tap a jellyfish and it pulses away."
        case .butterflies: "Click empty space to grow a flower. Tap a butterfly to scatter shimmer."
        case .dragon: "Click empty space to call up a pearl. Tap the dragon for a burst of starlight."
        case .ripple, .bloom, .sparks: "Appears where you click on the empty desktop."
        }
    }
}

/// Energy and scale for a companion, strength and radius for a click effect.
struct InteractiveSliders: View {
    let store: GalleryStore

    var body: some View {
        let isCompanion = store.interactive.style.isCompanion
        VStack(alignment: .leading, spacing: 8) {
            row(isCompanion ? "Energy" : "Strength", \.strength, in: isCompanion ? 0.4...1.5 : 0.2...1.5) {
                "\(Int(($0 * 100).rounded()))%"
            }
            row(isCompanion ? "Scale" : "Radius", \.size, in: 140...600) {
                isCompanion ? String(format: "%.2fx", FoxCompanion.scaleFactor(for: $0)) : "\(Int($0.rounded())) pt"
            }
        }
    }

    private func row(_ title: String, _ key: WritableKeyPath<InteractiveWallpaper, Double>,
                     in range: ClosedRange<Double>, text: @escaping (Double) -> String) -> some View {
        SliderRow(title: title, value: Binding(
            get: { min(range.upperBound, max(range.lowerBound, store.interactive[keyPath: key])) },
            set: { new in store.previewInteractive { $0[keyPath: key] = new } }),
            range: range, text: text, commit: store.commitInteractive)
    }
}

/// The coat or colours of a companion, and what it may do on the desktop.
struct CompanionOptions: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(store.interactive.style == .fox ? "Coat" : "Colours", selection: Binding(
                get: { store.interactive.variant },
                set: { choice in store.setInteractive { $0.variant = choice } })) {
                Text("Differs by monitor").tag(Int?.none)
                ForEach(Array(store.interactive.style.variantNames.enumerated()), id: \.offset) {
                    Text($0.element).tag(Int?.some($0.offset))
                }
            }
            .controlSize(.small)
            toggle("Play with the pointer", \.followsCursor,
                   help: "Drag and throw companions; they notice the pointer over bare desktop")
            toggle("Windows are solid", \.usesWindows, help: "They stand on, perch on and steer around windows")
            toggle("Roam between monitors", \.roams, help: "They cross where monitors touch")
        }
    }

    private func toggle(_ title: String, _ key: WritableKeyPath<InteractiveWallpaper, Bool>, help: String) -> some View {
        SwitchRow(title: title, isOn: Binding(get: { store.interactive[keyPath: key] },
                                              set: { on in store.setInteractive { $0[keyPath: key] = on } }))
        .help(help)
    }
}
