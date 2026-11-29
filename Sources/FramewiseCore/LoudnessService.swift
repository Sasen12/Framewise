import AVFoundation
import AudioToolbox
import CoreMedia
import Foundation

public enum LoudnessAnalysisError: Error, LocalizedError {
    case noAudioTrack(String)
    case unsupportedChannelCount(Int)
    case invalidRange
    case clipTooShort
    case noAudibleSignal
    case sampleReadFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noAudioTrack(let name): "No audio track was found in \(name)."
        case .unsupportedChannelCount(let count): "Loudness analysis currently supports mono and stereo audio; this clip has \(count) channels."
        case .invalidRange: "The selected audio range is invalid."
        case .clipTooShort: "Select at least 0.4 seconds of audio to measure integrated loudness."
        case .noAudibleSignal: "This range is silent or too quiet to measure."
        case .sampleReadFailed(let name): "Audio samples could not be read from \(name)."
        }
    }
}

public struct LoudnessMeasurement: Sendable, Equatable {
    public let integratedLUFS: Double
    public let samplePeakDBFS: Double
    public let channelCount: Int

    public func gainToTargetLUFS(_ targetLUFS: Double, peakCeilingDBFS: Double = -1, maximumBoostDB: Double = 24) -> Double {
        let requested = targetLUFS - integratedLUFS
        let samplePeakLimit = peakCeilingDBFS - samplePeakDBFS
        return min(24, maximumBoostDB, requested, samplePeakLimit).clamped(to: -60...24)
    }
}

/// A streaming mono/stereo implementation of the integrated loudness measurement
/// in ITU-R BS.1770-5. Input is converted to 48 kHz float PCM by AVFoundation.
public enum LoudnessAnalyzer {
    private static let sampleRate = 48_000
    private static let windowSamples = sampleRate * 4 / 10
    private static let hopSamples = sampleRate / 10

    private struct Biquad {
        let b0: Double
        let b1: Double
        let b2: Double
        let a1: Double
        let a2: Double
        var x1 = 0.0
        var x2 = 0.0
        var y1 = 0.0
        var y2 = 0.0

        mutating func process(_ input: Double) -> Double {
            let output = b0 * input + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = input
            y2 = y1
            y1 = output
            return output
        }
    }

    private struct GateBlock {
        let energy: Double
        let loudness: Double
    }

