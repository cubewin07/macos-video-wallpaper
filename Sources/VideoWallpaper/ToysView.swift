import SwiftUI
import WallpaperCore

/// Which toys are out, and how they fall. Shared by the popover and the inspector.
struct ToyControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(DeskToy.Kind.allCases, id: \.self) { kind in
                SwitchRow(title: kind.title, detail: kind.summary, isOn: Binding(
                    get: { store.toys.kinds.contains(kind) },
                    set: { out in store.setToys { $0.set(kind, out: out) } }))
            }
            VStack(alignment: .leading, spacing: 8) {
                row("Gravity", \.gravity, in: 0.1...1.5) { $0 < 0.3 ? "Moon" : "\(Int(($0 * 100).rounded()))%" }
                row("Size", \.scale, in: 0.6...1.8) { String(format: "%.2fx", $0) }
            }
            .padding(.top, 4)
            .disabled(!store.toys.isOn)
        }
    }

    private func row(_ title: String, _ key: WritableKeyPath<DeskToys, Double>, in range: ClosedRange<Double>,
                     text: @escaping (Double) -> String) -> some View {
        SliderRow(title: title, value: Binding(
            get: { store.toys[keyPath: key] },
            set: { new in store.previewToys { $0[keyPath: key] = new } }),
            range: range, text: text, commit: store.commitToys)
    }
}

extension DeskToy.Kind {
    var summary: String {
        switch self {
        case .beachBall: "Light and bouncy; spin bends its flight"
        case .yarn: "Heavy; rolls with its end trailing"
        case .balloon: "Drifts on its string; click to pop it"
        }
    }
}
