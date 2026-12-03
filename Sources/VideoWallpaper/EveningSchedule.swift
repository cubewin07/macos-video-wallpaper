import SwiftUI
import WallpaperCore

/// Evening lighting (#11): one switch, what happens at each time tonight, and how strong it is.
/// Shown in the menu bar popover and the gallery's settings.
struct EveningControls: View {
    let store: GalleryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { store.evening.isOn }, set: { on in store.setEvening { $0.isOn = on } })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Evening lighting")
                    Text(store.evening.isOn ? store.eveningStatus : "Warms and dims desktop videos toward bedtime")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            if store.evening.isOn {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(store.evening.steps, id: \.title) { StepRow(store: store, step: $0) }
                }
                .padding(.leading, 2)
                strength
            }
        }
    }

    private var strength: some View {
        HStack(spacing: 8) {
            Picker("Strength", selection: Binding(
                get: { store.evening.strength },
                set: { choice in
                    store.setEvening { $0.strength = choice }
                    store.previewBedtimeLook()
                })) {
                ForEach(EveningLighting.Strength.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                if store.evening.strength == nil { Text("Custom").tag(EveningLighting.Strength?.none) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .help("How warm and how dark it gets at bedtime. Choosing one shows it for a few seconds.")
            Button(store.previewsBedtime ? "Showing…" : "Preview") { store.previewBedtimeLook() }
                .controlSize(.small)
                .disabled(store.previewsBedtime)
                .help("Shows the bedtime look on your desktop for a few seconds")
        }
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
