import AppKit
import AVFoundation
import CoreImage
import Metal
import QuartzCore

// render-bench <video> <mode> [seconds] [--snapshot <file.png>]
// Plays the video full screen at the desktop level, as the app does, through one pipeline:
//   layer          AVPlayerLayer (what the app does today)
//   layer-filters  AVPlayerLayer with Core Animation (Core Image) filters: saturation + blur
//   ci-off         AVPlayerItemVideoOutput -> Core Image -> CAMetalLayer, no effect
//   ci             the same with saturation + blur
//   metal          AVPlayerItemVideoOutput -> Metal shader (tint + 9-tap blur + ripple) -> CAMetalLayer
//   metal-yuv      the same, reading the decoder's 4:2:0 frames and converting in the shader
// --fps <n> draws at most n frames a second (pipelines that draw frames only).
// Prints a line every 5 s: frames drawn per second and GPU time per frame for the pipelines
// that draw their own frames. CPU and energy of other processes are measured outside.

enum Mode: String, CaseIterable {
    case layer, layerFilters = "layer-filters", ciOff = "ci-off", ci, metal, metalYUV = "metal-yuv"
    var drawsFrames: Bool { [.ciOff, .ci, .metal, .metalYUV].contains(self) }
    var isMetal: Bool { self == .metal || self == .metalYUV }
}

let shaderSource = """
#include <metal_stdlib>
using namespace metal;
struct Out { float4 position [[position]]; float2 uv; };
vertex Out vertexMain(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    Out out; out.position = float4(p * 2 - 1, 0, 1); out.uv = float2(p.x, 1 - p.y); return out;
}
struct Params { float2 scale; float2 offset; float time; float yuv; };
// BT.709 video range to RGB.
float4 fetch(texture2d<float> luma, texture2d<float> chroma, sampler s, float2 uv, bool yuv) {
    if (!yuv) return luma.sample(s, uv);
    float y = (luma.sample(s, uv).r - 16.0 / 255) * (255.0 / 219);
    float2 c = (chroma.sample(s, uv).rg - 128.0 / 255) * (255.0 / 224);
    return float4(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x, 1);
}
fragment float4 fragmentMain(Out in [[stage_in]], texture2d<float> video [[texture(0)]],
                             texture2d<float> chroma [[texture(1)]], constant Params &params [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    bool yuv = params.yuv > 0.5;
    float2 uv = in.uv * params.scale + params.offset;              // aspect fill
    uv += 0.003 * sin(uv.yx * 40 + params.time * 2);              // ripple
    float2 texel = 1.0 / float2(video.get_width(), video.get_height()) * 3;
    float4 sum = 0;                                                 // 9-tap blur
    for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) sum += fetch(video, chroma, s, uv + float2(x, y) * texel, yuv);
    float4 color = sum / 9;
    float grey = dot(color.rgb, float3(0.299, 0.587, 0.114));
    color.rgb = mix(float3(grey), color.rgb, 0.6) * float3(1.0, 0.95, 0.85);   // warm, less saturated
    return float4(color.rgb, 1);
}
"""

/// GPU time reported by Metal's completion handlers, which run off the main thread.
final class GPUClock: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds = 0.0
    func add(_ value: Double) { lock.withLock { seconds += value } }
    func take() -> Double { lock.withLock { defer { seconds = 0 }; return seconds } }
}

/// Holds a CoreVideo texture until the GPU has finished with it.
final class Keep: @unchecked Sendable {
    let value: AnyObject
    init(_ value: AnyObject) { self.value = value }
}

@MainActor
final class Bench: NSObject {
    let mode: Mode
    let player = AVPlayer()
    let window: NSWindow
    var output: AVPlayerItemVideoOutput?
    var metalLayer: CAMetalLayer?
    let device = MTLCreateSystemDefaultDevice()!
    lazy var queue = device.makeCommandQueue()!
    lazy var ciContext = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
    var pipeline: MTLRenderPipelineState?
    var textureCache: CVMetalTextureCache?
    var videoSize = CGSize(width: 3840, height: 2160)

