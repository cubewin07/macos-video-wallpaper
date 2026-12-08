#!/usr/bin/env swift
// Renders a 4K 60fps seamless looping "Bioluminescent Midnight Tide" HEVC wallpaper
// on the GPU with Metal and writes it via VideoToolbox hardware encoding (AVAssetWriter).
// Usage: swift scripts/make-4k-wallpaper.swift [output.mp4] [--width 3840] [--height 2160] [--fps 60] [--seconds 12]

import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import Metal

struct Options {
    var outputPath = "Bioluminescent-Tide-4K.mp4"
    var width = 3840
    var height = 2160
    var fps = 60
    var seconds = 12
}

func parseOptions() -> Options {
    var options = Options()
    let args = Array(CommandLine.arguments.dropFirst())
    var index = 0
    while index < args.count {
        let arg = args[index]
        func nextInt(_ flag: String) -> Int {
            guard index + 1 < args.count, let value = Int(args[index + 1]), value > 0 else {
                fputs("Invalid integer for \(flag)\n", stderr)
                exit(1)
            }
            index += 1
            return value
        }
        switch arg {
        case "--width": options.width = nextInt(arg)
        case "--height": options.height = nextInt(arg)
        case "--fps": options.fps = nextInt(arg)
        case "--seconds": options.seconds = nextInt(arg)
        case "-h", "--help":
            print("Usage: swift scripts/make-4k-wallpaper.swift [output.mp4] [--width 3840] [--height 2160] [--fps 60] [--seconds 12]")
            exit(0)
        default:
            if arg.hasPrefix("-") {
                fputs("Unknown option: \(arg)\n", stderr)
                exit(1)
            }
            options.outputPath = arg
        }
        index += 1
    }
    return options
}

