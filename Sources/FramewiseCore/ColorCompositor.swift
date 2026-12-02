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
    var enablePostProcessing: Bool { true }
    var containsTweening: Bool { true }
    var requiredSourceTrackIDs: [NSValue]? { layers.map { NSNumber(value: $0.trackID) } }
    var passthroughTrackID: CMPersistentTrackID { kCMPersistentTrackID_Invalid }

    init(
        timeRange: CMTimeRange,
        renderSize: CGSize,
        frameRate: FrameRate,
        layers: [FramewiseRenderLayer],
        overlays: [FramewiseOverlay]
    ) {
        self.timeRange = timeRange
        self.renderSize = renderSize
        self.frameRate = frameRate
        self.layers = layers
        self.overlays = overlays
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
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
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
        guard let instruction = request.videoCompositionInstruction as? FramewiseVideoInstruction,
              let outputBuffer = request.renderContext.newPixelBuffer() else {
            request.finish(with: ColorCompositorError.invalidRequest)
            return
        }

        let bounds = CGRect(origin: .zero, size: instruction.renderSize)
        var output = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: bounds)
        let frame = instruction.frameRate.frame(for: (try? RationalTime(request.compositionTime)) ?? .zero)

        for layer in instruction.layers {
            guard let sourceBuffer = request.sourceFrame(byTrackID: layer.trackID) else { continue }
            var image = CIImage(cvPixelBuffer: sourceBuffer)
            if let color = layer.clip.colorAdjustment {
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

        ciContext.render(output, to: outputBuffer, bounds: bounds, colorSpace: CGColorSpaceCreateDeviceRGB())
        request.finish(withComposedVideoFrame: outputBuffer)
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
