import CoreGraphics
import CoreVideo
import Foundation
import Metal

/// Per-frame looks applied to a desktop video (issue #3). The neutral value means "no effect";
/// the player then keeps the plain `AVPlayerLayer`, which costs nothing extra.
public struct VideoEffects: Codable, Equatable, Sendable {
    /// 0 is black and white, 1 unchanged, 2 doubled.
    public var saturation: Double
    /// Multiplies every channel: below 1 dims, above 1 brightens.
    public var brightness: Double
    /// -1 cooler (bluer) to 1 warmer (more orange).
    public var warmth: Double
    /// Blur radius in screen pixels; 0 is sharp.
    public var blur: Double

    public init(saturation: Double = 1, brightness: Double = 1, warmth: Double = 0, blur: Double = 0) {
        self.saturation = saturation
        self.brightness = brightness
        self.warmth = warmth
        self.blur = blur
    }

    public static let none = VideoEffects()
    public var isNeutral: Bool { self == .none }

    /// Reads "saturation=0.6,warmth=0.3,blur=4": a developer switch until a feature sets effects.
    public init?(parsing text: String) {
        self.init()
        for pair in text.split(separator: ",") {
            let parts = pair.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let value = Double(parts[1]), value.isFinite else { return nil }
            switch parts[0] {
            case "saturation": saturation = min(2, max(0, value))
            case "brightness": brightness = min(2, max(0, value))
            case "warmth": warmth = min(1, max(-1, value))
            case "blur": blur = min(40, max(0, value))
            default: return nil
            }
        }
    }
}

/// Draws a decoded video frame with `VideoEffects` into a Metal texture. Chosen in issue #3 over
/// Core Image and Core Animation filters (see docs/render-pipeline.md): it reads the decoder's own
/// 4:2:0 frames, so no conversion is added, and one shader does every effect in one pass.
public final class FrameRenderer: @unchecked Sendable {
    /// Ask `AVPlayerItemVideoOutput` for this: what the decoder produces, so it converts nothing.
    public static let pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

    public let device: MTLDevice
    public let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let cache: CVMetalTextureCache