let metalSource = """
#include <metal_stdlib>
using namespace metal;

struct Out {
    float4 position [[position]];
};

vertex Out vertexMain(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    Out out;
    out.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

struct Uniforms {
    float2 resolution;
    float phase;
    float pad;
};

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float hash31(float3 p) {
    p = fract(p * float3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3(float3 p) {
    float3 i = floor(p);
    float3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    float n000 = hash31(i + float3(0, 0, 0));
    float n100 = hash31(i + float3(1, 0, 0));
    float n010 = hash31(i + float3(0, 1, 0));
    float n110 = hash31(i + float3(1, 1, 0));
    float n001 = hash31(i + float3(0, 0, 1));
    float n101 = hash31(i + float3(1, 0, 1));
    float n011 = hash31(i + float3(0, 1, 1));
    float n111 = hash31(i + float3(1, 1, 1));

    float nx00 = mix(n000, n100, f.x);
    float nx10 = mix(n010, n110, f.x);
    float nx01 = mix(n001, n101, f.x);
    float nx11 = mix(n011, n111, f.x);
    float nxy0 = mix(nx00, nx10, f.y);
    float nxy1 = mix(nx01, nx11, f.y);
    return mix(nxy0, nxy1, f.z);
}

// Periodic 3-octave FBM: orbits seamlessly every 2*pi in `t`.
float periodicFbm(float2 p, float t, float orbitRadius) {
    float value = 0.0;
    float amp = 0.55;
    float freq = 1.0;
    float harmonic = 1.0;
    for (int i = 0; i < 3; i++) {
        float ang = t * harmonic;
        float3 q = float3(
            p * freq + float2(cos(ang), sin(ang)) * (orbitRadius * 0.45),
            cos(ang + float(i) * 1.3) * orbitRadius + sin(ang) * (orbitRadius * 0.6)
        );
        value += amp * noise3(q);
        freq *= 2.05;
        amp *= 0.48;
        harmonic += 1.0;
    }
    return value;
}

// Multi-harmonic interference caustic filaments for crisp refraction contrast.
float causticField(float2 uv, float t) {
    float2 p = uv * 4.4;
    float sum = 0.0;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float ang = 0.65 * fi + 0.35;
        float2 dir = float2(cos(ang), sin(ang));
        float waveA = sin(dot(p, dir) * (2.2 + fi * 0.65) + cos(t + fi * 1.1) * 1.7 + sin(p.y * 2.1 - t * 2.0));
        float waveB = cos(dot(p.yx, float2(-dir.y, dir.x)) * (2.6 + fi * 0.4) + sin(t * 2.0 - fi) * 1.4);
        float ridge = 1.0 - abs(waveA * 0.6 + waveB * 0.4);
        sum += pow(clamp(ridge, 0.0, 1.0), 5.0);
    }
    return sum * 0.35;
}

fragment float4 fragmentMain(Out in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 px = in.position.xy;
    float2 res = u.resolution;
    float2 norm = (px - 0.5 * res) / res.y;
    float2 uv01 = px / res;
    float t = u.phase;

    // 1. Abyssal midnight ocean base gradient + vignette.
    float3 deep = mix(float3(0.012, 0.022, 0.068), float3(0.005, 0.010, 0.032), clamp(uv01.y * 1.1, 0.0, 1.0));
    float vig = 1.0 - 0.36 * dot(norm * float2(0.75, 1.0), norm * float2(0.75, 1.0));
    float3 color = deep * max(vig, 0.35);

    // 2. Domain-warped flowing bioluminescent currents.
    float warpA = periodicFbm(norm * 1.65, t, 0.85);
    float warpB = periodicFbm(norm * 2.10 + float2(warpA * 1.35, -warpA * 0.95), t, 1.15);
    float ribbon = periodicFbm(norm * 1.45 + float2(warpA, warpB) * 1.45, t, 0.95);

    float cyanBand = smoothstep(0.32, 0.82, ribbon);
    float violetBand = smoothstep(0.40, 0.86, warpB);
    color += float3(0.02, 0.24, 0.36) * pow(cyanBand, 1.4);
    color += float3(0.06, 0.56, 0.66) * pow(cyanBand, 3.0) * 0.65;
    color += float3(0.16, 0.08, 0.34) * pow(violetBand, 2.1) * 0.65;

    // 3. Flowing silk aurora arcs sweeping gracefully through the center.
    for (int k = 0; k < 3; k++) {
        float fk = float(k);
        float centerLine = 0.14 * sin(norm.x * (2.6 + fk * 0.8) + t + fk * 2.1)
                         + 0.07 * cos(norm.x * 4.2 - t * 2.0 + fk * 1.4)
                         + (fk - 1.0) * 0.18;
        float distArc = abs(norm.y - centerLine - (warpA - 0.5) * 0.28);
        float glow = exp(-distArc * distArc * (26.0 + fk * 10.0));
        float crest = smoothstep(0.055, 0.0, distArc) * (0.45 + 0.55 * sin(norm.x * 3.0 + t * (1.0 + fk) + fk));
        float3 arcColor = k == 0 ? float3(0.10, 0.72, 0.88)
                        : (k == 1 ? float3(0.32, 0.45, 0.96) : float3(0.18, 0.88, 0.68));
        color += arcColor * (glow * 0.22 + max(crest, 0.0) * 0.28);
    }

    // 4. Crisp bioluminescent caustic filaments (maximizes water-ripple refraction detail).
    float2 causticUV = norm + float2(warpA - 0.5, warpB - 0.5) * 0.16;
    float caustics = causticField(causticUV, t);
    float causticMask = 0.28 + 0.72 * cyanBand;
    color += float3(0.14, 0.68, 0.86) * (caustics * causticMask * 0.58);
    color += float3(0.85, 0.62, 0.28) * (pow(caustics, 2.2) * pow(violetBand, 1.5) * 0.55);

    // 5. Gently orbiting bioluminescent plankton motes on tiled grid.
    float2 cellGrid = px / (res.y * 0.095);
    float2 cellID = floor(cellGrid);
    float2 cellUV = fract(cellGrid) - 0.5;
    float r1 = hash21(cellID);
    if (r1 > 0.42) {
        float r2 = hash21(cellID + 19.3);
        float r3 = hash21(cellID + 71.7);
        float freqX = floor(1.0 + r2 * 2.0);
        float freqY = floor(1.0 + r3 * 2.0);
        float2 offset = float2(
            0.22 * cos(t * freqX + r2 * 6.28318),
            0.22 * sin(t * freqY + r3 * 6.28318)
        );
        float d = length(cellUV - offset);
        float pulse = 0.55 + 0.45 * sin(t * floor(2.0 + r1 * 3.0) + r3 * 6.28318);
        float core = exp(-d * d * (95.0 + 90.0 * r2));
        float halo = exp(-d * d * 18.0) * 0.22;
        float3 moteTint = r3 > 0.72 ? float3(1.0, 0.80, 0.45) : float3(0.38, 0.92, 1.0);
        color += moteTint * ((core + halo) * pulse * 0.65);
    }

    // Filmic soft shoulder + subtle dither to keep 8-bit darks smooth.
    color = color / (1.0 + 0.22 * color);
    color += (hash21(px + float2(t * 17.0, t * 31.0)) - 0.5) / 255.0;
    return float4(clamp(color, 0.0, 1.0), 1.0);
}
"""

struct Uniforms {
    var resolution: SIMD2<Float>
    var phase: Float
    var pad: Float = 0
}

