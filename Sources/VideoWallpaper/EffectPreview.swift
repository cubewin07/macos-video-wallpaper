import SwiftUI
import WallpaperCore

/// A small drawing of what an effect does. Still at a telling moment unless it animates.
struct EffectPreview: View {
    let effect: EffectChoice
    var animates = false
    /// For a banner rather than a card.
    var isWide = false
    /// Which weather to show.
    var weather = DeskWeather.Kind.snow
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        if effect == .toys {
            ZStack {
                PreviewBackdrop()
                CompanionPreview(style: nil, toys: DeskToys(isOn: true),
                                 room: isWide ? CGSize(width: 640, height: 190) : nil, animates: animates)
            }
            .accessibilityHidden(true)
        } else if effect == .weather {
            ZStack {
                PreviewBackdrop()
                CompanionPreview(style: nil, weather: DeskWeather(isOn: true, kind: weather, amount: 1),
                                 room: isWide ? CGSize(width: 900, height: 267) : nil, animates: animates)
            }
            .accessibilityHidden(true)
        } else {
            drawing
        }
    }

    private var drawing: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates || reducesMotion)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let moving = animates && !reducesMotion
                switch effect {
                case .ripple, .bloom, .sparks:
                    let phase = moving ? (time / 2.2).truncatingRemainder(dividingBy: 1) : 0.42
                    // Each click lands somewhere else
                    let turn = moving ? floor(time / 2.2) : 0
                    let spot = CGPoint(x: size.width * (0.5 + 0.16 * sin(turn * 2.4)),
                                       y: size.height * (0.5 + 0.14 * sin(turn * 1.7)))
                    click(effect, at: spot, phase: phase, in: &context, size: size)
                case .toys, .weather:
                    break
                case .windows:
                    windows(moving ? 0.5 - 0.5 * cos(time * 1.4) : 1, in: &context, size: size)
                case .evening:
                    evening(moving ? 0.5 - 0.5 * cos(time * 0.9) : 0.7, in: &context, size: size)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func click(_ effect: EffectChoice, at spot: CGPoint, phase: Double, in context: inout GraphicsContext,
                       size: CGSize) {
        let reach = size.height * 0.46
        let grown = 1 - pow(1 - phase, 2)
        let fade = 1 - phase
        switch effect {
        case .ripple:
            for ring in 0..<3 {
                let radius = reach * (grown - Double(ring) * 0.24)
                guard radius > 1 else { continue }
                context.stroke(circle(spot, radius),
                               with: .color(Color(red: 0.62, green: 0.86, blue: 1).opacity(fade * (1 - Double(ring) * 0.28))),
                               lineWidth: max(1, size.height * 0.022))
            }
        case .bloom:
            let glow = Gradient(colors: [Color(red: 0.86, green: 0.92, blue: 1).opacity(fade),
                                          Color(red: 0.6, green: 0.72, blue: 1).opacity(fade * 0.5), .clear])
            context.fill(circle(spot, reach * (0.5 + 0.6 * grown)),
                         with: .radialGradient(glow, center: spot, startRadius: 0, endRadius: reach * (0.5 + 0.6 * grown)))
        default:
            let colors = [Color(red: 1, green: 0.82, blue: 0.5), Color(red: 1, green: 0.7, blue: 0.82),
                          Color(red: 0.58, green: 0.9, blue: 1)]
            for spark in 0..<14 {
                let angle = Double(spark) * 2.4
                let distance = reach * grown * (0.35 + 0.65 * (Double(spark) * 0.618).truncatingRemainder(dividingBy: 1))
                let point = CGPoint(x: spot.x + cos(angle) * distance, y: spot.y + sin(angle) * distance)
                context.fill(circle(point, size.height * 0.022 * (0.6 + fade)),
                             with: .color(colors[spark % 3].opacity(fade * 1.3)))
            }
        }
    }

    /// A window in front of a scene that dims around it.
    private func windows(_ amount: Double, in context: inout GraphicsContext, size: CGSize) {
        let all = Path(CGRect(origin: .zero, size: size))
        context.fill(all, with: .linearGradient(
            Gradient(colors: [Color(red: 0.25, green: 0.5, blue: 0.75), Color(red: 0.55, green: 0.35, blue: 0.6)]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        context.fill(all, with: .color(.black.opacity(0.6 * amount)))
        let frame = CGRect(x: size.width * 0.27, y: size.height * 0.24, width: size.width * 0.46, height: size.height * 0.5)
        let window = Path(roundedRect: frame, cornerRadius: size.height * 0.04)
        var glowing = context
        glowing.addFilter(.shadow(color: .white.opacity(0.7 * amount), radius: size.height * 0.09))
        glowing.fill(window, with: .color(Color(white: 0.92)))
        let dot = size.height * 0.018
        for index in 0..<3 {
            let center = CGPoint(x: frame.minX + dot * (3 + CGFloat(index) * 3.4), y: frame.minY + dot * 3)
            context.fill(circle(center, dot), with: .color([Color.red, .yellow, .green][index].opacity(0.8)))
        }
    }

    /// Hills under a sky that warms and darkens as the evening goes on.
    private func evening(_ amount: Double, in context: inout GraphicsContext, size: CGSize) {
        func mix(_ day: (Double, Double, Double), _ night: (Double, Double, Double)) -> Color {
            Color(red: day.0 + (night.0 - day.0) * amount, green: day.1 + (night.1 - day.1) * amount,
                  blue: day.2 + (night.2 - day.2) * amount)
        }
        let sky = Gradient(colors: [mix((0.35, 0.62, 0.9), (0.16, 0.10, 0.20)), mix((0.75, 0.88, 0.95), (0.72, 0.34, 0.16))])
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.85)))
        context.fill(circle(CGPoint(x: size.width * 0.68, y: size.height * (0.24 + 0.36 * amount)), size.height * 0.09),
                     with: .color(mix((1, 0.97, 0.85), (1, 0.72, 0.4))))
        for (height, shade) in [(0.62, 1.0), (0.76, 0.6)] {
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: size.height))
            for step in 0...24 {
                let x = Double(step) / 24
                hill.addLine(to: CGPoint(x: size.width * x,
                                         y: size.height * (height + 0.06 * sin(x * 5 + height * 20))))
            }
            hill.addLine(to: CGPoint(x: size.width, y: size.height))
            context.fill(hill, with: .color(mix((0.25 * shade, 0.5 * shade, 0.4 * shade), (0.14 * shade, 0.09 * shade, 0.12 * shade))))
        }
    }
}
