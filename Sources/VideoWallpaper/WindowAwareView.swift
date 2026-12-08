import SwiftUI
import WallpaperCore

/// Inline style, presets and tuning sliders for window-aware wallpaper (#12).
struct WindowAwareControls: View {
    @Bindable var store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("Style") {
                Picker("", selection: Binding(
                    get: { store.windowAwareness.style },
                    set: { style in store.setWindowAwareness { $0.style = style } }
                )) {
                    Text("Backdrop").tag(WindowAwareness.Style.backdrop)
                    Text("Halo").tag(WindowAwareness.Style.halo)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            row("Strength") {
                Picker("", selection: Binding(
                    get: { store.windowAwareness.preset },
                    set: { preset in store.setWindowAwareness { $0.apply(preset) } }
                )) {
                    Text("Subtle").tag(WindowAwareness.Preset.subtle)
                    Text("Balanced").tag(WindowAwareness.Preset.balanced)
                    Text("Dramatic").tag(WindowAwareness.Preset.dramatic)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            slider("Blur", \.blur, in: 0...24)
            slider("Dimming", \.dimming, in: 0...0.85)
            if store.windowAwareness.style == .backdrop {
                slider("Focus glow", \.glow, in: 0...0.8)
            }
            slider("Reveal", \.reveal, in: 0...1)

            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 4)
        .padding(.top, 2)
    }

    private var caption: String {
        switch store.windowAwareness.style {
        case .backdrop:
            "Blurs and dims the surrounding desktop with a soft glow framing the active window. Auto-off on battery or heat."
        case .halo:
            "Keeps the outer desktop crisp and casts a wide blur and dim halo behind the active window. Auto-off on battery or heat."
        }
    }

    private func slider(_ title: String, _ key: WritableKeyPath<WindowAwareness, Double>,
                        in range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.caption).frame(width: 64, alignment: .leading)
            Slider(value: liveBinding(key), in: range) { editing in
                if !editing { store.commitWindowAwareness() }
            }
            .controlSize(.mini)
            Text("\(Int((store.windowAwareness[keyPath: key] / range.upperBound * 100).rounded()))%")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
    }

    private func liveBinding(_ key: WritableKeyPath<WindowAwareness, Double>) -> Binding<Double> {
        Binding(
            get: { store.windowAwareness[keyPath: key] },
            set: { value in store.previewWindowAwareness { $0[keyPath: key] = value } }
        )
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.caption).frame(width: 64, alignment: .leading)
            control()
        }
    }
}
