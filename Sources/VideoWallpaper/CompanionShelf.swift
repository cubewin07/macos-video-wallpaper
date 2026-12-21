import SwiftUI
import WallpaperCore

/// The five companions, each shown as it looks. Choosing one puts it on the desktop when they are on.
struct CompanionShelf: View {
    let store: GalleryStore

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 14)], spacing: 14) {
                ForEach(InteractiveWallpaper.Style.allCases.filter(\.isCompanion), id: \.self) {
                    CompanionCard(store: store, style: $0)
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
    @State private var isHovered = false

    private var isSelected: Bool { store.interactive.style == style }

    var body: some View {
        ShelfCard(title: style.title, detail: detail, isSelected: isSelected) {
            store.setInteractive { $0.style = style }
        } preview: {
            ZStack {
                PreviewBackdrop()
                CompanionPreview(style: style, variant: isSelected ? store.interactive.variant : nil,
                                 animates: isHovered)
            }
        }
        .onHover { isHovered = $0 }
    }

    private var detail: String {
        if isSelected { return store.interactive.isOn ? "On your desktop" : "Chosen" }
        return switch style {
        case .fox: "Runs, naps and chases fireflies"
        case .koi: "Three fish that school and feed"
        case .jellyfish: "Slow drifters that glow"
        case .butterflies: "Perch on flowers and windows"
        case .dragon: "Sweeps the sky after pearls"
        case .ripple, .bloom, .sparks: ""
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
    case ripple, bloom, sparks, windows, evening

    /// The click effect it stands for, if it is one.
    var style: InteractiveWallpaper.Style? {
        switch self {
        case .ripple: .ripple
        case .bloom: .bloom
        case .sparks: .sparks
        case .windows, .evening: nil
        }
    }

    var title: String {
        switch self {
        case .ripple: "Ripple"
        case .bloom: "Bloom"
        case .sparks: "Sparks"
        case .windows: "Window focus"
        case .evening: "Evening lighting"
        }
    }

    var icon: String {
        switch self {
        case .ripple: "dot.radiowaves.left.and.right"
        case .bloom: "sun.max"
        case .sparks: "sparkles"
        case .windows: "macwindow.on.rectangle"
        case .evening: "moon.stars"
        }
    }

    var explanation: String {
        switch self {
        case .ripple: "A ring of water where you click"
        case .bloom: "A soft pulse of light"
        case .sparks: "A burst of bright particles"
        case .windows: "Blurs and dims around your window"
        case .evening: "Warms and dims toward bedtime"
        }
    }
}

/// Click effects and the two things that change the video itself.
struct EffectShelf: View {
    let store: GalleryStore
    @Binding var effect: EffectChoice

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 14)], spacing: 14) {
                ForEach(EffectChoice.allCases, id: \.self) { choice in
                    ShelfCard(title: choice.title, detail: isOn(choice) ? "On" : choice.explanation,
                              isSelected: effect == choice) {
                        effect = choice
                        if let style = choice.style { store.setInteractive { $0.style = style } }
                    } preview: {
                        ZStack {
                            PreviewBackdrop()
                            Image(systemName: choice.icon)
                                .font(.system(size: 34, weight: .light))
                                .foregroundStyle(isOn(choice) ? Color.accentColor : .white.opacity(0.7))
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 3)
        }
    }

    private func isOn(_ choice: EffectChoice) -> Bool {
        switch choice {
        case .ripple, .bloom, .sparks: store.interactive.isOn && store.interactive.style == choice.style
        case .windows: store.windowAwareness.isOn
        case .evening: store.evening.isOn
        }
    }
}

/// A picture with a name and a line under it, ringed when selected.
private struct ShelfCard<Preview: View>: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let select: () -> Void
    @ViewBuilder let preview: Preview

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay { preview }
                    .clipShape(RoundedRectangle(cornerRadius: 9))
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
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
