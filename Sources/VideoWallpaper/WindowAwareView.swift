import SwiftUI
import WallpaperCore

/// Style, presets and tuning sliders for window-aware wallpaper (#12).
struct WindowAwarePopover: View {
    @Bindable var store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Window-Aware Wallpaper").font(.headline)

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
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                row("Blur") {
                    Slider(value: liveBinding(\.blur), in: 0...24) { editing in
                        if !editing { store.commitWindowAwareness() }
                    }
                }
                row("Dimming") {
                    Slider(value: liveBinding(\.dimming), in: 0...0.85) { editing in
                        if !editing { store.commitWindowAwareness() }
                    }
                }
                if store.windowAwareness.style == .backdrop {
                    row("Focus glow") {
                        Slider(value: liveBinding(\.glow), in: 0...0.8) { editing in
                            if !editing { store.commitWindowAwareness() }
                        }
                    }
                }
                row("Uncover reveal") {
                    Slider(value: liveBinding(\.reveal), in: 0...1) { editing in
                        if !editing { store.commitWindowAwareness() }
                    }
                }
            }

            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 310)
    }

    private var caption: String {
        switch store.windowAwareness.style {
        case .backdrop:
            "Blurs and dims the surrounding desktop while framing the active window with a soft glow. Clicking the bare desktop brings everything back into focus. Auto-off on battery or heat."
        case .halo:
            "Keeps the outer desktop crisp and casts a wide frosted blur and dim halo behind the active window. Auto-off on battery or heat."
        }
    }

    private func liveBinding(_ key: WritableKeyPath<WindowAwareness, Double>) -> Binding<Double> {
        Binding(
            get: { store.windowAwareness[keyPath: key] },
            set: { value in store.previewWindowAwareness { $0[keyPath: key] = value } }
        )
    }

    /// A fixed-width label, then the control in the rest of the row.
    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 92, alignment: .leading)
            control()
        }
    }
}
