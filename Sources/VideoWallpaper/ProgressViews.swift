import SwiftUI
import WallpaperCore

/// Steps as dots on a line: done ones checked, the current one pulsing (or filling while
/// converting), the rest waiting. Used in the gallery's bottom bar and the menu bar popover.
struct StepTracker: View {
    let steps: GalleryStore.StepProgress
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 6) {
                Text(steps.title).lineLimit(1).truncationMode(.middle)
                if let done = steps.done {
                    Text("\(Int(done * 100))%")
                        .monospacedDigit()
                        .contentTransition(.numericText(value: done))
                        .animation(.snappy, value: Int(done * 100))
                        .foregroundStyle(Color.accentColor)
                }
                if let left = steps.secondsLeft {
                    Text("· " + TimeLeft.text(left))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: left)
                        .lineLimit(1)
                }
            }
            HStack(spacing: 0) {
                ForEach(Array(steps.names.enumerated()), id: \.offset) { index, name in
                    // The line after the current dot fills as the step goes, so a long step moves along.
                    if index > 0 { line(fill: index < steps.step ? 1 : index == steps.step ? steps.done ?? 0 : 0) }
                    dot(index + 1, name)
                }
            }
            .animation(.smooth, value: steps.step)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(steps.step) of \(steps.total), \(steps.title)")
        .accessibilityValue(steps.done.map { "\(Int($0 * 100)) percent" } ?? "")
    }

    private func dot(_ number: Int, _ name: String) -> some View {
        VStack(spacing: 2) {
            ZStack {
                if number < steps.step {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                        .transition(.scale.combined(with: .opacity))
                } else if number == steps.step {
                    if let done = steps.done {
                        Circle().stroke(.quaternary, lineWidth: 2.5)
                        Circle().trim(from: 0, to: done)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.4), value: done)
                    } else {
                        Image(systemName: "circle.dotted.circle.fill")
                            .foregroundStyle(Color.accentColor)
                            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                    }
                } else {
                    Image(systemName: "circle").foregroundStyle(.tertiary)
                }
            }
            .frame(width: 14, height: 14)
            if !compact {
                Text(name)
                    .font(.caption2)
                    .foregroundStyle(number == steps.step ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .fixedSize()
            }
        }
        .frame(minWidth: compact ? 14 : 34)
    }

    private func line(fill: Double) -> some View {
        let width: CGFloat = compact ? 18 : 22
        return Capsule()
            .fill(.quaternary)
            .overlay(alignment: .leading) {
                Capsule().fill(Color.accentColor).frame(width: width * fill)
                    .animation(.linear(duration: 0.4), value: fill)
            }
            .frame(width: width, height: 2)
            .padding(.bottom, compact ? 0 : 14)
    }
}

/// Over the card of the video being set: a ring (filling while converting, spinning
/// otherwise), the step, and a check when it is done.
struct CardProgressOverlay: View {
    let steps: GalleryStore.StepProgress?
    let finished: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(finished ? 0.35 : 0.55))
            if finished {
                VStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white, .green)
                    Text("On the lock screen").font(.caption.weight(.semibold))
                }
                .transition(.scale.combined(with: .opacity))
            } else if let steps {
                VStack(spacing: 6) {
                    ring(steps.done)
                    Text(steps.names[min(steps.step, steps.names.count) - 1] + " · \(steps.step)/\(steps.total)")
                        .font(.caption2.weight(.semibold))
                    if let left = steps.secondsLeft {
                        Text(TimeLeft.text(left))
                            .font(.caption2)
                            .monospacedDigit()
                            .opacity(0.8)
                            .contentTransition(.numericText(countsDown: true))
                            .animation(.snappy, value: left)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .animation(.smooth, value: finished)
        .allowsHitTesting(false)
    }

    private func ring(_ done: Double?) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 4)
            if let done {
                Circle().trim(from: 0, to: done)
                    .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.4), value: done)
                Text("\(Int(done * 100))%")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: done))
                    .animation(.snappy, value: Int(done * 100))
            } else {
                TimelineView(.animation(paused: reduceMotion)) { context in
                    Circle().trim(from: 0, to: 0.28)
                        .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(context.date.timeIntervalSinceReferenceDate * 300))
                }
            }
        }
        .frame(width: 40, height: 40)
    }
}
