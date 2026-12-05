import AVFoundation
import CoreImage
import CoreVideo
import Foundation

struct FramewiseRenderLayer {
    let trackID: CMPersistentTrackID
    let clip: TimelineClip
    let transform: CGAffineTransform
    let cropRect: CGRect
}

struct FramewiseOverlay {
    let startFrame: Int64
    let endFrame: Int64
    let frame: CGRect
    let image: CGImage
}

final class FramewiseVideoInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    let timeRange: CMTimeRange
    let renderSize: CGSize
    let frameRate: FrameRate
    let layers: [FramewiseRenderLayer]
    let overlays: [FramewiseOverlay]
    let appliesColorAdjustments: Bool
    var enablePostProcessing: Bool { true }
    var containsTweening: Bool { true }
    var requiredSourceTrackIDs: [NSValue]? { layers.map { NSNumber(value: $0.trackID) } }
    var passthroughTrackID: CMPersistentTrackID { kCMPersistentTrackID_Invalid }

    init(
        timeRange: CMTimeRange,
        renderSize: CGSize,
        frameRate: FrameRate,
        layers: [FramewiseRenderLayer],
        overlays: [FramewiseOverlay],
        appliesColorAdjustments: Bool = true
    ) {
        self.timeRange = timeRange
        self.renderSize = renderSize
        self.frameRate = frameRate
        self.layers = layers
        self.overlays = overlays
        self.appliesColorAdjustments = appliesColorAdjustments
    }
}

private final class CompositionRequestBox: @unchecked Sendable {
    let request: AVAsynchronousVideoCompositionRequest
    init(_ request: AVAsynchronousVideoCompositionRequest) { self.request = request }
}

