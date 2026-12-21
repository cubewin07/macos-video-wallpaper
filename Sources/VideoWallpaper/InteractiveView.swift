import SwiftUI
import WallpaperCore

/// Inline style and tuning controls for interactive bare-desktop effects & companions (#17).
struct InteractiveControls: View {
    @Bindable var store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Effects").font(.caption).frame(width: 64, alignment: .leading)
                HStack(spacing: 4) {
                    styleButton("Ripple", style: .ripple)
                    styleButton("Bloom", style: .bloom)
                    styleButton("Sparks", style: .sparks)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Text("Companion").font(.caption).frame(width: 64, alignment: .leading).padding(.top, 5)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                    styleButton("Spirit Fox", icon: "pawprint.fill", style: .fox)
                    styleButton("Koi Pond", icon: "fish.fill", style: .koi)
                    styleButton("Jellyfish", icon: "drop.fill", style: .jellyfish)
                    styleButton("Butterflies", icon: "leaf.fill", style: .butterflies)
                    styleButton("Sky Dragon", icon: "sparkles", style: .dragon)
                }
            }

            if store.interactive.style.isCompanion {
                HStack(spacing: 8) {
                    Text("Energy").font(.caption).frame(width: 64, alignment: .leading)
                    Slider(value: liveBinding(\.strength, in: 0.4...1.5), in: 0.4...1.5) { editing in
                        if !editing { store.commitInteractive() }
                    }
                    .controlSize(.mini)
                    Text("\(Int((min(1.5, max(0.4, store.interactive.strength)) * 100).rounded()))%")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                HStack(spacing: 8) {
                    Text("Scale").font(.caption).frame(width: 64, alignment: .leading)
                    Slider(value: liveBinding(\.size, in: 140...600), in: 140...600) { editing in
                        if !editing { store.commitInteractive() }
                    }
                    .controlSize(.mini)
                    Text(String(format: "%.2fx", FoxCompanion.scaleFactor(for: store.interactive.size)))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                CompanionOptions(store: store)
            } else {
                HStack(spacing: 8) {
                    Text("Strength").font(.caption).frame(width: 64, alignment: .leading)
                    Slider(value: liveBinding(\.strength, in: 0.2...1.5), in: 0.2...1.5) { editing in
                        if !editing { store.commitInteractive() }
                    }
                    .controlSize(.mini)
                    Text("\(Int((store.interactive.strength * 100).rounded()))%")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                HStack(spacing: 8) {
                    Text("Radius").font(.caption).frame(width: 64, alignment: .leading)
                    Slider(value: liveBinding(\.size, in: 140...600), in: 140...600) { editing in
                        if !editing { store.commitInteractive() }
                    }
                    .controlSize(.mini)
                    Text("\(Int(store.interactive.size.rounded())) pt")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }

            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 4)
        .padding(.top, 2)
    }

    private var caption: String {
        switch store.interactive.style {
        case .fox:
            "Click desktop to drop a firefly for the fox to chase, click the fox to pet it, or double-click to make it flip. Auto-off on battery or heat."
        case .koi:
            "Click desktop to drop treats for the koi school to chase, or click a koi to make it splash. Auto-off on battery or heat."
        case .jellyfish:
            "Click desktop to release glowing plankton, or tap a jellyfish to make it pulse and recoil. Each monitor shows distinct species and currents. Auto-off on battery or heat."
        case .butterflies:
            "Click desktop to bloom nectar flowers for butterflies to perch on, or tap a butterfly to scatter shimmer. Each monitor hosts unique species and flight patterns. Auto-off on battery or heat."
        case .dragon:
            "Click desktop to summon a Spirit Pearl for the sky dragon to swoop after, or tap the dragon for a starlight surge. Auto-off on battery or heat."
        case .ripple, .bloom, .sparks:
            "Click anywhere on bare desktop to trigger ripples, light pulses, or sparks. Auto-off on battery or heat."
        }
    }

    private func styleButton(_ title: String, icon: String? = nil, style: InteractiveWallpaper.Style) -> some View {
        let selected = store.interactive.style == style
        return Button {
            store.setInteractive { $0.style = style }
        } label: {
            HStack(spacing: 3) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.caption)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1)
            )
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func liveBinding(_ key: WritableKeyPath<InteractiveWallpaper, Double>,
                             in range: ClosedRange<Double>) -> Binding<Double> {
        Binding(
            get: { min(range.upperBound, max(range.lowerBound, store.interactive[keyPath: key])) },
            set: { value in store.previewInteractive { $0[keyPath: key] = value } }
        )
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
        Toggle(isOn: Binding(get: { store.interactive[keyPath: key] },
                             set: { on in store.setInteractive { $0[keyPath: key] = on } })) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .help(help)
    }
}