    public init?(device: MTLDevice? = MTLCreateSystemDefaultDevice(), pixelFormat: MTLPixelFormat = .bgra8Unorm) {
        guard let device, let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: FrameRenderer.shader, options: nil) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
        descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        var cache: CVMetalTextureCache?
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor),
              CVMetalTextureCacheCreate(nil, nil, device, nil, &cache) == kCVReturnSuccess, let cache else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
        self.cache = cache
    }

    /// Encodes one frame. `videoRect` is where the whole picture goes, in the target's pixels with
    /// the origin at the top left; what falls outside the target is cropped. Returns false if the
    /// buffer is not 4:2:0. The textures are kept alive until `commands` completes.
    @discardableResult
    public func encode(_ buffer: CVPixelBuffer, into target: MTLTexture, videoRect: CGRect,
                       effects: VideoEffects, windowEffect: WindowEffect = .none,
                       commands: MTLCommandBuffer) -> Bool {
        guard CVPixelBufferGetPlaneCount(buffer) == 2, videoRect.width > 0, videoRect.height > 0 else { return false }
        func plane(_ index: Int, _ format: MTLPixelFormat) -> CVMetalTexture? {
            var texture: CVMetalTexture?
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, buffer, nil, format,
                                                      CVPixelBufferGetWidthOfPlane(buffer, index),
                                                      CVPixelBufferGetHeightOfPlane(buffer, index), index, &texture)
            return texture
        }
        guard let luma = plane(0, .r8Unorm), let chroma = plane(1, .rg8Unorm),
              let lumaTexture = CVMetalTextureGetTexture(luma), let chromaTexture = CVMetalTextureGetTexture(chroma)
        else { return false }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        var params: [Float] = [
            Float(videoRect.minX), Float(videoRect.minY), Float(videoRect.width), Float(videoRect.height),
            Float(effects.saturation), Float(effects.brightness), Float(effects.warmth), Float(effects.blur),
            Float(windowEffect.focusRect.minX), Float(windowEffect.focusRect.minY),
            Float(windowEffect.focusRect.width), Float(windowEffect.focusRect.height),
            Float(windowEffect.focusStrength), Float(windowEffect.focusBlur),
            Float(windowEffect.focusDim), Float(windowEffect.focusFeather),
            Float(windowEffect.revealRect.minX), Float(windowEffect.revealRect.minY),
            Float(windowEffect.revealRect.width), Float(windowEffect.revealRect.height),
            Float(windowEffect.revealStrength), Float(windowEffect.revealLift),
            Float(windowEffect.zoom), 0,
            Float(windowEffect.zoomAnchor.x), Float(windowEffect.zoomAnchor.y),
            0, 0,
        ]
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(lumaTexture, index: 0)
        encoder.setFragmentTexture(chromaTexture, index: 1)
        encoder.setFragmentBytes(&params, length: MemoryLayout<Float>.size * params.count, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        let keep = Retained([luma, chroma])
        commands.addCompletedHandler { _ in _ = keep }
        return true
    }

    /// A rectangle in AppKit points (origin bottom left) inside a view, as pixels from the top left.
    public static func pixelRect(_ rect: CGRect, viewHeight: CGFloat, scale: CGFloat) -> CGRect {
        CGRect(x: rect.minX * scale, y: (viewHeight - rect.maxY) * scale,
               width: rect.width * scale, height: rect.height * scale)
    }

    private final class Retained: @unchecked Sendable {
        let objects: [AnyObject]
        init(_ objects: [AnyObject]) { self.objects = objects }
    }

    // BT.709 video range, as AVFoundation decodes HD and 4K video. One full-screen triangle.
    static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Out { float4 position [[position]]; };
    vertex Out vertexMain(uint id [[vertex_id]]) {
        float2 p = float2((id << 1) & 2, id & 2);
        Out out; out.position = float4(p * 2 - 1, 0, 1); return out;
    }
    struct Params {
        float2 origin;
        float2 size;
        float saturation;
        float brightness;
        float warmth;
        float blur;
        float4 focusRect;
        float focusStrength;
        float focusBlur;
        float focusDim;
        float focusFeather;
        float4 revealRect;
        float revealStrength;
        float revealLift;
        float zoom;
        float _pad;
        float2 zoomAnchor;
        float2 _pad2;
    };
    float sdBox(float2 pos, float4 rect) {
        float2 halfSize = rect.zw * 0.5;
        float2 d = abs(pos - (rect.xy + halfSize)) - halfSize;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
    }
    float3 rgb(texture2d<float> luma, texture2d<float> chroma, sampler s, float2 uv) {
        float y = (luma.sample(s, uv).r - 16.0 / 255) * (255.0 / 219);
        float2 c = (chroma.sample(s, uv).rg - 128.0 / 255) * (255.0 / 224);
        return float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x);
    }
    fragment float4 fragmentMain(Out in [[stage_in]], texture2d<float> luma [[texture(0)]],
                                 texture2d<float> chroma [[texture(1)]], constant Params &p [[buffer(0)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float2 samplePos = p.zoom > 1.0001
            ? p.zoomAnchor + (in.position.xy - p.zoomAnchor) / p.zoom
            : in.position.xy;
        float2 uv = (samplePos - p.origin) / p.size;

        float focusMask = (p.focusStrength > 0.001 && p.focusRect.z > 0.0 && p.focusRect.w > 0.0)
            ? (1.0 - smoothstep(0.0, max(p.focusFeather, 1.0), sdBox(in.position.xy, p.focusRect))) * p.focusStrength
            : 0.0;
        float revealFeather = max(min(p.revealRect.z, p.revealRect.w) * 0.35, 48.0);
        float revealMask = (p.revealStrength > 0.001 && p.revealRect.z > 0.0 && p.revealRect.w > 0.0)
            ? (1.0 - smoothstep(0.0, revealFeather, sdBox(in.position.xy, p.revealRect))) * p.revealStrength * (1.0 - focusMask)
            : 0.0;

        float blur = max(p.blur, focusMask * p.focusBlur);
        float3 color;
        if (blur > 0.01) {
            // 13-tap 2-ring weighted kernel: smooth enough for window-behind blur in one pass.
            float2 step = blur / p.size;
            color = rgb(luma, chroma, s, uv) * 0.20;
            color += rgb(luma, chroma, s, uv + float2(-0.45, -0.45) * step) * 0.10;
            color += rgb(luma, chroma, s, uv + float2( 0.45, -0.45) * step) * 0.10;
            color += rgb(luma, chroma, s, uv + float2(-0.45,  0.45) * step) * 0.10;
            color += rgb(luma, chroma, s, uv + float2( 0.45,  0.45) * step) * 0.10;
            for (int x = -1; x <= 1; x++) {
                for (int y = -1; y <= 1; y++) {
                    if (x == 0 && y == 0) continue;
                    color += rgb(luma, chroma, s, uv + float2(x, y) * step) * 0.05;
                }
            }
        } else {
            color = rgb(luma, chroma, s, uv);
        }

        float sat = p.saturation * (1.0 - 0.2 * p.focusDim * focusMask);
        float bright = p.brightness * (1.0 - p.focusDim * focusMask) * (1.0 + p.revealLift * revealMask);
        float grey = dot(color, float3(0.2126, 0.7152, 0.0722));
        color = mix(float3(grey), color, sat) * bright;
        color *= float3(1 + 0.12 * p.warmth, 1, 1 - 0.12 * p.warmth);
        return float4(saturate(color), 1);
    }
    """
}