/// GPU-backed compositor used when a clip has a color adjustment. It keeps
/// transforms, crops, opacity fades, track order, preview, and export in one path.
final class FramewiseVideoCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let renderQueue = DispatchQueue(label: "com.framewise.video-compositor", qos: .userInteractive)
    private static let outputColorSpace = CGColorSpace(name: CGColorSpace.itur_709)!
    private let ciContext = CIContext(options: [
        .workingColorSpace: FramewiseVideoCompositor.outputColorSpace,
        .outputColorSpace: FramewiseVideoCompositor.outputColorSpace,
        .cacheIntermediates: false
    ])
    var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: String]()
        ]
    }

    var supportsWideColorSourceFrames: Bool { false }
    var supportsHDRSourceFrames: Bool { false }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        let box = CompositionRequestBox(request)
        renderQueue.async { [self, box] in
            render(box.request)
        }
    }

    func startVideoCompositionRequest(_ asyncVideoCompositionRequest: AVAsynchronousVideoCompositionRequest) {
        startRequest(asyncVideoCompositionRequest)
    }

    func cancelAllPendingVideoCompositionRequests() {
        renderQueue.sync(flags: .barrier) {}
    }

    private func render(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? FramewiseVideoInstruction else {
            request.finish(with: ColorCompositorError.invalidRequest)
            return
        }

        let bounds = CGRect(origin: .zero, size: instruction.renderSize)
        let frame = instruction.frameRate.frame(for: (try? RationalTime(request.compositionTime)) ?? .zero)

        // Keep an untouched, full-frame shot on AVFoundation's native pixel path
        // even when another shot in the sequence needs the color compositor. This
        // prevents color-space conversion from shifting neutral neighboring shots.
        if instruction.overlays.allSatisfy({ frame < $0.startFrame || frame >= $0.endFrame }),
           let layer = instruction.layers.last,
           layer.transform.isIdentity,
           layer.cropRect == bounds,
           abs(effectiveOpacity(of: layer.clip, at: frame) - 1) < 0.0001,
           let sourceBuffer = request.sourceFrame(byTrackID: layer.trackID),
           CVPixelBufferGetWidth(sourceBuffer) == Int(instruction.renderSize.width.rounded()),
           CVPixelBufferGetHeight(sourceBuffer) == Int(instruction.renderSize.height.rounded()),
           !hasActiveGrade(on: layer.clip, instruction: instruction) {
            request.finish(withComposedVideoFrame: sourceBuffer)
            return
        }

        guard let outputBuffer = request.renderContext.newPixelBuffer() else {
            request.finish(with: ColorCompositorError.invalidRequest)
            return
        }
        var output = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: bounds)

        for layer in instruction.layers {
            guard let sourceBuffer = request.sourceFrame(byTrackID: layer.trackID) else { continue }
            var image = CIImage(cvPixelBuffer: sourceBuffer)
            if instruction.appliesColorAdjustments, let color = layer.clip.colorAdjustment {
                image = applyColor(color, to: image)
            }
            image = image.transformed(by: layer.transform).cropped(to: bounds)
            let videoAdjustment = layer.clip.videoAdjustment ?? VideoAdjustment()
            if videoAdjustment.cropLeft > 0 || videoAdjustment.cropTop > 0
                || videoAdjustment.cropRight > 0 || videoAdjustment.cropBottom > 0 {
                image = image.cropped(to: layer.cropRect)
            }
            let opacity = effectiveOpacity(of: layer.clip, at: frame)
            if opacity < 0.9999 {
                let alpha = CIFilter(name: "CIColorMatrix")!
                alpha.setValue(image, forKey: kCIInputImageKey)
                alpha.setValue(CIVector(x: 0, y: 0, z: 0, w: opacity), forKey: "inputAVector")
                image = alpha.outputImage ?? image
            }
            output = image.composited(over: output)
        }

        for overlay in instruction.overlays where overlay.startFrame <= frame && frame < overlay.endFrame {
            let image = CIImage(cgImage: overlay.image)
            let sourceBounds = image.extent
            let scaled = image.transformed(by: CGAffineTransform(
                scaleX: overlay.frame.width / max(1, sourceBounds.width),
                y: overlay.frame.height / max(1, sourceBounds.height)
            ))
            let positioned = scaled.transformed(by: CGAffineTransform(translationX: overlay.frame.minX, y: overlay.frame.minY))
            output = positioned.composited(over: output)
        }

        ciContext.render(output, to: outputBuffer, bounds: bounds, colorSpace: Self.outputColorSpace)
        CVBufferSetAttachment(
            outputBuffer,
            kCVImageBufferColorPrimariesKey,
            kCVImageBufferColorPrimaries_ITU_R_709_2,
            .shouldPropagate
        )
        CVBufferSetAttachment(
            outputBuffer,
            kCVImageBufferTransferFunctionKey,
            kCVImageBufferTransferFunction_ITU_R_709_2,
            .shouldPropagate
        )
        CVBufferSetAttachment(
            outputBuffer,
            kCVImageBufferYCbCrMatrixKey,
            kCVImageBufferYCbCrMatrix_ITU_R_709_2,
            .shouldPropagate
        )
        request.finish(withComposedVideoFrame: outputBuffer)
    }

    private func hasActiveGrade(on clip: TimelineClip, instruction: FramewiseVideoInstruction) -> Bool {
        guard instruction.appliesColorAdjustments, let adjustment = clip.colorAdjustment else { return false }
        return abs(adjustment.temperature) > 0.0001
            || abs(adjustment.tint) > 0.0001
            || abs(adjustment.exposureEV) > 0.0001
            || adjustment.highlightRecovery > 0.0001
            || adjustment.shadowLift > 0.0001
            || abs(adjustment.contrast - 1) > 0.0001
            || abs(adjustment.saturation - 1) > 0.0001
            || ColorCubeCache.hasNonIdentityGrade(adjustment)
    }

    private func applyColor(_ adjustment: ColorAdjustment, to image: CIImage) -> CIImage {
        var result = image
        if abs(adjustment.temperature) > 0.0001 || abs(adjustment.tint) > 0.0001 {
            let whiteBalance = CIFilter(name: "CITemperatureAndTint")!
            whiteBalance.setValue(result, forKey: kCIInputImageKey)
            whiteBalance.setValue(CIVector(x: 6_500, y: 0), forKey: "inputNeutral")
            whiteBalance.setValue(
                CIVector(x: 6_500 + adjustment.temperature, y: adjustment.tint),
                forKey: "inputTargetNeutral"
            )
            result = whiteBalance.outputImage ?? result
        }
        if abs(adjustment.exposureEV) > 0.0001 {
            let exposure = CIFilter(name: "CIExposureAdjust")!
            exposure.setValue(result, forKey: kCIInputImageKey)
            exposure.setValue(adjustment.exposureEV, forKey: kCIInputEVKey)
            result = exposure.outputImage ?? result
        }
        if adjustment.highlightRecovery > 0.0001 || adjustment.shadowLift > 0.0001 {
            let highlightsAndShadows = CIFilter(name: "CIHighlightShadowAdjust")!
            highlightsAndShadows.setValue(result, forKey: kCIInputImageKey)
            highlightsAndShadows.setValue(1 - adjustment.highlightRecovery, forKey: "inputHighlightAmount")
            highlightsAndShadows.setValue(adjustment.shadowLift, forKey: "inputShadowAmount")
            result = highlightsAndShadows.outputImage ?? result
        }
        if abs(adjustment.contrast - 1) > 0.0001 || abs(adjustment.saturation - 1) > 0.0001 {
            let controls = CIFilter(name: "CIColorControls")!
            controls.setValue(result, forKey: kCIInputImageKey)
            controls.setValue(adjustment.contrast, forKey: kCIInputContrastKey)
            controls.setValue(adjustment.saturation, forKey: kCIInputSaturationKey)
            controls.setValue(0, forKey: kCIInputBrightnessKey)
            result = controls.outputImage ?? result
        }
        if ColorCubeCache.hasNonIdentityGrade(adjustment),
           let cubeData = ColorCubeCache.data(for: adjustment) {
            let cube = CIFilter(name: "CIColorCube")!
            cube.setValue(result, forKey: kCIInputImageKey)
            cube.setValue(ColorCubeCache.dimension, forKey: "inputCubeDimension")
            cube.setValue(cubeData, forKey: "inputCubeData")
            result = cube.outputImage ?? result
        }
        return result
    }

    private func effectiveOpacity(of clip: TimelineClip, at frame: Int64) -> Double {
        let opacity = clip.videoAdjustment?.opacity ?? 1
        var fadeFactor = 1.0
        if let fadeIn = clip.videoFadeInFrames, fadeIn > 0 {
            fadeFactor = min(fadeFactor, min(1, max(0, Double(frame - clip.timelineStartFrame) / Double(fadeIn))))
        }
        if let fadeOut = clip.videoFadeOutFrames, fadeOut > 0 {
            fadeFactor = min(fadeFactor, min(1, max(0, Double(clip.timelineEndFrame - frame) / Double(fadeOut))))
        }
        return opacity * fadeFactor
    }
}

