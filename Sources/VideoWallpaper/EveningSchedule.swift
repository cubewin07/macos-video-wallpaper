import SwiftUI
import WallpaperCore

/// The times and strengths of evening lighting (#11), with a live preview of the bedtime look.
struct EveningSchedule: View {
    @Bindable var store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Evening Lighting").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                time("Warmer from", \.evening, help: "Warmth fades in over 90 minutes")
                time("Bedtime", \.bedtime, help: "Dimming fades in over the hour before")
                time("Wake up", \.wake, help: "Back to normal 30 minutes later")
                GridRow {
                    Text("Warmth")
                    Slider(value: binding(\.warmth), in: 0...1)
                }
                GridRow {
                    Text("Dimming")
                    Slider(value: binding(\.dimming), in: 0...0.6)
                }
            }
            Toggle("Preview the bedtime look", isOn: $store.previewsBedtime)
                .toggleStyle(.checkbox)
            Text("From bedtime until you wake, scenes with a night version play it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 280)
        .onDisappear { store.previewsBedtime = false }
    }

    private func binding(_ key: WritableKeyPath<EveningLighting, Double>) -> Binding<Double> {
        Binding(get: { store.evening[keyPath: key] }, set: { value in store.setEvening { $0[keyPath: key] = value } })
    }

    private func time(_ title: String, _ key: WritableKeyPath<EveningLighting, Int>, help: String) -> some View {
        let date = Binding<Date>(
            get: {
                let minutes = store.evening[keyPath: key]
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                store.setEvening { $0[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) }
            })
        return GridRow {
            Text(title)
            DatePicker(title, selection: date, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.field)
                .help(help)
        }
    }
}
