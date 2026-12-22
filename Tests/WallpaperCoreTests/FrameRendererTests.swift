import CoreVideo
import Foundation
import Metal
import Testing
@testable import WallpaperCore

struct FrameRendererTests {
    /// BT.709 video-range Y, Cb, Cr for some colours.
    static let white: (UInt8, UInt8, UInt8) = (235, 128, 128)
    static let grey: (UInt8, UInt8, UInt8) = (126, 128, 128)
    static let red: (UInt8, UInt8, UInt8) = (63, 102, 240)
    static let blue: (UInt8, UInt8, UInt8) = (32, 240, 118)

    /// A 4:2:0 frame whose left half is `left` and right half `right`.
    private func frame(width: Int = 64, height: Int = 32, left: (UInt8, UInt8, UInt8),
                       right: (UInt8, UInt8, UInt8)) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [:],
                                         kCVPixelBufferMetalCompatibilityKey as String: true]
        CVPixelBufferCreate(nil, width, height, FrameRenderer.pixelFormat, attributes as CFDictionary, &buffer)
        let frame = try #require(buffer)
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        for plane in 0..<2 {
            let base = CVPixelBufferGetBaseAddressOfPlane(frame, plane)!.assumingMemoryBound(to: UInt8.self)
            let row = CVPixelBufferGetBytesPerRowOfPlane(frame, plane)
            let columns = CVPixelBufferGetWidthOfPlane(frame, plane)
            for y in 0..<CVPixelBufferGetHeightOfPlane(frame, plane) {
                for x in 0..<columns {
                    let colour = x < columns / 2 ? left : right
                    if plane == 0 {
                        base[y * row + x] = colour.0
                    } else {
                        base[y * row + x * 2] = colour.1
                        base[y * row + x * 2 + 1] = colour.2
                    }
                }
            }
        }
        return frame
    }

    /// Renders into a small offscreen texture and returns the BGRA pixel at (x, y) as RGB.
    private func render(_ buffer: CVPixelBuffer, size: (width: Int, height: Int) = (64, 32),
                        effects: VideoEffects = .none,
                        windowEffect: WindowEffect = .none,
                        interactiveEffect: InteractiveEffect = .none,
                        orientation: VideoOrientation = .upright,
                        videoRect: CGRect? = nil,
                        at points: [(Int, Int)]) throws -> [(Int, Int, Int)] {
        let renderer = try #require(FrameRenderer())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: size.width,
                                                                  height: size.height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let commands = try #require(renderer.queue.makeCommandBuffer())
        let rect = videoRect ?? CGRect(x: 0, y: 0, width: size.width, height: size.height)
        #expect(renderer.encode(buffer, into: target, videoRect: rect, effects: effects,
                                windowEffect: windowEffect, interactiveEffect: interactiveEffect,
                                orientation: orientation, commands: commands))
        commands.commit()
        commands.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: size.width * size.height * 4)
        target.getBytes(&bytes, bytesPerRow: size.width * 4,
                        from: MTLRegionMake2D(0, 0, size.width, size.height), mipmapLevel: 0)
        return points.map { x, y in
            let i = (y * size.width + x) * 4
            return (Int(bytes[i + 2]), Int(bytes[i + 1]), Int(bytes[i]))
        }
    }

    private func near(_ a: (Int, Int, Int), _ b: (Int, Int, Int), within: Int = 6) -> Bool {
        abs(a.0 - b.0) <= within && abs(a.1 - b.1) <= within && abs(a.2 - b.2) <= within
    }

    @Test func neutralEffectsKeepTheColours() throws {
        let pixels = try render(frame(left: Self.white, right: Self.red), at: [(8, 16), (56, 16)])
        #expect(near(pixels[0], (255, 255, 255)), "white came out \(pixels[0])")
        #expect(near(pixels[1], (255, 0, 0), within: 10), "red came out \(pixels[1])")
    }

    @Test func saturationZeroIsGreyAndBrightnessDims() throws {
        let grey = try render(frame(left: Self.red, right: Self.red), effects: .init(saturation: 0), at: [(32, 16)])[0]
        #expect(grey.0 == grey.1 && grey.1 == grey.2, "not grey: \(grey)")
        let dim = try render(frame(left: Self.white, right: Self.white), effects: .init(brightness: 0.5), at: [(32, 16)])[0]
        #expect(near(dim, (128, 128, 128), within: 3), "half brightness came out \(dim)")
        let warm = try render(frame(left: Self.white, right: Self.white), effects: .init(brightness: 0.5, warmth: 1),
                              at: [(32, 16)])[0]
        #expect(warm.0 > warm.1 && warm.1 > warm.2, "warmth should add red and take blue: \(warm)")
    }

    @Test func videoRectCropsAndPlaces() throws {
        // Twice as wide as the target and moved left by its width: only the right half shows.
        let rect = CGRect(x: -64, y: 0, width: 128, height: 32)
        let pixels = try render(frame(left: Self.red, right: Self.blue), videoRect: rect, at: [(4, 16), (60, 16)])
        #expect(pixels.allSatisfy { near($0, (0, 0, 255), within: 12) }, "expected blue, got \(pixels)")
    }

    @Test func aSidewaysPhoneVideoIsDrawnUpright() throws {
        let stored = try frame(left: Self.red, right: Self.blue)
        // An upright iPhone clip: the stored left side is the top of the picture.
        let portrait = VideoOrientation(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 32, ty: 0))
        #expect(portrait.shownSize(CGSize(width: 64, height: 32)) == CGSize(width: 32, height: 64))
        let turned = try render(stored, orientation: portrait, at: [(8, 4), (56, 4), (8, 28), (56, 28)])
        #expect(turned[0...1].allSatisfy { near($0, (255, 0, 0), within: 12) }, "top came out \(turned)")
        #expect(turned[2...3].allSatisfy { near($0, (0, 0, 255), within: 12) }, "bottom came out \(turned)")
        let upsideDown = VideoOrientation(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 64, ty: 32))
        #expect(!upsideDown.swapsSides)
        #expect(near(try render(stored, orientation: upsideDown, at: [(4, 16)])[0], (0, 0, 255), within: 12))
        // Anything but quarter turns and mirrors is drawn as stored.
        #expect(VideoOrientation(CGAffineTransform(rotationAngle: 0.5)) == .upright)
    }

    @Test func pixelRectFlipsToTopLeft() {
        // A 100 x 50 point rect at the bottom of a 200-point-tall view, at 2x.
        let rect = FrameRenderer.pixelRect(CGRect(x: 10, y: 0, width: 100, height: 50), viewHeight: 200, scale: 2)
        #expect(rect == CGRect(x: 20, y: 300, width: 200, height: 100))
    }

    @Test func effectsParseAndClamp() {
        #expect(VideoEffects(parsing: "saturation=0.6, warmth=3,blur=4") == VideoEffects(saturation: 0.6, warmth: 1, blur: 4))
        #expect(VideoEffects(parsing: "glow=1") == nil)
        #expect(VideoEffects(parsing: "")?.isNeutral == true)
    }

    @Test func haloDimDarkensInsideAndFeathersOutside() throws {
        let effect = WindowEffect(
            focusRect: CGRect(x: 0, y: 0, width: 20, height: 32),
            focusStrength: 1,
            focusBlur: 0,
            focusDim: 0.5,
            focusFeather: 16,
            style: .halo
        )
        let pixels = try render(frame(left: Self.white, right: Self.white), windowEffect: effect,
                                at: [(10, 16), (28, 16), (56, 16)])
        // Inside focusRect: dimmed by 0.5 -> ~128.
        #expect(near(pixels[0], (128, 128, 128), within: 6), "inside came out \(pixels[0])")
        // In the feather band (8 px outside): brighter than inside, darker than outside.
        #expect(pixels[1].0 > pixels[0].0 && pixels[1].0 < pixels[2].0, "feather came out \(pixels)")
        // Well outside focusRect + feather: full white.
        #expect(near(pixels[2], (255, 255, 255), within: 4), "outside came out \(pixels[2])")
    }

    @Test func backdropDimDarkensOutsideAndGlowsNearFocus() throws {
        let effect = WindowEffect(
            focusRect: CGRect(x: 0, y: 0, width: 20, height: 32),
            focusStrength: 1,
            focusBlur: 0,
            focusDim: 0.6,
            focusFeather: 16,
            focusGlow: 0.4,
            style: .backdrop
        )
        let pixels = try render(frame(left: Self.grey, right: Self.grey), windowEffect: effect,
                                at: [(10, 16), (28, 16), (56, 16)])
        // Inside / near focus gets luminous glow; far outside is dimmed by 0.6.
        #expect(pixels[0].0 > pixels[1].0 && pixels[1].0 > pixels[2].0, "backdrop gradient came out \(pixels)")
        #expect(pixels[2].0 < 65, "outer backdrop should be dimmed: \(pixels[2])")
    }

    @Test func haloBlurBlendsEdgeInsideAndLeavesOutsideSharp() throws {
        let effect = WindowEffect(
            focusRect: CGRect(x: 0, y: 0, width: 40, height: 16),
            focusStrength: 1,
            focusBlur: 8,
            focusDim: 0,
            focusFeather: 2,
            style: .halo
        )
        // Edge between red (x < 32) and blue (x >= 32): blurred at (32, 8), sharp at (33, 28).
        let pixels = try render(frame(left: Self.red, right: Self.blue), windowEffect: effect,
                                at: [(32, 8), (33, 28)])
        #expect(pixels[0].0 > 40 && pixels[0].2 > 40, "blurred edge should mix red and blue: \(pixels[0])")
        #expect(near(pixels[1], (0, 0, 255), within: 14), "outside focus should stay blue: \(pixels[1])")
    }

    @Test func backdropBlurBlendsEdgeOutsideAndLeavesInsideSharp() throws {
        let effect = WindowEffect(
            focusRect: CGRect(x: 0, y: 0, width: 40, height: 16),
            focusStrength: 1,
            focusBlur: 8,
            focusDim: 0,
            focusFeather: 2,
            focusGlow: 0,
            style: .backdrop
        )
        // Edge between red (x < 32) and blue (x >= 32): sharp inside at (33, 8), blurred outside at (32, 28).
        let pixels = try render(frame(left: Self.red, right: Self.blue), windowEffect: effect,
                                at: [(33, 8), (32, 28)])
        #expect(near(pixels[0], (0, 0, 255), within: 14), "inside focus should stay blue: \(pixels[0])")
        #expect(pixels[1].0 > 40 && pixels[1].2 > 40, "outer backdrop edge should mix red and blue: \(pixels[1])")
    }

    @Test func revealLiftBrightensUncoveredAreaAndYieldsToFocus() throws {
        let effect = WindowEffect(
            focusRect: CGRect(x: 0, y: 0, width: 20, height: 32),
            focusStrength: 1,
            focusBlur: 0,
            focusDim: 0,
            focusFeather: 4,
            style: .halo,
            revealRect: CGRect(x: 0, y: 0, width: 64, height: 32),
            revealStrength: 1,
            revealLift: 0.3
        )
        // Inside focusRect (10, 16), reveal is suppressed; at (48, 16) reveal lifts mid-grey.
        let pixels = try render(frame(left: Self.grey, right: Self.grey), windowEffect: effect,
                                at: [(10, 16), (48, 16)])
        #expect(pixels[1].0 > pixels[0].0 + 20, "reveal should brighten outside focus: \(pixels)")
    }

    @Test func zoomPullsPixelsTowardAnchor() throws {
        // Without zoom, x = 33 is blue (right half). Zooming 1.5x toward anchor (0, 16) pulls red from the left across x = 33.
        let effect = WindowEffect(zoom: 1.5, zoomAnchor: CGPoint(x: 0, y: 16))
        let pixels = try render(frame(left: Self.red, right: Self.blue), windowEffect: effect, at: [(33, 16)])
        #expect(near(pixels[0], (255, 0, 0), within: 14), "expected zoomed red at x=33, got \(pixels[0])")
    }

    @Test func emptyInteractiveEffectPreservesNeutralOutput() throws {
        let baseline = try render(frame(left: Self.grey, right: Self.red), at: [(10, 16), (50, 16)])
        let withEmpty = try render(frame(left: Self.grey, right: Self.red),
                                   interactiveEffect: .none, at: [(10, 16), (50, 16)])
        #expect(baseline.count == withEmpty.count)
        #expect(near(baseline[0], withEmpty[0], within: 1))
        #expect(near(baseline[1], withEmpty[1], within: 1))
    }

    @Test func rippleRefractsAndHighlightsNearWaveFront() throws {
        // Dark grey base (luma ~ 60 -> ~48 RGB): impact near (32, 64) brightens, far corner (250, 120) stays outside cutoff.
        let canvas = (width: 256, height: 128)
        let dark: (UInt8, UInt8, UInt8) = (60, 128, 128)
        let darkBase = try render(frame(width: canvas.width, height: canvas.height, left: dark, right: dark),
                                  size: canvas, at: [(250, 120)])[0]
        let highlight = InteractiveEffect(
            impulses: [InteractiveImpulse(center: CGPoint(x: 32, y: 64), age: 0.05, strength: 1.2)],
            style: .ripple,
            maxRadius: 48,
            duration: 1.35,
            scale: 1
        )
        let pixels = try render(frame(width: canvas.width, height: canvas.height, left: dark, right: dark),
                                size: canvas, interactiveEffect: highlight,
                                at: [(32, 64), (250, 120)])
        #expect(pixels[0].2 > darkBase.2 + 25, "impact should highlight near click: \(pixels[0]) vs \(darkBase)")
        #expect(near(pixels[1], darkBase, within: 1), "far corner should stay unaffected: \(pixels[1]) vs \(darkBase)")

        // Split red/blue frame (x < 32 is red, x >= 32 is blue): ripple refraction pushes/pulls color across the split.
        let refract = InteractiveEffect(
            impulses: [InteractiveImpulse(center: CGPoint(x: 24, y: 16), age: 0.35, strength: 1.4)],
            style: .ripple,
            maxRadius: 30,
            duration: 1.35,
            scale: 1
        )
        let probeXs = Array(28...36).map { ($0, 16) }
        let refracted = try render(frame(left: Self.red, right: Self.blue), interactiveEffect: refract, at: probeXs)
        let unrefracted = try render(frame(left: Self.red, right: Self.blue), at: probeXs)
        let shifted = zip(refracted, unrefracted).contains { a, b in abs(a.0 - b.0) > 40 || abs(a.2 - b.2) > 40 }
        #expect(shifted, "ripple should refract pixels near the red/blue boundary")
    }

    @Test func bloomLiftsBrightnessOnExpandingRing() throws {
        let dark: (UInt8, UInt8, UInt8) = (60, 128, 128)
        let darkBase = try render(frame(left: dark, right: dark), at: [(62, 30)])[0]
        let bloom = InteractiveEffect(
            impulses: [InteractiveImpulse(center: CGPoint(x: 16, y: 16), age: 0.45, strength: 1.2)],
            style: .bloom,
            maxRadius: 16,
            duration: 1.25,
            scale: 1
        )
        let pixels = try render(frame(left: dark, right: dark), interactiveEffect: bloom, at: [(26, 16), (62, 30)])
        #expect(pixels[0].2 > darkBase.2 + 25, "bloom ring should lift brightness: \(pixels[0]) vs \(darkBase)")
        #expect(pixels[0].2 > pixels[1].2 + 20, "ring should be noticeably brighter than edge: \(pixels)")
    }

    @Test func sparksEmitLuminousBurstNearClick() throws {
        let canvas = (width: 256, height: 128)
        let dark: (UInt8, UInt8, UInt8) = (40, 128, 128)
        let base = try render(frame(width: canvas.width, height: canvas.height, left: dark, right: dark),
                              size: canvas, at: [(250, 120)])[0]
        let sparks = InteractiveEffect(
            impulses: [InteractiveImpulse(center: CGPoint(x: 40, y: 64), age: 0.40, strength: 1.3)],
            style: .sparks,
            maxRadius: 48,
            duration: 1.50,
            scale: 1
        )
        var points: [(Int, Int)] = []
        for y in stride(from: 24, through: 104, by: 4) {
            for x in stride(from: 8, through: 88, by: 4) {
                points.append((x, y))
            }
        }
        points.append((250, 120))
        let rendered = try render(frame(width: canvas.width, height: canvas.height, left: dark, right: dark),
                                  size: canvas, interactiveEffect: sparks, at: points)
        let far = rendered.last!
        let peak = rendered.dropLast().map { max($0.0, max($0.1, $0.2)) }.max() ?? 0
        let basePeak = max(base.0, max(base.1, base.2))
        #expect(peak > basePeak + 45, "sparks should emit bright motes near click: peak=\(peak) base=\(basePeak)")
        #expect(near(far, base, within: 1), "far pixel should remain unaffected: \(far) vs \(base)")
    }
}