    var frames = 0
    var link: CADisplayLink?
    /// Draws at most this many frames a second, using the display link's own rate.
    var maxFPS: Double? {
        didSet {
            guard let maxFPS else { return }
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: Float(maxFPS) / 2, maximum: Float(maxFPS),
                                                             preferred: Float(maxFPS))
        }
    }
    let gpu = GPUClock()
    let start = CACurrentMediaTime()
    var lastReport = CACurrentMediaTime()

    init(url: URL, mode: Mode) {
        self.mode = mode
        let screen = NSScreen.main!
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.backgroundColor = .black
        super.init()

        let item = AVPlayerItem(url: url)
        player.isMuted = true
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .none
        NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item,
                                               queue: .main) { [player] _ in player.seek(to: .zero) }

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        switch mode {
        case .layer, .layerFilters:
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            if mode == .layerFilters {
                view.layerUsesCoreImageFilters = true
                let colors = CIFilter(name: "CIColorControls", parameters: ["inputSaturation": 0.6])!
                let blur = CIFilter(name: "CIGaussianBlur", parameters: ["inputRadius": 3])!
                layer.filters = [colors, blur]
            }
            view.layer?.addSublayer(layer)
        case .ciOff, .ci, .metal, .metalYUV:
            let layer = CAMetalLayer()
            layer.device = device
            layer.pixelFormat = .bgra8Unorm
            layer.framebufferOnly = false
            layer.frame = view.bounds
            layer.contentsScale = screen.backingScaleFactor
            layer.drawableSize = CGSize(width: view.bounds.width * screen.backingScaleFactor,
                                        height: view.bounds.height * screen.backingScaleFactor)
            view.layer?.addSublayer(layer)
            metalLayer = layer
            let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: mode == .metalYUV
                    ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange : kCVPixelFormatType_32BGRA,
                kCVPixelBufferMetalCompatibilityKey as String: true,
            ])
            item.add(output)
            self.output = output
            if mode.isMetal {
                let library = try! device.makeLibrary(source: shaderSource, options: nil)
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
                descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
                descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
                pipeline = try! device.makeRenderPipelineState(descriptor: descriptor)
                CVMetalTextureCacheCreate(nil, nil, device, nil, &textureCache)
            }
            // One callback per screen refresh; a frame is drawn only when the video has a new one.
            let link = view.displayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        window.contentView = view
        window.orderFront(nil)
        player.play()
        Task { [weak self] in
            if let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
               let size = try? await track.load(.naturalSize) { self?.videoSize = size }
        }
    }

    @objc func tick(_ link: CADisplayLink) {
        report()
        guard let output, let layer = metalLayer else { return }
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time),
              let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil),
              let drawable = layer.nextDrawable(),
              let commands = queue.makeCommandBuffer() else { return }
        let target = layer.drawableSize
        if mode.isMetal {
            drawMetal(buffer, into: drawable.texture, size: target, commands: commands)
        } else {
            drawCoreImage(buffer, into: drawable.texture, size: target, commands: commands)
        }
        let clock = gpu
        commands.addCompletedHandler { done in clock.add(done.gpuEndTime - done.gpuStartTime) }
        commands.present(drawable)
        commands.commit()
        frames += 1
    }

    /// Scale and offset that fill `target` with the video, cropping the overflow.
    func fill(_ target: CGSize) -> (scale: CGFloat, dx: CGFloat, dy: CGFloat) {
        let scale = max(target.width / videoSize.width, target.height / videoSize.height)
        return (scale, (target.width - videoSize.width * scale) / 2, (target.height - videoSize.height * scale) / 2)
    }

    func drawCoreImage(_ buffer: CVPixelBuffer, into texture: MTLTexture, size: CGSize, commands: MTLCommandBuffer) {
        var image = CIImage(cvPixelBuffer: buffer)
        if mode == .ci {
            image = image.applyingFilter("CIColorControls", parameters: ["inputSaturation": 0.6])
                .clampedToExtent().applyingGaussianBlur(sigma: 3).cropped(to: image.extent)
        }
        let (scale, dx, dy) = fill(size)
        image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: dx / scale, y: dy / scale))
        let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commands)
        destination.isFlipped = true
        _ = try? ciContext.startTask(toRender: image, to: destination)
    }

    func drawMetal(_ buffer: CVPixelBuffer, into texture: MTLTexture, size: CGSize, commands: MTLCommandBuffer) {
        guard let cache = textureCache, let pipeline else { return }
        // BGRA is one texture; 4:2:0 is a full-size luma plane and a half-size chroma plane.
        func plane(_ index: Int, _ format: MTLPixelFormat) -> CVMetalTexture? {
            var texture: CVMetalTexture?
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, buffer, nil, format,
                                                      CVPixelBufferGetWidthOfPlane(buffer, index),
                                                      CVPixelBufferGetHeightOfPlane(buffer, index), index, &texture)
            return texture
        }
        let yuv = mode == .metalYUV
        let planes = yuv ? [plane(0, .r8Unorm), plane(1, .rg8Unorm)] : [plane(0, .bgra8Unorm)]
        let textures = planes.compactMap { $0.flatMap(CVMetalTextureGetTexture) }
        guard textures.count == planes.count, let video = textures.first else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        // Fill: show the middle part of the video when the shapes differ.
        let videoAspect = videoSize.width / videoSize.height, screenAspect = size.width / size.height
        var params: (SIMD2<Float>, SIMD2<Float>, Float) = videoAspect > screenAspect
            ? (SIMD2(Float(screenAspect / videoAspect), 1), SIMD2(Float((1 - screenAspect / videoAspect) / 2), 0), 0)
            : (SIMD2(1, Float(videoAspect / screenAspect)), SIMD2(0, Float((1 - videoAspect / screenAspect) / 2)), 0)
        params.2 = Float(CACurrentMediaTime() - start)
        var packed: [Float] = [params.0.x, params.0.y, params.1.x, params.1.y, params.2, yuv ? 1 : 0]
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(video, index: 0)
        encoder.setFragmentTexture(textures.last, index: 1)
        encoder.setFragmentBytes(&packed, length: MemoryLayout<Float>.size * packed.count, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        // Keep the CoreVideo texture alive until the GPU is done with it.
        let keep = Keep(planes as AnyObject)
        commands.addCompletedHandler { _ in _ = keep }
    }

    /// Draws the current video frame through this pipeline into an offscreen texture and saves it,
    /// since window captures need Screen Recording permission and miss video layers.
    func snapshot(to file: URL) {
        guard let output else { return print("snapshot works only for pipelines that draw frames") }
        let size = CGSize(width: 1280, height: 720)
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width),
                                                                  height: Int(size.height), mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderWrite, .shaderRead]
        descriptor.storageMode = .shared
        guard let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil),
              let texture = device.makeTexture(descriptor: descriptor),
              let commands = queue.makeCommandBuffer() else { return print("no frame to snapshot") }
        if mode.isMetal { drawMetal(buffer, into: texture, size: size, commands: commands) }
        else { drawCoreImage(buffer, into: texture, size: size, commands: commands) }
        commands.commit()
        commands.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: Int(size.width * size.height) * 4)
        texture.getBytes(&bytes, bytesPerRow: Int(size.width) * 4,
                         from: MTLRegionMake2D(0, 0, Int(size.width), Int(size.height)), mipmapLevel: 0)
        let image = bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                      bytesPerRow: Int(size.width) * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        }
        guard let image, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: file)
        print("snapshot: \(file.path)")
    }

    func report() {
        let now = CACurrentMediaTime()
        guard now - lastReport >= 5 else { return }
        let elapsed = now - lastReport
        let gpu = self.gpu.take()
        let line = mode.drawsFrames
            ? String(format: "{\"mode\":\"%@\",\"fps\":%.1f,\"gpuMsPerFrame\":%.2f}", mode.rawValue,
                     Double(frames) / elapsed, frames > 0 ? gpu / Double(frames) * 1000 : 0)
            : "{\"mode\":\"\(mode.rawValue)\"}"
        print(line); fflush(stdout)
        frames = 0
        lastReport = now
    }
}

let arguments = CommandLine.arguments
guard arguments.count >= 3, let mode = Mode(rawValue: arguments[2]) else {
    print("usage: render-bench <video> <\(Mode.allCases.map(\.rawValue).joined(separator: "|"))> [seconds]")
    exit(64)
}
let seconds = arguments.count > 3 ? Double(arguments[3]) ?? 30 : 30
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let bench = Bench(url: URL(fileURLWithPath: arguments[1]), mode: mode)
// Layer modes have no display link, so report from a timer.
if !mode.drawsFrames {
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { bench.report() } }
}
if let index = arguments.firstIndex(of: "--fps"), index + 1 < arguments.count {
    bench.maxFPS = Double(arguments[index + 1])
}
if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
    let file = URL(fileURLWithPath: arguments[index + 1])
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { bench.snapshot(to: file) } }
}
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { exit(0) }
app.run()