func run() throws {
    let options = parseOptions()
    let totalFrames = options.fps * options.seconds
    let outputURL = URL(fileURLWithPath: options.outputPath).standardizedFileURL

    guard let device = MTLCreateSystemDefaultDevice(),
          let queue = device.makeCommandQueue() else {
        fatalError("Metal device unavailable")
    }
    let library = try device.makeLibrary(source: metalSource, options: nil)
    let pipelineDesc = MTLRenderPipelineDescriptor()
    pipelineDesc.vertexFunction = library.makeFunction(name: "vertexMain")
    pipelineDesc.fragmentFunction = library.makeFunction(name: "fragmentMain")
    pipelineDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
    let pipeline = try device.makeRenderPipelineState(descriptor: pipelineDesc)

    var cache: CVMetalTextureCache?
    let cacheStatus = CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
    guard cacheStatus == kCVReturnSuccess, let textureCache = cache else {
        fatalError("Failed to create CVMetalTextureCache (\(cacheStatus))")
    }

    let files = FileManager.default
    try files.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    if files.fileExists(atPath: outputURL.path) {
        try files.removeItem(at: outputURL)
    }

    let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.hevc,
        AVVideoWidthKey: options.width,
        AVVideoHeightKey: options.height,
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 22_000_000,
            AVVideoExpectedSourceFrameRateKey: options.fps,
            AVVideoMaxKeyFrameIntervalKey: options.fps,
            AVVideoAllowFrameReorderingKey: true,
        ],
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    input.expectsMediaDataInRealTime = false

    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: options.width,
            kCVPixelBufferHeightKey as String: options.height,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
    )

    guard writer.canAdd(input) else { fatalError("Cannot add video writer input") }
    writer.add(input)
    guard writer.startWriting() else {
        fatalError("Failed to start writing: \(writer.error?.localizedDescription ?? "unknown")")
    }
    writer.startSession(atSourceTime: .zero)

    let started = Date()
    print("Rendering \(options.width)x\(options.height) @ \(options.fps) fps (\(totalFrames) frames, \(options.seconds)s loop) -> \(outputURL.path)")

    for frameIndex in 0..<totalFrames {
        while !input.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.002)
        }
        guard let pool = adaptor.pixelBufferPool else {
            fatalError("Pixel buffer pool missing")
        }
        var maybeBuffer: CVPixelBuffer?
        let poolResult = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &maybeBuffer)
        guard poolResult == kCVReturnSuccess, let pixelBuffer = maybeBuffer else {
            fatalError("Failed to allocate pixel buffer (\(poolResult))")
        }

        var maybeTexture: CVMetalTexture?
        let texResult = CVMetalTextureCacheCreateTextureFromImage(
            nil, textureCache, pixelBuffer, nil, .bgra8Unorm, options.width, options.height, 0, &maybeTexture
        )
        guard texResult == kCVReturnSuccess,
              let cvTex = maybeTexture,
              let mtlTexture = CVMetalTextureGetTexture(cvTex),
              let commands = queue.makeCommandBuffer() else {
            fatalError("Failed to create Metal command buffer or texture")
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = mtlTexture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else {
            fatalError("Failed to create render encoder")
        }
        var uniforms = Uniforms(
            resolution: SIMD2(Float(options.width), Float(options.height)),
            phase: Float(Double(frameIndex) / Double(totalFrames) * 2.0 * Double.pi)
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()

        let pts = CMTime(value: CMTimeValue(frameIndex), timescale: CMTimeScale(options.fps))
        guard adaptor.append(pixelBuffer, withPresentationTime: pts) else {
            fatalError("Append failed at frame \(frameIndex): \(writer.error?.localizedDescription ?? "unknown")")
        }
        if (frameIndex + 1) % options.fps == 0 || frameIndex + 1 == totalFrames {
            let pct = Int(Double(frameIndex + 1) / Double(totalFrames) * 100)
            print("  \(frameIndex + 1)/\(totalFrames) frames (\(pct)%)")
        }
    }

    input.markAsFinished()
    let group = DispatchGroup()
    group.enter()
    writer.finishWriting { group.leave() }
    group.wait()

    if writer.status != .completed {
        fatalError("Writer failed: \(writer.error?.localizedDescription ?? "unknown")")
    }
    let attrs = try files.attributesOfItem(atPath: outputURL.path)
    let bytes = (attrs[.size] as? NSNumber)?.int64Value ?? 0
    let mb = String(format: "%.1f", Double(bytes) / 1_048_576.0)
    let elapsed = String(format: "%.1f", Date().timeIntervalSince(started))
    print("Done in \(elapsed)s: \(outputURL.path) (\(mb) MB)")
}

do {
    try run()
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
