import SwiftUI
import WallpaperCore

/// Inline style and intensity controls for interactive bare-desktop clicks (#17).
struct InteractiveControls: View {
    @Bindable var store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Style").font(.caption).frame(width: 64, alignment: .leading)
                Picker("", selection: Binding(
                    get: { store.interactive.style },
                    set: { style in store.setInteractive { $0.style = style } }
                )) {
                    Text("Ripple").tag(InteractiveWallpaper.Style.ripple)
                    Text("Bloom").tag(InteractiveWallpaper.Style.bloom)
                    Text("Sparks").tag(InteractiveWallpaper.Style.sparks)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Text("Strength").font(.caption).frame(width: 64, alignment: .leading)
                Slider(value: liveBinding(\.strength), in: 0.2...1.5) { editing in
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
                Slider(value: liveBinding(\.size), in: 140...600) { editing in
                    if !editing { store.commitInteractive() }
                }
                .controlSize(.mini)
                Text("\(Int(store.interactive.size.rounded())) pt")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }

            Text("Click anywhere on bare desktop to trigger ripples, light pulses, or sparks. Auto-off on battery or heat.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 4)
        .padding(.top, 2)
    }

    private func liveBinding(_ key: WritableKeyPath<InteractiveWallpaper, Double>) -> Binding<Double> {
        Binding(
            get: { store.interactive[keyPath: key] },
            set: { value in store.previewInteractive { $0[keyPath: key] = value } }
        )
    }
}