    public static func measure(url: URL, sourceRange: CMTimeRange) async throws -> LoudnessMeasurement {
        guard sourceRange.start.isNumeric, sourceRange.duration.isNumeric,
              sourceRange.start.seconds >= 0, sourceRange.duration.seconds >= 0.4 else {
            throw sourceRange.duration.seconds < 0.4 ? LoudnessAnalysisError.clipTooShort : LoudnessAnalysisError.invalidRange
        }

        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        guard let audioTrack = tracks.first(where: { $0.mediaType == .audio }) else {
            throw LoudnessAnalysisError.noAudioTrack(url.lastPathComponent)
        }

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = sourceRange
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Double(sampleRate),
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw LoudnessAnalysisError.sampleReadFailed(url.lastPathComponent) }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? LoudnessAnalysisError.sampleReadFailed(url.lastPathComponent) }

        var channelCount: Int?
        var shelfFilters: [Biquad] = []
        var highPassFilters: [Biquad] = []
        var rollingEnergy: [Double] = []
        var energyRing: [Double] = []
        var samplePeak = 0.0
        var sampleCursor = 0
        var blocks: [GateBlock] = []

        while let sampleBuffer = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                throw CancellationError()
            }
            guard let format = CMSampleBufferGetFormatDescription(sampleBuffer),
                  let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
                  let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                throw LoudnessAnalysisError.sampleReadFailed(url.lastPathComponent)
            }
            let channels = Int(description.mChannelsPerFrame)
            guard (1...2).contains(channels) else { throw LoudnessAnalysisError.unsupportedChannelCount(channels) }
            if channelCount == nil {
                channelCount = channels
                shelfFilters = Array(repeating: Biquad(
                    b0: 1.53512485958697, b1: -2.69169618940638, b2: 1.19839281085285,
                    a1: -1.69065929318241, a2: 0.73248077421585
                ), count: channels)
                highPassFilters = Array(repeating: Biquad(
                    b0: 1, b1: -2, b2: 1,
                    a1: -1.99004745483398, a2: 0.99007225036621
                ), count: channels)
                rollingEnergy = Array(repeating: 0, count: channels)
                energyRing = Array(repeating: 0, count: windowSamples * channels)
            } else if channelCount != channels {
                throw LoudnessAnalysisError.sampleReadFailed(url.lastPathComponent)
            }

            let byteCount = CMBlockBufferGetDataLength(blockBuffer)
            guard byteCount >= MemoryLayout<Float>.size * channels,
                  byteCount.isMultiple(of: MemoryLayout<Float>.size * channels) else { continue }
            var bytes = Data(count: byteCount)
            let copyStatus = bytes.withUnsafeMutableBytes { destination in
                guard let baseAddress = destination.baseAddress else { return kCMBlockBufferBadCustomBlockSourceErr }
                return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: byteCount, destination: baseAddress)
            }
            guard copyStatus == kCMBlockBufferNoErr else { throw LoudnessAnalysisError.sampleReadFailed(url.lastPathComponent) }

            bytes.withUnsafeBytes { rawBuffer in
                let samples = rawBuffer.bindMemory(to: Float.self)
                let frameCount = samples.count / channels
                for frame in 0..<frameCount {
                    let ringFrame = sampleCursor % windowSamples
                    for channel in 0..<channels {
                        let input = Double(samples[frame * channels + channel])
                        samplePeak = max(samplePeak, abs(input))
                        let weighted = highPassFilters[channel].process(shelfFilters[channel].process(input))
                        let power = weighted * weighted
                        let ringIndex = ringFrame * channels + channel
                        let oldPower = sampleCursor >= windowSamples ? energyRing[ringIndex] : 0
                        energyRing[ringIndex] = power
                        rollingEnergy[channel] += power - oldPower
                    }
                    sampleCursor += 1
                    if sampleCursor >= windowSamples, (sampleCursor - windowSamples).isMultiple(of: hopSamples) {
                        let blockEnergy = rollingEnergy.reduce(0, +) / Double(windowSamples)
                        guard blockEnergy.isFinite, blockEnergy > 0 else { continue }
                        blocks.append(GateBlock(
                            energy: blockEnergy,
                            loudness: -0.691 + 10 * log10(blockEnergy)
                        ))
                    }
                }
            }
        }

        guard reader.status == .completed else { throw reader.error ?? LoudnessAnalysisError.sampleReadFailed(url.lastPathComponent) }
        guard let channelCount else { throw LoudnessAnalysisError.noAudibleSignal }
        let absoluteGate = blocks.filter { $0.loudness > -70 }
        guard !absoluteGate.isEmpty else { throw LoudnessAnalysisError.noAudibleSignal }
        let absoluteMeanEnergy = absoluteGate.map(\.energy).reduce(0, +) / Double(absoluteGate.count)
        let relativeGate = -0.691 + 10 * log10(absoluteMeanEnergy) - 10
        let gated = absoluteGate.filter { $0.loudness > relativeGate }
        guard !gated.isEmpty, samplePeak > 0 else { throw LoudnessAnalysisError.noAudibleSignal }
        let integratedEnergy = gated.map(\.energy).reduce(0, +) / Double(gated.count)
        return LoudnessMeasurement(
            integratedLUFS: -0.691 + 10 * log10(integratedEnergy),
            samplePeakDBFS: 20 * log10(samplePeak),
            channelCount: channelCount
        )
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(range.upperBound, max(range.lowerBound, self))
    }
}
