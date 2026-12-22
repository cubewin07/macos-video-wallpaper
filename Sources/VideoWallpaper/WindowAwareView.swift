import SwiftUI
import WallpaperCore

/// Style, presets and tuning sliders for window-aware wallpaper (#12). Its switch is in the
/// heading above; while that is off, these show what it would do but cannot be changed.
struct WindowAwareControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Style", selection: Binding(
                get: { store.windowAwareness.style },
                set: { style in store.setWindowAwareness { $0.style = style } })) {
                Text("Backdrop").tag(WindowAwareness.Style.backdrop)
                Text("Halo").tag(WindowAwareness.Style.halo)
            }
            Picker("Strength", selection: Binding(
                get: { store.windowAwareness.preset },
                set: { preset in store.setWindowAwareness { $0.apply(preset) } })) {
                Text("Subtle").tag(WindowAwareness.Preset.subtle)
                Text("Balanced").tag(WindowAwareness.Preset.balanced)
                Text("Dramatic").tag(WindowAwareness.Preset.dramatic)
            }

            VStack(spacing: 8) {
                slider("Blur", \.blur, in: 0...24)
                slider("Dimming", \.dimming, in: 0...0.85)
                if store.windowAwareness.style == .backdrop {
                    slider("Focus glow", \.glow, in: 0...0.8)
                }
                slider("Reveal", \.reveal, in: 0...1,
                       help: "How much the desktop zooms and brightens where a window has just moved away")
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .disabled(!store.windowAwareness.isOn)
    }

    private func slider(_ title: String, _ key: WritableKeyPath<WindowAwareness, Double>,
                        in range: ClosedRange<Double>, help: String = "") -> some View {
        SliderRow(title: title, value: Binding(
            get: { store.windowAwareness[keyPath: key] },
            set: { value in store.previewWindowAwareness { $0[keyPath: key] = value } }),
            range: range, help: help, commit: store.commitWindowAwareness)
    }
}

extension WindowAwareness.Style {
    var explanation: String {
        switch self {
        case .backdrop: "Blurs and dims the desktop, with a soft glow around the active window. Off on battery or heat."
        case .halo: "Keeps the desktop sharp, with a soft blur just behind the active window. Off on battery or heat."
        }
    }
}
