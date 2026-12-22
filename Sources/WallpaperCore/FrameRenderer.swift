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

/// How a video's stored frames are turned or mirrored for showing (a phone held upright stores its
/// picture sideways). `AVPlayerLayer` applies this itself; frames read from an output come as stored.
public struct VideoOrientation: Equatable, Sendable {
    /// From a point of the shown picture to the stored one, both measured from the middle:
    /// `x' = m.x * x + m.z * y`, `y' = m.y * x + m.w * y`.
    let toStored: SIMD4<Float>

    public static let upright = VideoOrientation(.identity)

    /// Quarter turns and mirrors; any other transform is drawn as stored.
    public init(_ preferredTransform: CGAffineTransform) {
        let t = preferredTransform
        let determinant = t.a * t.d - t.b * t.c
        let entries = [t.a, t.b, t.c, t.d]
        let isQuarterTurn = entries.allSatisfy { abs($0 - $0.rounded()) < 0.01 } && abs(abs(determinant) - 1) < 0.01
        let back = isQuarterTurn ? t.inverted() : .identity
        toStored = SIMD4(Float(back.a.rounded()), Float(back.b.rounded()), Float(back.c.rounded()), Float(back.d.rounded()))
    }

    /// True when the shown picture's width is the stored one's height.
    public var swapsSides: Bool { toStored.x == 0 }

