import SwiftUI
import WallpaperCore

/// Evening lighting (#11): what happens at each time tonight, and how strong it is. Shown in the
/// menu bar popover and the gallery's inspector, whose headings hold its switch.
struct EveningControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.evening.steps, id: \.title) { StepRow(store: store, step: $0) }
            }
            strength
        }
        // Off, the schedule still shows what turning it on would do.
        .disabled(!store.evening.isOn)
        .onChange(of: store.evening.isOn) { if !store.evening.isOn { store.previewsBedtime = false } }
    }

    @State private var picksCustom = false

    /// Gentle, Medium, Strong or Custom; Custom shows the two values. Then the preview switch.
    private var strength: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Strength", selection: Binding(
                get: { picksCustom ? nil : store.evening.strength },
                set: { choice in
                    picksCustom = choice == nil
                    if let choice { store.setEvening { $0.strength = choice } }
                })) {
                ForEach(EveningLighting.Strength.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                Text("Custom").tag(EveningLighting.Strength?.none)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .help("How warm and how dark it gets at bedtime")

            if picksCustom || store.evening.strength == nil {
                slider("Warmth", \.warmth, in: 0...1)
                slider("Darkness", \.dimming, in: 0...0.6)
            }

            SwitchRow(title: "Preview the bedtime look",
                      isOn: Binding(get: { store.previewsBedtime }, set: { store.previewsBedtime = $0 }))
            .help("Shows on your desktop what bedtime will look like, until you turn it off")
        }
        .onDisappear { store.previewsBedtime = false }
    }

    private func slider(_ title: String, _ key: WritableKeyPath<EveningLighting, Double>,
                        in range: ClosedRange<Double>) -> some View {
        SliderRow(title: title, value: Binding(
            get: { store.evening[keyPath: key] },
            set: { value in store.setEvening { $0[keyPath: key] = (value * 100).rounded() / 100 } }), range: range)
    }
}

/// One time of the evening: when, and what happens then. Times a person sets open a menu.
private struct StepRow: View {
    let store: GalleryStore
    let step: EveningLighting.Step

    private var isNow: Bool { store.clock.phase == step.phase }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            time.frame(width: 62, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(step.title).fontWeight(.medium)
                    if isNow {
                        Text("Now")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .background(Color.accentColor.opacity(0.2), in: Capsule())
                    }
                }
                Text(step.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var time: some View {
        let text = EveningLighting.clockText(step.minute)
        if let setting = step.setting {
            Menu(text) {
                ForEach(store.evening.choices(for: setting), id: \.self) { minute in
                    Button(EveningLighting.clockText(minute)) { store.setEvening { $0[setting] = minute } }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .monospacedDigit()
            .help("Change the \(step.title.lowercased()) time")
        } else {
            Text(text)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.leading, 1)
                .help("An hour before bedtime")
        }
    }
}
