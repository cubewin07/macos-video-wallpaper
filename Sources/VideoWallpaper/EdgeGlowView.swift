import SwiftUI
import WallpaperCore

/// Edge glow (#15): what each color means, how thick the line is and where it shows.
struct EdgeGlowControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 10) {
                row(.running, "Working", "A coding agent or CI is running")
                row(.attention, "Needs you", "A coding agent waits for your answer")
                row(.failed, "Failed", "A test, a build or CI failed")
            }
            VStack(alignment: .leading, spacing: 10) {
                SliderRow(title: "Thickness", value: Binding(
                    get: { store.edgeGlow.thickness },
                    set: { value in store.previewEdgeGlow { $0.thickness = value.rounded() } }),
                    range: EdgeGlow.thicknessRange, text: { "\(Int($0)) pt" }, commit: store.commitEdgeGlow)
                if store.displays.count > 1 {
                    SwitchRow(title: "Only on the monitor in use", isOn: Binding(
                        get: { store.edgeGlow.activeDisplayOnly },
                        set: { on in store.setEdgeGlow { $0.activeDisplayOnly = on } }))
                }
            }
            .disabled(!store.edgeGlow.isOn)
            Text("Needs Pulse and its hooks. A focus session (pulse focus start 50m) turns the glow off until it ends.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear { store.endGlowPreview() }
    }

    private func row(_ status: EdgeGlow.Status, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Capsule().fill(Color(cgColor: status.colors.bright)).frame(width: 4, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Show") { store.showGlowPreview(status) }
                .controlSize(.small)
                .help("Shows it on your screen for a few seconds")
                .accessibilityLabel("Show \(title)")
        }
    }
}
