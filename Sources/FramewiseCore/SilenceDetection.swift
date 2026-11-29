import AVFoundation
import AudioToolbox
import CoreMedia
import Foundation

public struct SilenceDetectionSettings: Hashable, Sendable {
    public var thresholdDBFS: Double
    public var minimumDurationSeconds: Double
    public var edgePaddingSeconds: Double

    public init(thresholdDBFS: Double = -42, minimumDurationSeconds: Double = 0.6, edgePaddingSeconds: Double = 0.08) {
        self.thresholdDBFS = thresholdDBFS
        self.minimumDurationSeconds = minimumDurationSeconds
        self.edgePaddingSeconds = edgePaddingSeconds
    }

    public var isValid: Bool {
        thresholdDBFS.isFinite && (-60 ... -24).contains(thresholdDBFS)
            && minimumDurationSeconds.isFinite && (0.2 ... 3).contains(minimumDurationSeconds)
            && edgePaddingSeconds.isFinite && (0 ... 0.5).contains(edgePaddingSeconds)
    }
}

public struct SilenceRegion: Identifiable, Hashable, Sendable {
    public var id: UUID
    /// Time relative to the beginning of the analyzed source range.
    public var start: RationalTime
    public var end: RationalTime
    public var averageLevelDBFS: Double

    public init(id: UUID = UUID(), start: RationalTime, end: RationalTime, averageLevelDBFS: Double) {
        self.id = id
        self.start = start
        self.end = end
        self.averageLevelDBFS = averageLevelDBFS
    }

    /// Converts a relative source interval to a conservative half-open project-frame range.
    /// The start rounds inward to the next frame and the end rounds inward to the prior frame.
    public func timelineFrameRange(startingAt timelineStartFrame: Int64, frameRate: FrameRate) -> Range<Int64>? {
        guard timelineStartFrame >= 0, start.seconds.isFinite, end.seconds.isFinite,
              start.seconds >= 0, end.seconds > start.seconds else { return nil }
        let rawStart = start.seconds * frameRate.framesPerSecond
        let rawEnd = end.seconds * frameRate.framesPerSecond
        guard rawStart.isFinite, rawEnd.isFinite,
              rawStart < Double(Int64.max), rawEnd < Double(Int64.max) else { return nil }
        let startOffset = Int64(ceil(rawStart))
        let endOffset = Int64(floor(rawEnd))
        guard endOffset > startOffset else { return nil }
        guard startOffset <= Int64.max - timelineStartFrame,
              endOffset <= Int64.max - timelineStartFrame else { return nil }
        return (timelineStartFrame + startOffset)..<(timelineStartFrame + endOffset)
    }
}

public enum SilenceDetectionError: Error, LocalizedError {
    case invalidRange
    case invalidSettings
    case noAudioTrack(String)
    case sampleReadFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidRange: "The selected audio range is invalid."
        case .invalidSettings: "The quiet level and minimum pause settings are outside the supported range."
        case .noAudioTrack(let name): "No audio track is available for silence detection in \(name)."
        case .sampleReadFailed(let name): "Audio samples could not be analyzed in \(name)."
        }
    }
}

public enum SilenceDetector {
    public static let analysisSampleRate = 48_000.0
    public static let samplesPerWindow = 480
    public static let windowDurationSeconds = Double(samplesPerWindow) / analysisSampleRate

