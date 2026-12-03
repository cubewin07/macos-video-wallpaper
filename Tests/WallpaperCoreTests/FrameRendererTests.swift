import CoreVideo
import Foundation
import Metal
import Testing
@testable import WallpaperCore

struct FrameRendererTests {
    /// BT.709 video-range Y, Cb, Cr for some colours.
    static let white: (UInt8, UInt8, UInt8) = (235, 128, 128)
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
    private func render(_ buffer: CVPixelBuffer, effects: VideoEffects = .none, videoRect: CGRect? = nil,
                        at points: [(Int, Int)]) throws -> [(Int, Int, Int)] {
        let renderer = try #require(FrameRenderer())
        let size = (width: 64, height: 32)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: size.width,
                                                                  height: size.height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let commands = try #require(renderer.queue.makeCommandBuffer())
        let rect = videoRect ?? CGRect(x: 0, y: 0, width: size.width, height: size.height)
        #expect(renderer.encode(buffer, into: target, videoRect: rect, effects: effects, commands: commands))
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
}
