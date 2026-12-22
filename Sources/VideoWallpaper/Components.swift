import SwiftUI

/// Pieces the popover and the gallery share, so both look and read the same.
extension View {
    /// The rounded panel behind a monitor, a tile or a group of rows.
    func card(highlighted: Bool = false, padding: CGFloat = 10) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(highlighted ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Name, slider and value in columns that line up wherever sliders are stacked.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// The value in words; a share of the range's end unless given.
    var text: ((Double) -> String)?
    var help = ""
    /// Called when the drag ends, to save what was only shown until then.
    var commit: () -> Void = {}

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.caption).frame(width: 64, alignment: .leading)
            Slider(value: $value, in: range) { editing in
                if !editing { commit() }
            }
            .controlSize(.mini)
            .accessibilityLabel(title)
            Text(text?(value) ?? "\(Int((value / range.upperBound * 100).rounded()))%")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .help(help)
    }
}

/// Label on the left, switch on the right edge.
struct SwitchRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}

/// A small heading over a group of rows.
struct GroupHeading: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Why something chosen is not happening right now.
struct Notice: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}