    /// Finds quiet stretches in normalized RMS windows. This pure function makes the
    /// threshold and duration behavior deterministic and independently testable.
    public static func regions(
        from rmsWindows: [Float],
        windowDurationSeconds: Double = windowDurationSeconds,
        settings: SilenceDetectionSettings = SilenceDetectionSettings()
    ) -> [SilenceRegion] {
        guard settings.isValid, windowDurationSeconds.isFinite, windowDurationSeconds > 0,
              !rmsWindows.isEmpty else { return [] }
        let threshold = pow(10, settings.thresholdDBFS / 20)
        var output: [SilenceRegion] = []
        var quietStart: Int?
        var squareSum = 0.0
        var quietCount = 0

        func appendRegion(endingAt endIndex: Int) {
            guard let startIndex = quietStart else { return }
            defer {
                quietStart = nil
                squareSum = 0
                quietCount = 0
            }
            let rawStart = Double(startIndex) * windowDurationSeconds
            let rawEnd = Double(endIndex) * windowDurationSeconds
            guard rawEnd - rawStart >= settings.minimumDurationSeconds else { return }
            let startSeconds = rawStart + settings.edgePaddingSeconds
            let endSeconds = rawEnd - settings.edgePaddingSeconds
            guard endSeconds > startSeconds else { return }
            let averageRMS = sqrt(squareSum / Double(max(quietCount, 1)))
            let averageDBFS = averageRMS > 0 ? max(-120, 20 * log10(averageRMS)) : -120
            output.append(SilenceRegion(
                start: rationalTime(seconds: startSeconds),
                end: rationalTime(seconds: endSeconds),
                averageLevelDBFS: averageDBFS
            ))
        }

        for index in 0 ... rmsWindows.count {
            let isQuiet: Bool
            if index < rmsWindows.count {
                let rms = rmsWindows[index]
                isQuiet = rms.isFinite && rms >= 0 && Double(rms) <= threshold
            } else {
                isQuiet = false
            }
            if isQuiet {
                if quietStart == nil { quietStart = index }
                let rms = Double(max(0, rmsWindows[index]))
                squareSum += rms * rms
                quietCount += 1
            } else {
                appendRegion(endingAt: index)
            }
        }
        return output
    }

    /// Streams mono 48 kHz PCM from only the selected source range, then returns
    /// conservative quiet regions relative to that range. No audio is retained.
    public static func detect(
        url: URL,
        sourceRange: CMTimeRange,
        settings: SilenceDetectionSettings = SilenceDetectionSettings()
    ) async throws -> [SilenceRegion] {
        guard sourceRange.start.isNumeric, sourceRange.duration.isNumeric,
              sourceRange.start.seconds >= 0, sourceRange.duration.seconds > 0 else {
            throw SilenceDetectionError.invalidRange
        }
        guard settings.isValid else { throw SilenceDetectionError.invalidSettings }
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        guard let audioTrack = tracks.first(where: { $0.mediaType == .audio }) else {
            throw SilenceDetectionError.noAudioTrack(url.lastPathComponent)
        }

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = sourceRange
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: analysisSampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw SilenceDetectionError.sampleReadFailed(url.lastPathComponent) }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? SilenceDetectionError.sampleReadFailed(url.lastPathComponent) }

        var levels: [Float] = []
        var squareSum = 0.0
        var sampleCount = 0
        while let sampleBuffer = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                throw CancellationError()
            }
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            let byteCount = CMBlockBufferGetDataLength(blockBuffer)
            guard byteCount >= MemoryLayout<Float>.size else { continue }
            var bytes = Data(count: byteCount)
            let copyStatus = bytes.withUnsafeMutableBytes { destination in
                guard let baseAddress = destination.baseAddress else { return kCMBlockBufferBadCustomBlockSourceErr }
                return CMBlockBufferCopyDataBytes(
                    blockBuffer,
                    atOffset: 0,
                    dataLength: byteCount,
                    destination: baseAddress
                )
            }
            guard copyStatus == kCMBlockBufferNoErr else {
                throw SilenceDetectionError.sampleReadFailed(url.lastPathComponent)
            }
            bytes.withUnsafeBytes { rawBuffer in
                for sample in rawBuffer.bindMemory(to: Float.self) {
                    let value = Double(sample.isFinite ? sample : 0)
                    squareSum += value * value
                    sampleCount += 1
                    if sampleCount == samplesPerWindow {
                        levels.append(Float(sqrt(squareSum / Double(samplesPerWindow))))
                        squareSum = 0
                        sampleCount = 0
                    }
                }
            }
        }
        if sampleCount > 0 {
            levels.append(Float(sqrt(squareSum / Double(sampleCount))))
        }
        guard reader.status == .completed else {
            throw reader.error ?? SilenceDetectionError.sampleReadFailed(url.lastPathComponent)
        }
        return regions(from: levels, settings: settings)
    }

    private static func rationalTime(seconds: Double) -> RationalTime {
        RationalTime(value: Int64((seconds * analysisSampleRate).rounded()), timescale: Int32(analysisSampleRate))
    }
}