    public func shownSize(_ stored: CGSize) -> CGSize {
        swapsSides ? CGSize(width: stored.height, height: stored.width) : stored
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
                       interactiveEffect: InteractiveEffect = .none,
                       orientation: VideoOrientation = .upright,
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
        var params = ShaderParams(
            origin: SIMD2(Float(videoRect.minX), Float(videoRect.minY)),
            size: SIMD2(Float(videoRect.width), Float(videoRect.height)),
            saturation: Float(effects.saturation),
            brightness: Float(effects.brightness),
            warmth: Float(effects.warmth),
            blur: Float(effects.blur),
            focusRect: SIMD4(
                Float(windowEffect.focusRect.minX), Float(windowEffect.focusRect.minY),
                Float(windowEffect.focusRect.width), Float(windowEffect.focusRect.height)
            ),
            focusStrength: Float(windowEffect.focusStrength),
            focusBlur: Float(windowEffect.focusBlur),
            focusDim: Float(windowEffect.focusDim),
            focusFeather: Float(windowEffect.focusFeather),
            revealRect: SIMD4(
                Float(windowEffect.revealRect.minX), Float(windowEffect.revealRect.minY),
                Float(windowEffect.revealRect.width), Float(windowEffect.revealRect.height)
            ),
            revealStrength: Float(windowEffect.revealStrength),
            revealLift: Float(windowEffect.revealLift),
            zoom: Float(windowEffect.zoom),
            focusGlow: Float(windowEffect.focusGlow),
            zoomAnchor: SIMD2(Float(windowEffect.zoomAnchor.x), Float(windowEffect.zoomAnchor.y)),
            focusMode: windowEffect.style == .halo ? 1 : 0,
            toStored: orientation.toStored
        )
        var interactiveParams = Self.makeInteractiveParams(interactiveEffect)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(lumaTexture, index: 0)
        encoder.setFragmentTexture(chromaTexture, index: 1)
        encoder.setFragmentBytes(&params, length: MemoryLayout<ShaderParams>.stride, index: 0)
        encoder.setFragmentBytes(&interactiveParams, length: MemoryLayout<InteractiveParams>.stride, index: 1)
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

    /// Layout-matched to Metal `struct Params` (128 bytes, 16-byte aligned).
    private struct ShaderParams {
        var origin: SIMD2<Float>
        var size: SIMD2<Float>
        var saturation: Float
        var brightness: Float
        var warmth: Float
        var blur: Float
        var focusRect: SIMD4<Float>
        var focusStrength: Float
        var focusBlur: Float
        var focusDim: Float
        var focusFeather: Float
        var revealRect: SIMD4<Float>
        var revealStrength: Float
        var revealLift: Float
        var zoom: Float
        var focusGlow: Float
        var zoomAnchor: SIMD2<Float>
        var focusMode: Float
        var _pad: Float = 0
        var toStored: SIMD4<Float>
    }

    /// Layout-matched to Metal `struct InteractiveParams` (128 bytes, 16-byte aligned).
    private struct InteractiveParams {
        var slot0: SIMD4<Float> = .zero
        var slot1: SIMD4<Float> = .zero
        var slot2: SIMD4<Float> = .zero
        var slot3: SIMD4<Float> = .zero
        var slot4: SIMD4<Float> = .zero
        var slot5: SIMD4<Float> = .zero
        /// (maxRadiusPx, durationSec, styleCode, count)
        var config: SIMD4<Float> = .zero
        /// (scale, 0, 0, 0)
        var metrics: SIMD4<Float> = .zero
    }

    private static func makeInteractiveParams(_ effect: InteractiveEffect) -> InteractiveParams {
        var out = InteractiveParams()
        let count = min(effect.impulses.count, InteractiveEffect.maxImpulses)
        guard count > 0 else { return out }
        func pack(_ imp: InteractiveImpulse) -> SIMD4<Float> {
            SIMD4(Float(imp.center.x), Float(imp.center.y), Float(imp.age), Float(imp.strength))
        }
        if count > 0 { out.slot0 = pack(effect.impulses[0]) }
        if count > 1 { out.slot1 = pack(effect.impulses[1]) }
        if count > 2 { out.slot2 = pack(effect.impulses[2]) }
        if count > 3 { out.slot3 = pack(effect.impulses[3]) }
        if count > 4 { out.slot4 = pack(effect.impulses[4]) }
        if count > 5 { out.slot5 = pack(effect.impulses[5]) }
        let styleCode: Float = switch effect.style {
        case .ripple, .fox, .koi, .jellyfish, .butterflies, .dragon: 0
        case .bloom: 1
        case .sparks: 2
        }
        out.config = SIMD4(Float(effect.maxRadius), Float(effect.duration), styleCode, Float(count))
        out.metrics = SIMD4(Float(max(effect.scale, 1)), 0, 0, 0)
        return out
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
        float focusGlow;
        float2 zoomAnchor;
        float focusMode;
        float _pad;
        float4 toStored;
    };
    struct InteractiveParams {
        float4 slots[6];
        float4 config;
        float4 metrics;
    };
    float sdBox(float2 pos, float4 rect) {
        float2 halfSize = rect.zw * 0.5;
        float2 d = abs(pos - (rect.xy + halfSize)) - halfSize;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
    }
    float sparkHash(float2 seed, float salt) {
        return fract(sin(dot(seed, float2(12.9898, 78.233)) + salt * 41.137) * 43758.5453);
    }
    float3 rgb(texture2d<float> luma, texture2d<float> chroma, sampler s, float2 shown, float4 m) {
        float2 c0 = shown - 0.5;
        float2 uv = float2(m.x * c0.x + m.z * c0.y, m.y * c0.x + m.w * c0.y) + 0.5;
        float y = (luma.sample(s, uv).r - 16.0 / 255) * (255.0 / 219);
        float2 c = (chroma.sample(s, uv).rg - 128.0 / 255) * (255.0 / 224);
        return float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x);
    }
    fragment float4 fragmentMain(Out in [[stage_in]], texture2d<float> luma [[texture(0)]],
                                 texture2d<float> chroma [[texture(1)]], constant Params &p [[buffer(0)]],
                                 constant InteractiveParams &inter [[buffer(1)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float2 samplePos = p.zoom > 1.0001
            ? p.zoomAnchor + (in.position.xy - p.zoomAnchor) / p.zoom
            : in.position.xy;

        float2 uvOffset = float2(0.0);
        float2 chromaDispersion = float2(0.0);
        float3 addLight = float3(0.0);
        float brightBoost = 0.0;

        int impulseCount = min(int(inter.config.w + 0.5), 6);
        if (impulseCount > 0) {
            float maxRadius = max(inter.config.x, 1.0);
            float duration = max(inter.config.y, 0.01);
            int style = int(inter.config.z + 0.5);
            float scale = max(inter.metrics.x, 1.0);
            float cutoff = maxRadius * 1.35 + 80.0 * scale;

            for (int i = 0; i < impulseCount; i++) {
                float4 slot = inter.slots[i];
                float2 center = slot.xy;
                float age = slot.z;
                float strength = slot.w;
                float progress = clamp(age / duration, 0.0, 1.0);
                float2 delta = in.position.xy - center;
                float dist = length(delta);
                if (dist > cutoff) { continue; }
                float2 dir = dist > 0.001 ? delta / dist : float2(0.0);

                if (style == 0) {
                    float front = maxRadius * (1.0 - pow(1.0 - progress, 2.2));
                    float band = (28.0 + 32.0 * progress) * scale;
                    float dFront = dist - front;
                    float env = exp(-(dFront * dFront) / (2.0 * band * band));
                    float fade = smoothstep(0.0, 0.05, progress) * pow(1.0 - progress, 1.6);
                    float wave = sin(dFront * (0.17 / scale)) * env * fade * strength;
                    uvOffset += dir * (wave * 26.0 * scale) / p.size;
                    chromaDispersion += dir * (wave * 3.5 * scale) / p.size;
                    float crest = max(wave, 0.0);
                    float impact = exp(-(dist * dist) / (2.0 * pow(26.0 * scale, 2.0))) * (1.0 - smoothstep(0.0, 0.25, progress)) * strength;
                    addLight += float3(0.24, 0.30, 0.38) * crest + float3(0.30, 0.36, 0.45) * impact;
                } else if (style == 1) {
                    float front = maxRadius * (1.0 - pow(1.0 - progress, 2.0));
                    float fade = smoothstep(0.0, 0.04, progress) * pow(1.0 - progress, 1.4);
                    float width = (22.0 + 36.0 * progress) * scale;
                    float dFront = dist - front;
                    float ring = exp(-(dFront * dFront) / (2.0 * width * width)) * fade * strength;
                    float fill = (1.0 - smoothstep(0.0, max(front, 1.0), dist)) * pow(1.0 - progress, 2.2) * 0.45 * strength;
                    uvOffset -= dir * (ring * 14.0 * scale) / p.size;
                    addLight += float3(0.32, 0.36, 0.44) * ring + float3(0.18, 0.22, 0.30) * fill;
                    brightBoost += 0.45 * ring + 0.25 * fill;
                } else {
                    float microFront = maxRadius * 0.55 * (1.0 - pow(1.0 - progress, 2.2));
                    float microBand = (18.0 + 22.0 * progress) * scale;
                    float dMicro = dist - microFront;
                    float microFade = smoothstep(0.0, 0.05, progress) * pow(1.0 - progress, 1.8);
                    float microWave = sin(dMicro * (0.20 / scale)) * exp(-(dMicro * dMicro) / (2.0 * microBand * microBand)) * microFade * strength * 0.45;
                    uvOffset += dir * (microWave * 14.0 * scale) / p.size;
                    addLight += float3(0.20, 0.26, 0.36) * max(microWave, 0.0);

                    float baseFade = smoothstep(0.0, 0.05, progress) * pow(1.0 - progress, 1.35);
                    for (int j = 0; j < 14; j++) {
                        float fj = float(j);
                        float h1 = sparkHash(center, fj * 1.7 + 0.3);
                        float h2 = sparkHash(center, fj * 3.1 + 7.9);
                        float h3 = sparkHash(center, fj * 5.3 + 13.1);
                        float angle = fj * (6.2831853 / 14.0) + (h1 - 0.5) * 0.55;
                        float radial = maxRadius * (0.35 + 0.65 * h2) * (1.0 - pow(1.0 - progress, 2.4));
                        float2 radialDir = float2(cos(angle), sin(angle));
                        float2 tangentDir = float2(-radialDir.y, radialDir.x);
                        float sway = sin(progress * 9.0 + h3 * 6.2831) * (10.0 * scale);
                        float2 pos = center + radialDir * radial + tangentDir * sway + float2(0.0, 18.0 * scale * progress * progress);
                        float dSpark = length(in.position.xy - pos);
                        float sizePx = (2.6 + 2.8 * h3) * scale * (1.0 - 0.35 * progress);
                        float core = exp(-(dSpark * dSpark) / (2.0 * sizePx * sizePx));
                        float halo = exp(-(dSpark * dSpark) / (2.0 * pow(sizePx * 3.2, 2.0))) * 0.38;
                        float twinkle = 0.72 + 0.28 * sin(progress * 20.0 + h2 * 12.0);
                        int palette = j % 3;
                        float3 tint = palette == 0 ? float3(1.0, 0.85, 0.52)
                                    : (palette == 1 ? float3(1.0, 0.70, 0.82) : float3(0.58, 0.90, 1.0));
                        addLight += tint * ((core + halo) * baseFade * twinkle * strength * 0.95);
                    }
                }
            }
        }

        float2 uv = (samplePos - p.origin) / p.size + uvOffset;

        bool hasFocus = p.focusStrength > 0.001 && p.focusRect.z > 0.0 && p.focusRect.w > 0.0;
        float focusDist = hasFocus ? sdBox(in.position.xy, p.focusRect) : 1e6;
        float feather = max(p.focusFeather, 1.0);
        bool isHalo = p.focusMode > 0.5;

        // `effectMask` controls where blur/dim/desat land:
        // - backdrop mode (default): surrounding desktop outside the focused window.
        // - halo mode: inside and feathered around the focused window.
        float insideMask = hasFocus ? (1.0 - smoothstep(0.0, feather, focusDist)) * p.focusStrength : 0.0;
        float effectMask = hasFocus
            ? (isHalo ? insideMask : smoothstep(0.0, feather, focusDist) * p.focusStrength)
            : 0.0;

        // Soft ambient glow framing the active window in backdrop mode so it pops even on dark video.
        float edgeProx = hasFocus && !isHalo
            ? (1.0 - smoothstep(0.0, feather * 1.15, max(focusDist, 0.0)))
            : 0.0;
        float glowMask = edgeProx * edgeProx * p.focusStrength * p.focusGlow;

        float revealFeather = max(min(p.revealRect.z, p.revealRect.w) * 0.35, 56.0);
        float suppressReveal = hasFocus
            ? (isHalo ? insideMask : (1.0 - smoothstep(0.0, 16.0, focusDist)) * p.focusStrength)
            : 0.0;
        float revealMask = (p.revealStrength > 0.001 && p.revealRect.z > 0.0 && p.revealRect.w > 0.0)
            ? (1.0 - smoothstep(0.0, revealFeather, sdBox(in.position.xy, p.revealRect))) * p.revealStrength * (1.0 - suppressReveal)
            : 0.0;

        float blur = max(p.blur, effectMask * p.focusBlur);
        float3 color;
        if (blur > 0.01) {
            // 17-tap staggered dual-ring circular kernel: smooth bokeh without grid ghosting.
            float2 step = blur / p.size;
            color = rgb(luma, chroma, s, uv, p.toStored) * 0.16;
            // Inner ring (8 taps at radius 0.48, offset by 22.5 deg)
            const float2 inner[8] = {
                float2( 0.4435,  0.1837), float2( 0.1837,  0.4435),
                float2(-0.1837,  0.4435), float2(-0.4435,  0.1837),
                float2(-0.4435, -0.1837), float2(-0.1837, -0.4435),
                float2( 0.1837, -0.4435), float2( 0.4435, -0.1837)
            };
            // Outer ring (8 taps at radius 1.00)
            const float2 outer[8] = {
                float2( 1.0000,  0.0000), float2( 0.7071,  0.7071),
                float2( 0.0000,  1.0000), float2(-0.7071,  0.7071),
                float2(-1.0000,  0.0000), float2(-0.7071, -0.7071),
                float2( 0.0000, -1.0000), float2( 0.7071, -0.7071)
            };
            for (int i = 0; i < 8; i++) {
                color += rgb(luma, chroma, s, uv + inner[i] * step, p.toStored) * 0.065;
                color += rgb(luma, chroma, s, uv + outer[i] * step, p.toStored) * 0.04;
            }
        } else if (dot(chromaDispersion, chromaDispersion) > 1e-10) {
            color = float3(
                rgb(luma, chroma, s, uv + chromaDispersion, p.toStored).r,
                rgb(luma, chroma, s, uv, p.toStored).g,
                rgb(luma, chroma, s, uv - chromaDispersion, p.toStored).b
            );
        } else {
            color = rgb(luma, chroma, s, uv, p.toStored);
        }

        float desat = isHalo ? 0.25 : 0.35;
        float sat = p.saturation * (1.0 - desat * p.focusDim * effectMask);
        float bright = p.brightness * (1.0 - p.focusDim * effectMask) * (1.0 + p.revealLift * revealMask + 0.55 * glowMask);
        float grey = dot(color, float3(0.2126, 0.7152, 0.0722));
        color = mix(float3(grey), color, sat) * bright;
        // Subtle luminous sheen so focus glow and uncover bloom read cleanly even on dark wallpapers.
        color += float3(0.06, 0.08, 0.10) * glowMask + float3(0.05) * (p.revealLift * revealMask);
        color *= float3(1 + 0.12 * p.warmth, 1, 1 - 0.12 * p.warmth);
        color = color * (1.0 + brightBoost) + addLight;
        return float4(saturate(color), 1);
    }
    """
}
