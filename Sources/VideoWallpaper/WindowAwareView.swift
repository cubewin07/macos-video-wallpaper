import SwiftUI
import WallpaperCore

/// Blur, dimming and uncover reveal strengths for window-aware wallpaper (#12).
struct WindowAwarePopover: View {
    @Bindable var store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Window-Aware Wallpaper").font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                row("Blur") { Slider(value: binding(\.blur), in: 0...14) }
                row("Dimming") { Slider(value: binding(\.dimming), in: 0...0.6) }
                row("Uncover reveal") { Slider(value: binding(\.reveal), in: 0...1) }
            }
            Text("Blurs and dims behind the active window, and subtly reveals uncovered desktop. Turns off automatically on battery power or when your Mac is hot.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 280)
    }

    private func binding(_ key: WritableKeyPath<WindowAwareness, Double>) -> Binding<Double> {
        Binding(
            get: { store.windowAwareness[keyPath: key] },
            set: { value in store.setWindowAwareness { $0[keyPath: key] = value } }
        )
    }

    /// A fixed-width label, then the slider in the rest of the row.
    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 92, alignment: .leading)
            control()
        }
    }
}
