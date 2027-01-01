import SwiftUI
import WallpaperCore

/// What falls, how much and which way it blows. Shared by the popover and the inspector.
struct WeatherControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Weather", selection: Binding(
                get: { store.weather.kind }, set: { kind in store.setWeather { $0.kind = kind } })) {
                ForEach(DeskWeather.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            VStack(alignment: .leading, spacing: 8) {
                row("Amount", \.amount, in: 0.1...1) { "\(Int(($0 * 100).rounded()))%" }
                row("Wind", \.wind, in: -1...1, text: Self.windText)
            }
            .disabled(!store.weather.isOn)
            Text(store.weather.kind.hint).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Which way it blows, and how hard.
    static func windText(_ wind: Double) -> String {
        let percent = Int((abs(wind) * 100).rounded())
        return percent < 4 ? "Still" : wind > 0 ? "\(percent)% →" : "← \(percent)%"
    }

    private func row(_ title: String, _ key: WritableKeyPath<DeskWeather, Double>, in range: ClosedRange<Double>,
                     text: @escaping (Double) -> String) -> some View {
        SliderRow(title: title, value: Binding(
            get: { store.weather[keyPath: key] },
            set: { new in store.previewWeather { $0[keyPath: key] = new } }),
            range: range, text: text, commit: store.commitWeather)
    }
}

extension DeskWeather.Kind {
    var hint: String {
        switch self {
        case .snow: "Snow piles up on your windows. Move a window to shake it off, or brush it away with the pointer."
        case .rain: "Rain splashes on your windows and the Dock, and rings on the koi pond."
        case .leaves: "Leaves settle on your windows. Rush past with the pointer or click to blow them up again."
        }
    }
}