private enum ColorCompositorError: Error {
    case invalidRequest
}

/// Cached small 3D LUTs keep interactive preview work bounded while applying the
/// same primary wheels and RGB/master curves to every rendered frame.
private final class ColorCubeCache: @unchecked Sendable {
    static let dimension = 17
    private static let shared = ColorCubeCache()

    private struct Key: Encodable {
        let wheels: [ColorWheelAdjustment]
        let curves: ColorCurveSet
    }

    private let lock = NSLock()
    private var values: [String: Data] = [:]
    private let encoder = JSONEncoder()

    private init() { encoder.outputFormatting = [.sortedKeys] }

    static func hasNonIdentityGrade(_ adjustment: ColorAdjustment) -> Bool {
        adjustment.liftWheel != .neutral || adjustment.gammaWheel != .neutral
            || adjustment.gainWheel != .neutral || adjustment.offsetWheel != .neutral
            || !adjustment.curves.master.isEmpty || !adjustment.curves.red.isEmpty
            || !adjustment.curves.green.isEmpty || !adjustment.curves.blue.isEmpty
    }

    static func data(for adjustment: ColorAdjustment) -> Data? { shared.cachedData(for: adjustment) }

    private func cachedData(for adjustment: ColorAdjustment) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        let cacheKey = Key(
            wheels: [adjustment.liftWheel, adjustment.gammaWheel, adjustment.gainWheel, adjustment.offsetWheel],
            curves: adjustment.curves
        )
        guard let keyData = try? encoder.encode(cacheKey),
              let key = String(data: keyData, encoding: .utf8) else { return nil }
        if let cached = values[key] { return cached }

