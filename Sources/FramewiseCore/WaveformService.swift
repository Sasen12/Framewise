import AVFoundation
import AudioToolbox
import CoreMedia
import Foundation

public enum WaveformServiceError: Error, LocalizedError {
    case noAudioTrack(String)
    case invalidDuration
    case sampleReadFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noAudioTrack(let name): "No audio track is available for a waveform in \(name)."
        case .invalidDuration: "The media duration is invalid, so a waveform cannot be generated."
        case .sampleReadFailed(let name): "Audio samples could not be read from \(name)."
        }
    }
}

public actor WaveformRepository {
    public static let shared = WaveformRepository()

    private var cache: [String: [Float]] = [:]

    public func peaks(for url: URL, duration: RationalTime, binCount requestedBinCount: Int = 4_096) async throws -> [Float] {
        guard duration.seconds.isFinite, duration.seconds > 0 else { throw WaveformServiceError.invalidDuration }
        let binCount = min(32_768, max(256, requestedBinCount))
        let attributes = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let cacheKey = "\(url.standardizedFileURL.path)|\(attributes?.fileSize ?? -1)|\(attributes?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(binCount)"
        if let cached = cache[cacheKey] { return cached }

        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        guard let audioTrack = tracks.first(where: { $0.mediaType == .audio }) else {
            throw WaveformServiceError.noAudioTrack(url.lastPathComponent)
        }
        let reader = try AVAssetReader(asset: asset)
        let sampleRate = 48_000.0
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw WaveformServiceError.sampleReadFailed(url.lastPathComponent) }
        reader.add(output)
        guard reader.startReading() else { throw WaveformServiceError.sampleReadFailed(url.lastPathComponent) }

        var peaks = Array(repeating: Float.zero, count: binCount)
        while let sampleBuffer = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                throw CancellationError()
            }
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            let byteCount = CMBlockBufferGetDataLength(blockBuffer)
            guard byteCount >= MemoryLayout<Int16>.size else { continue }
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
            guard copyStatus == kCMBlockBufferNoErr else { throw WaveformServiceError.sampleReadFailed(url.lastPathComponent) }

            let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
            guard presentationTime.isFinite else { continue }
            bytes.withUnsafeBytes { rawBuffer in
                let samples = rawBuffer.bindMemory(to: Int16.self)
                for sampleIndex in samples.indices {
                    let sampleTime = presentationTime + Double(sampleIndex) / sampleRate
                    let normalizedTime = min(0.999_999, max(0, sampleTime / duration.seconds))
                    let bin = min(binCount - 1, Int(normalizedTime * Double(binCount)))
                    let magnitude = Float(abs(Int32(samples[sampleIndex]))) / Float(Int16.max)
                    peaks[bin] = max(peaks[bin], magnitude)
                }
            }
        }

        guard reader.status == .completed else { throw reader.error ?? WaveformServiceError.sampleReadFailed(url.lastPathComponent) }
        cache[cacheKey] = peaks
        return peaks
    }
}
