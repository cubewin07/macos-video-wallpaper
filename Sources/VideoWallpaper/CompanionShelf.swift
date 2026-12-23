import SwiftUI
import WallpaperCore

/// The five companions, each shown as it looks. Clicking one opens it in the inspector, whose
/// switch puts it on the desktop.
struct CompanionShelf: View {
    let store: GalleryStore
    @Binding var selection: InteractiveWallpaper.Style

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 14)], spacing: 14) {
                ForEach(InteractiveWallpaper.Style.allCases.filter(\.isCompanion), id: \.self) { style in
                    CompanionCard(store: store, style: style, isSelected: selection == style) { selection = style }
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 3)
        }
    }
}

private struct CompanionCard: View {
    let store: GalleryStore
    let style: InteractiveWallpaper.Style
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        ShelfCard(title: style.title, detail: style.summary, isOn: store.isUsing(style), isSelected: isSelected,
                  select: select, use: { store.use(style) }) {
            ZStack {
                PreviewBackdrop()
                CompanionPreview(style: style, variant: store.interactive.style == style ? store.interactive.variant : nil,
                                 animates: isHovered)
            }
        }
        .onHover { isHovered = $0 }
    }

}

extension InteractiveWallpaper.Style {
    /// What it is like, in a few words.
    var summary: String {
        switch self {
        case .fox: "Runs, naps and chases fireflies"
        case .koi: "Three fish that school and feed"
        case .jellyfish: "Slow drifters that glow"
        case .butterflies: "Perch on flowers and windows"
        case .dragon: "Sweeps the sky after pearls"
        case .ripple: "A ring of water where you click"
        case .bloom: "A soft pulse of light"
        case .sparks: "A burst of bright particles"
        }
    }
}

/// Night sky behind a preview, so pale creatures show in light mode too.
struct PreviewBackdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.09, green: 0.11, blue: 0.20), Color(red: 0.03, green: 0.04, blue: 0.09)],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// What the Effects shelf can select.
enum EffectChoice: String, CaseIterable {
    case ripple, bloom, sparks, toys, weather, windows, evening

    /// The click effect it stands for, if it is one.
    var style: InteractiveWallpaper.Style? {
        switch self {
        case .ripple: .ripple
        case .bloom: .bloom
        case .sparks: .sparks
        case .toys, .weather, .windows, .evening: nil
        }
    }

    var title: String {
        switch self {
        case .ripple: "Ripple"
        case .bloom: "Bloom"
        case .sparks: "Sparks"
        case .toys: "Toys"
        case .weather: "Weather"
        case .windows: "Window focus"
        case .evening: "Evening lighting"
        }
    }

    var explanation: String {
        switch self {
        case .ripple, .bloom, .sparks: style?.summary ?? ""
        case .toys: "A ball, yarn and a balloon to throw"
        case .weather: "Snow, rain or falling leaves"
        case .windows: "Blurs and dims around your window"
        case .evening: "Warms and dims toward bedtime"
        }
    }
}

/// Click effects, what lies about on the desktop, and the two things that change the video itself.
struct EffectShelf: View {
    let store: GalleryStore
    @Binding var effect: EffectChoice

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                GroupHeading("Where you click the desktop, one at a time")
                grid(EffectChoice.allCases.filter { $0.style != nil })
                GroupHeading("Loose on the desktop, with or without a companion").padding(.top, 10)
                grid([.toys, .weather])
                GroupHeading("On the videos themselves").padding(.top, 10)
                grid([.windows, .evening])
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 3)
        }
    }

    private func grid(_ choices: [EffectChoice]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 14)], spacing: 14) {
            ForEach(choices, id: \.self) { choice in
                EffectCard(choice: choice, weather: store.weather.kind, isOn: store.isOn(choice), isSelected: effect == choice,
                           select: { effect = choice }, use: { store.set(choice, on: true) })
            }
        }
    }
}

extension GalleryStore {
    func isOn(_ choice: EffectChoice) -> Bool {
        switch choice {
        case .ripple, .bloom, .sparks: choice.style.map(isUsing) ?? false
        case .toys: toys.isOn
        case .weather: weather.isOn
        case .windows: windowAwareness.isOn
        case .evening: evening.isOn
        }
    }

    func set(_ choice: EffectChoice, on: Bool) {
        switch choice {
        case .ripple, .bloom, .sparks: if let style = choice.style { use(style, on: on) }
        case .toys: switchToys(on: on)
        case .weather: setWeather { $0.isOn = on }
        case .windows: setWindowAwareness { $0.isOn = on }
        case .evening: setEvening { $0.isOn = on }
        }
    }
}

private struct EffectCard: View {
    let choice: EffectChoice
    let weather: DeskWeather.Kind
    let isOn: Bool
    let isSelected: Bool
    let select: () -> Void
    let use: () -> Void
    @State private var isHovered = false

    var body: some View {
        ShelfCard(title: choice.title, detail: choice.explanation, isOn: isOn, isSelected: isSelected,
                  select: select, use: use) {
            ZStack {
                PreviewBackdrop()
                EffectPreview(effect: choice, animates: isHovered, weather: weather)
            }
        }
        .onHover { isHovered = $0 }
    }
}

/// A picture with a name and a line under it, ringed when selected and marked while it is on.
/// Double-click turns it on.
private struct ShelfCard<Preview: View>: View {
    let title: String
    let detail: String
    let isOn: Bool
    let isSelected: Bool
    let select: () -> Void
    let use: () -> Void
    @ViewBuilder let preview: Preview

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay { preview }
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(alignment: .topTrailing) {
                        if isOn {
                            Label("On", systemImage: "checkmark")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.accentColor, in: Capsule())
                                .padding(6)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.12)))
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                        .opacity(isSelected ? 1 : 0))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).lineLimit(1)
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(.horizontal, 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded(use))
        .accessibilityLabel("\(title), \(isOn ? "on" : "off"), \(detail)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