        let data = Self.buildCube(adjustment)
        if values.count >= 128 { values.removeAll(keepingCapacity: true) }
        values[key] = data
        return data
    }

    private static func buildCube(_ adjustment: ColorAdjustment) -> Data {
        var samples: [Float] = []
        samples.reserveCapacity(dimension * dimension * dimension * 4)
        let lift = adjustment.liftWheel
        let gamma = adjustment.gammaWheel
        let gain = adjustment.gainWheel
        let offset = adjustment.offsetWheel

        for blueIndex in 0..<dimension {
            for greenIndex in 0..<dimension {
                for redIndex in 0..<dimension {
                    let red = Double(redIndex) / Double(dimension - 1)
                    let green = Double(greenIndex) / Double(dimension - 1)
                    let blue = Double(blueIndex) / Double(dimension - 1)
                    let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
                    let shadows = pow(1 - luminance, 2)
                    let midtones = max(0, 1 - pow(2 * luminance - 1, 2))
                    let highlights = pow(luminance, 2)

                    func chroma(_ wheel: ColorWheelAdjustment) -> (Double, Double, Double) {
                        (
                            wheel.x - wheel.y * 0.5,
                            -wheel.x * 0.5 - wheel.y * 0.5,
                            -wheel.x * 0.5 + wheel.y
                        )
                    }
                    let liftColor = chroma(lift)
                    let gammaColor = chroma(gamma)
                    let gainColor = chroma(gain)
                    let offsetColor = chroma(offset)
                    let liftAmount = shadows * 0.16
                    let gammaAmount = midtones * 0.14
                    let gainAmount = highlights * 0.16

                    let adjustedRed = red
                        + liftAmount * (liftColor.0 + lift.luminance)
                        + gammaAmount * (gammaColor.0 + gamma.luminance)
                        + gainAmount * (gainColor.0 + gain.luminance)
                        + 0.16 * (offsetColor.0 + offset.luminance)
                    let adjustedGreen = green
                        + liftAmount * (liftColor.1 + lift.luminance)
                        + gammaAmount * (gammaColor.1 + gamma.luminance)
                        + gainAmount * (gainColor.1 + gain.luminance)
                        + 0.16 * (offsetColor.1 + offset.luminance)
                    let adjustedBlue = blue
                        + liftAmount * (liftColor.2 + lift.luminance)
                        + gammaAmount * (gammaColor.2 + gamma.luminance)
                        + gainAmount * (gainColor.2 + gain.luminance)
                        + 0.16 * (offsetColor.2 + offset.luminance)

                    let curvedRed = evaluate(adjustedRed, on: adjustment.curves.master)
                    let curvedGreen = evaluate(adjustedGreen, on: adjustment.curves.master)
                    let curvedBlue = evaluate(adjustedBlue, on: adjustment.curves.master)
                    samples.append(Float(evaluate(curvedRed, on: adjustment.curves.red)))
                    samples.append(Float(evaluate(curvedGreen, on: adjustment.curves.green)))
                    samples.append(Float(evaluate(curvedBlue, on: adjustment.curves.blue)))
                    samples.append(1)
                }
            }
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    private static func evaluate(_ input: Double, on points: [ColorCurvePoint]) -> Double {
        let value = min(1, max(0, input))
        guard points.count >= 2 else { return value }
        if value <= points[0].x { return min(1, max(0, points[0].y)) }
        for (left, right) in zip(points, points.dropFirst()) where value <= right.x {
            let width = right.x - left.x
            guard width > 0 else { return min(1, max(0, right.y)) }
            let fraction = (value - left.x) / width
            return min(1, max(0, left.y + (right.y - left.y) * fraction))
        }
        return min(1, max(0, points[points.count - 1].y))
    }
}

/// Small, normalized scope buffers derived from one real source frame.
public struct FramewiseVideoScopes: Sendable {
    public let waveform: [Float]
    public let histogram: [Float]
    public let vectorscope: [Float]
    public let rgbParade: [Float]
    public let waveformWidth: Int
    public let waveformHeight: Int
    public let histogramBins: Int
    public let vectorscopeSize: Int
    public let paradeWidth: Int
    public let paradeHeight: Int

    public init(
        waveform: [Float], histogram: [Float], vectorscope: [Float], rgbParade: [Float],
        waveformWidth: Int, waveformHeight: Int, histogramBins: Int, vectorscopeSize: Int,
        paradeWidth: Int, paradeHeight: Int
    ) {
        self.waveform = waveform
        self.histogram = histogram
        self.vectorscope = vectorscope
        self.rgbParade = rgbParade
        self.waveformWidth = waveformWidth
        self.waveformHeight = waveformHeight
        self.histogramBins = histogramBins
        self.vectorscopeSize = vectorscopeSize
        self.paradeWidth = paradeWidth
        self.paradeHeight = paradeHeight
    }
}

/// Produces lightweight scopes from the current frame after the same grade used by
/// the program compositor. The reduced 256-pixel input bounds CPU and memory use.
public final class FramewiseColorScopeAnalyzer: @unchecked Sendable {
    public static let shared = FramewiseColorScopeAnalyzer()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private init() {}

    public func analyze(frame: CGImage, adjustment: ColorAdjustment) -> FramewiseVideoScopes? {
        var image = CIImage(cgImage: frame)
        if abs(adjustment.temperature) > 0.0001 || abs(adjustment.tint) > 0.0001 {
            let filter = CIFilter(name: "CITemperatureAndTint")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: 6_500, y: 0), forKey: "inputNeutral")
            filter.setValue(CIVector(x: 6_500 + adjustment.temperature, y: adjustment.tint), forKey: "inputTargetNeutral")
            image = filter.outputImage ?? image
        }
        if abs(adjustment.exposureEV) > 0.0001 {
            let filter = CIFilter(name: "CIExposureAdjust")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(adjustment.exposureEV, forKey: kCIInputEVKey)
            image = filter.outputImage ?? image
        }
        if adjustment.highlightRecovery > 0.0001 || adjustment.shadowLift > 0.0001 {
            let filter = CIFilter(name: "CIHighlightShadowAdjust")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(1 - adjustment.highlightRecovery, forKey: "inputHighlightAmount")
            filter.setValue(adjustment.shadowLift, forKey: "inputShadowAmount")
            image = filter.outputImage ?? image
        }
        if abs(adjustment.contrast - 1) > 0.0001 || abs(adjustment.saturation - 1) > 0.0001 {
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(adjustment.contrast, forKey: kCIInputContrastKey)
            filter.setValue(adjustment.saturation, forKey: kCIInputSaturationKey)
            filter.setValue(0, forKey: kCIInputBrightnessKey)
            image = filter.outputImage ?? image
        }
        if ColorCubeCache.hasNonIdentityGrade(adjustment), let data = ColorCubeCache.data(for: adjustment) {
            let filter = CIFilter(name: "CIColorCube")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(ColorCubeCache.dimension, forKey: "inputCubeDimension")
            filter.setValue(data, forKey: "inputCubeData")
            image = filter.outputImage ?? image
        }
        let extent = image.extent.integral
        guard extent.width > 0, extent.height > 0,
              let graded = context.createCGImage(image, from: extent) else { return nil }
        return makeScopes(from: graded)
    }

    private func makeScopes(from image: CGImage) -> FramewiseVideoScopes? {
        let width = image.width
        let height = image.height
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var rgba = [UInt8](repeating: 0, count: height * bytesPerRow)
        let drawn = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: bytesPerRow, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }

        let waveformWidth = 96, waveformHeight = 48
        let histogramBins = 64, vectorscopeSize = 64
        let paradeWidth = 64, paradeHeight = 40
        var waveform = [Float](repeating: 0, count: waveformWidth * waveformHeight)
        var histogram = [Float](repeating: 0, count: histogramBins)
        var vectorscope = [Float](repeating: 0, count: vectorscopeSize * vectorscopeSize)
        var parade = [Float](repeating: 0, count: 3 * paradeWidth * paradeHeight)

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let red = Float(rgba[offset]) / 255
                let green = Float(rgba[offset + 1]) / 255
                let blue = Float(rgba[offset + 2]) / 255
                let luma = min(1, max(0, 0.2126 * red + 0.7152 * green + 0.0722 * blue))
                let wx = min(waveformWidth - 1, x * waveformWidth / width)
                let wy = min(waveformHeight - 1, Int((1 - luma) * Float(waveformHeight - 1)))
                waveform[wy * waveformWidth + wx] += 1
                histogram[min(histogramBins - 1, Int(luma * Float(histogramBins)))] += 1
                let u = min(vectorscopeSize - 1, max(0, Int((0.5 + (blue - luma) * 0.85) * Float(vectorscopeSize - 1))))
                let v = min(vectorscopeSize - 1, max(0, Int((0.5 + (red - luma) * 0.85) * Float(vectorscopeSize - 1))))
                vectorscope[v * vectorscopeSize + u] += 1
                for (channel, value) in [red, green, blue].enumerated() {
                    let px = min(paradeWidth - 1, x * paradeWidth / width)
                    let py = min(paradeHeight - 1, Int((1 - value) * Float(paradeHeight - 1)))
                    parade[channel * paradeWidth * paradeHeight + py * paradeWidth + px] += 1
                }
            }
        }

        func normalize(_ values: inout [Float]) {
            let maximum = values.max() ?? 0
            guard maximum > 0 else { return }
            for index in values.indices { values[index] /= maximum }
        }
        normalize(&waveform)
        normalize(&histogram)
        normalize(&vectorscope)
        for channel in 0..<3 {
            let start = channel * paradeWidth * paradeHeight
            var values = Array(parade[start..<(start + paradeWidth * paradeHeight)])
            normalize(&values)
            parade.replaceSubrange(start..<(start + values.count), with: values)
        }
        return FramewiseVideoScopes(
            waveform: waveform, histogram: histogram, vectorscope: vectorscope, rgbParade: parade,
            waveformWidth: waveformWidth, waveformHeight: waveformHeight,
            histogramBins: histogramBins, vectorscopeSize: vectorscopeSize,
            paradeWidth: paradeWidth, paradeHeight: paradeHeight
        )
    }
}
