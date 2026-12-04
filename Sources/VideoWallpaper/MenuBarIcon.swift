import AppKit

/// The menu bar glyph: the app icon's sun setting into water, as a disc cut by two waves.
/// A template image, so macOS tints it for light and dark menu bars and when highlighted.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Video Wallpaper"
        return image
    }()

    /// Drawn in an 18 × 18 pt square; the drawing handler runs again at each screen's scale.
    static func draw(in context: CGContext) {
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(.black)
        context.fillEllipse(in: CGRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
        // Gaps that widen towards the bottom, as in scripts/make-icon.swift.
        context.setBlendMode(.clear)
        context.setLineCap(.round)
        for (y, width) in [(7.6, 1.3), (4.7, 1.5)] {
            context.addPath(wave(y: y, amplitude: 0.6))
            context.setLineWidth(width)
            context.strokePath()
        }
        context.endTransparencyLayer()
    }

    /// A sine wave across the square, one period long.
    private static func wave(y: CGFloat, amplitude: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for step in 0...36 {
            let t = CGFloat(step) / 36
            let point = CGPoint(x: 18 * t, y: y + amplitude * sin((t + 0.1) * 2 * .pi))
            step == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        return path
    }
}
