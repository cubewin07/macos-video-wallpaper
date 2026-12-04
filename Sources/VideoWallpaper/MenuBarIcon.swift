import AppKit

/// The menu bar glyph: the app icon's play button, outlined, with the sun and a hill inside.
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
        let button = playTriangle(center: CGPoint(x: 9.3, y: 9), height: 15, radius: 1.8)
        context.setFillColor(.black)
        context.setStrokeColor(.black)

        context.saveGState()
        context.addPath(button)
        context.clip()
        let hill = CGMutablePath()
        hill.move(to: CGPoint(x: 0, y: 0))
        hill.addLine(to: CGPoint(x: 0, y: 7.2))
        hill.addCurve(to: CGPoint(x: 18, y: 6.4), control1: CGPoint(x: 6, y: 9.6), control2: CGPoint(x: 10, y: 4.4))
        hill.addLine(to: CGPoint(x: 18, y: 0))
        hill.closeSubpath()
        context.addPath(hill)
        context.fillPath()
        context.fillEllipse(in: CGRect(x: 6.3, y: 9.1, width: 3.4, height: 3.4))
        context.restoreGState()

        context.addPath(button)
        context.setLineWidth(1.5)
        context.setLineJoin(.round)
        context.strokePath()
    }

    /// A play triangle pointing right with rounded corners, its centroid at `center`
    /// (the same shape as in scripts/make-icon.swift).
    private static func playTriangle(center: CGPoint, height: CGFloat, radius: CGFloat) -> CGPath {
        let width = height * sqrt(3) / 2
        let left = center.x - width / 3
        let corners = [CGPoint(x: left, y: center.y + height / 2),
                       CGPoint(x: left + width, y: center.y),
                       CGPoint(x: left, y: center.y - height / 2)]
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left, y: center.y))
        for index in 0..<3 {
            path.addArc(tangent1End: corners[index], tangent2End: corners[(index + 1) % 3], radius: radius)
        }
        path.closeSubpath()
        return path
    }
}
