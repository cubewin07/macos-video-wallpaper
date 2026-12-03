// Draws a seamlessly looping night scene and writes raw BGRA frames to stdout.
// Every motion completes a whole number of cycles per loop, so the last frame leads into the first.
import CoreGraphics
import Foundation

let width = 1920, height = 1080, fps = 60, seconds = 20
let frames = fps * seconds
let space = CGColorSpaceCreateDeviceRGB()
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                            | CGBitmapInfo.byteOrder32Little.rawValue)!
let w = Double(width), h = Double(height), tau = 2 * Double.pi

func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}
func gradient(_ colors: [CGColor], _ stops: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
}
/// Repeatable pseudo-random value in 0..<1.
func noise(_ i: Int, _ salt: Int) -> Double {
    let v = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
    return v - v.rounded(.down)
}
func glow(x: Double, y: Double, radius: Double, _ r: Double, _ g: Double, _ b: Double, _ a: Double) {
    let center = CGPoint(x: x, y: y)
    context.drawRadialGradient(gradient([color(r, g, b, a), color(r, g, b, 0)], [0, 1]),
                               startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

for frame in 0..<frames {
    let p = Double(frame) / Double(frames) * tau
    context.setBlendMode(.normal)
    context.drawLinearGradient(
        gradient([color(0.07, 0.10, 0.22, 1), color(0.03, 0.04, 0.12, 1), color(0.01, 0.01, 0.05, 1)], [0, 0.5, 1]),
        start: .zero, end: CGPoint(x: 0, y: h), options: [])

    for i in 0..<260 {
        let twinkle = 0.55 + 0.45 * sin(p * Double(2 + i % 5) + noise(i, 3) * tau)
        let size = 1 + noise(i, 4) * 2
        context.setFillColor(color(0.9, 0.93, 1, twinkle * (0.3 + 0.6 * noise(i, 5))))
        context.fillEllipse(in: CGRect(x: noise(i, 1) * w, y: h * (0.3 + 0.7 * noise(i, 2)), width: size, height: size))
    }

    context.setBlendMode(.plusLighter)
    let ribbons = [(0.15, 0.85, 0.55, 0.68), (0.20, 0.55, 0.90, 0.74), (0.55, 0.30, 0.85, 0.62)]
    for (k, ribbon) in ribbons.enumerated() {
        let (r, g, b, base) = ribbon
        for step in 0...120 {
            let u = Double(step) / 120
            let y = h * (base + 0.07 * sin(u * 5 + p + Double(k) * 2) + 0.03 * sin(u * 11 - p * 2 + Double(k)))
            let strength = 0.5 + 0.5 * sin(u * 9 + p * Double(k + 1) + Double(k) * 4)
            context.saveGState()
            context.translateBy(x: u * w, y: y)
            context.scaleBy(x: 1, y: 3.2)
            glow(x: 0, y: 0, radius: 55, r, g, b, 0.015 + 0.045 * strength)
            context.restoreGState()
        }
    }

    context.setBlendMode(.normal)
    for (layer, shade) in [(0, 0.045), (1, 0.015)] {
        let hill = CGMutablePath()
        hill.move(to: .zero)
        for step in 0...192 {
            let u = Double(step) / 192
            let y = layer == 0
                ? 0.27 + 0.07 * sin(u * 7 + 1) + 0.03 * sin(u * 17)
                : 0.15 + 0.05 * sin(u * 4 + 4) + 0.02 * sin(u * 23)
            hill.addLine(to: CGPoint(x: u * w, y: y * h))
        }
        hill.addLine(to: CGPoint(x: w, y: 0))
        context.addPath(hill)
        context.setFillColor(color(shade, shade * 1.4, shade * 2.2, 1))
        context.fillPath()
    }

    context.setBlendMode(.plusLighter)
    for i in 0..<70 {
        let phase = noise(i, 6) * tau
        let x = noise(i, 7) * w + 60 * sin(p * Double(1 + i % 2) + phase)
        let y = h * (0.04 + 0.28 * noise(i, 8)) + 35 * cos(p * Double(1 + i % 3) + phase)
        let pulse = 0.5 + 0.5 * sin(p * Double(3 + i % 4) + phase)
        glow(x: x, y: y, radius: 18, 1.0, 0.8, 0.35, 0.45 * pulse)
        glow(x: x, y: y, radius: 4, 1.0, 0.95, 0.7, 0.9 * pulse)
    }

    FileHandle.standardOutput.write(Data(bytes: context.data!, count: width * height * 4))
}
