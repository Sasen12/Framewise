import AVFoundation
import AppKit
import AudioToolbox
import Foundation
import MediaToolbox
import QuartzCore
import VideoToolbox

public enum MediaServiceError: Error, LocalizedError {
    case noVideoTrack(String)
    case noAudioTrack(String)
    case noPlayableTrack(String)
    case missingMedia(String)
    case unreadableMedia(String)
    case emptyTimeline
    case overlappingSegments
    case rangeExceedsMedia(String)
    case exportUnavailable
    case exportFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noVideoTrack(let name): "No readable video track was found in \(name)."
        case .noAudioTrack(let name): "No readable audio track was found in \(name)."
        case .noPlayableTrack(let name): "No readable video or audio track was found in \(name)."
        case .missingMedia(let path): "The source media could not be found at \(path). Relink the file and try again."
        case .unreadableMedia(let name): "Framewise couldn't read \(name). Check that the file or drive is available, then relink it from the Media Pool."
        case .emptyTimeline: "Add a video clip to the timeline before exporting."
        case .overlappingSegments: "Video clips on the same track overlap. Move one clip to another video track or trim it to remove the overlap."
        case .rangeExceedsMedia(let name): "The selected clip range exceeds the duration of \(name)."
        case .exportUnavailable: "The system could not create a compatible video exporter for this timeline."
        case .exportFailed(let reason): "Framewise couldn't finish the export. \(reason)"
        }
    }
}

public enum MediaImporter {
    public static func inspect(_ url: URL) async throws -> MediaAsset {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let tracks = try await asset.load(.tracks)
        let videoTrack = tracks.first(where: { $0.mediaType == .video })
        let audioTrack = tracks.first(where: { $0.mediaType == .audio })
        guard videoTrack != nil || audioTrack != nil else {
            throw MediaServiceError.noPlayableTrack(url.lastPathComponent)
        }
        let size = try await videoTrack?.load(.naturalSize) ?? .zero
        let rate = try await videoTrack?.load(.nominalFrameRate) ?? 0
        let frameDuration: RationalTime?
        if let videoTrack {
            let duration = try? await videoTrack.load(.minFrameDuration)
            frameDuration = duration.flatMap { try? RationalTime($0) }
        } else {
            frameDuration = nil
        }
        let sourceFrameRate = FrameRate.detectedSourceRate(
            frameDuration: frameDuration,
            nominalRate: Double(rate)
        )
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return MediaAsset(
            name: url.lastPathComponent,
            path: url.path,
            duration: try RationalTime(duration),
            hasVideo: videoTrack != nil,
            width: Int(abs(size.width)),
            height: Int(abs(size.height)),
            nominalFrameRate: Double(rate),
            sourceFrameRate: sourceFrameRate,
            fileSize: values?.fileSize.map(Int64.init)
        )
    }
}

public struct TimelineComposition {
    public let asset: AVMutableComposition
    public let videoComposition: AVVideoComposition
    public let audioMix: AVAudioMix?
    public let audioMeterState: AudioMeterState?
    public let audioTrackMeterStates: [UUID: AudioMeterState]
    public let previewWarnings: [String]

    public init(
        asset: AVMutableComposition,
        videoComposition: AVVideoComposition,
        audioMix: AVAudioMix?,
        audioMeterState: AudioMeterState? = nil,
        audioTrackMeterStates: [UUID: AudioMeterState] = [:],
        previewWarnings: [String] = []
    ) {
        self.asset = asset
        self.videoComposition = videoComposition
        self.audioMix = audioMix
        self.audioMeterState = audioMeterState
        self.audioTrackMeterStates = audioTrackMeterStates
        self.previewWarnings = previewWarnings
    }
}

private final class ExportFailureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storedError: Error?

    var error: Error? {
        lock.lock()
        defer { lock.unlock() }
        return storedError
    }

    func set(_ error: Error) {
        lock.lock()
        if storedError == nil { storedError = error }
        lock.unlock()
    }
}

private final class ExportCompletionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false
    private let continuation: CheckedContinuation<Void, Error>

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func succeed() {
        lock.lock()
        guard !completed else { lock.unlock(); return }
        completed = true
        lock.unlock()
        continuation.resume()
    }

    func fail(_ error: Error) {
        lock.lock()
        guard !completed else { lock.unlock(); return }
        completed = true
        lock.unlock()
        continuation.resume(throwing: error)
    }
}

private final class ExportCancellationBox: @unchecked Sendable {
    private let reader: AVAssetReader
    private let writer: AVAssetWriter

    init(reader: AVAssetReader, writer: AVAssetWriter) {
        self.reader = reader
        self.writer = writer
    }

    func cancel() {
        reader.cancelReading()
        writer.cancelWriting()
    }
}

private final class ExportFrameCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count: Int64 = 0

    func next() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        let frame = count
        count += 1
        return frame
    }

    var value: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

/// Streams the shared Framewise video composition and audio mix into an explicit
/// QuickTime writer. Unlike AVAssetExportSession's highest-quality preset, this
/// keeps the composition's per-frame timestamps and never silently caps cadence.
private final class FrameRateAwareExportOperation: @unchecked Sendable {
    let composition: TimelineComposition
    let frameRate: FrameRate
    let expectedFrameCount: Int64
    let progress: (@MainActor @Sendable (Double) -> Void)?

    init(
        composition: TimelineComposition,
        frameRate: FrameRate,
        expectedFrameCount: Int64,
        progress: (@MainActor @Sendable (Double) -> Void)?
    ) {
        self.composition = composition
        self.frameRate = frameRate
        self.expectedFrameCount = expectedFrameCount
        self.progress = progress
    }

    func export(to url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let operation = self
            DispatchQueue.global(qos: .userInitiated).async {
                operation.performExport(to: url, completion: ExportCompletionBox(continuation))
            }
        }
    }

    private func performExport(to url: URL, completion: ExportCompletionBox) {
        do {
            let sourceTracks = composition.asset.tracks(withMediaType: .video)
            guard !sourceTracks.isEmpty else { throw MediaServiceError.emptyTimeline }

            let reader = try AVAssetReader(asset: composition.asset)
            let readerVideo = AVAssetReaderVideoCompositionOutput(videoTracks: sourceTracks, videoSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            readerVideo.videoComposition = composition.videoComposition
            readerVideo.alwaysCopiesSampleData = false
            guard reader.canAdd(readerVideo) else { throw MediaServiceError.exportUnavailable }
            reader.add(readerVideo)

            let readerAudio: AVAssetReaderAudioMixOutput?
            let audioTracks = composition.asset.tracks(withMediaType: .audio)
            if audioTracks.isEmpty {
                readerAudio = nil
            } else {
                let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ])
                output.audioMix = composition.audioMix
                output.alwaysCopiesSampleData = false
                guard reader.canAdd(output) else { throw MediaServiceError.exportUnavailable }
                reader.add(output)
                readerAudio = output
            }

            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            writer.shouldOptimizeForNetworkUse = false
            // This timescale represents the app's supported integer and NTSC rates
            // exactly (including every 60000/1001 frame boundary) and 48 kHz audio.
            writer.movieTimeScale = 240_000

            let renderSize = composition.videoComposition.renderSize
            let fps = frameRate.framesPerSecond
            let codec: AVVideoCodecType = fps > 60 ? .hevc : .h264
            let bitRate = max(4_000_000, Int(Double(renderSize.width * renderSize.height) * fps * 0.045))
            var compression: [String: Any] = [
                AVVideoExpectedSourceFrameRateKey: max(1, Int(fps.rounded())),
                AVVideoAverageNonDroppableFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalDurationKey: 2.0,
                AVVideoAverageBitRateKey: bitRate
            ]
            compression[AVVideoProfileLevelKey] = codec == .hevc
                ? kVTProfileLevel_HEVC_Main_AutoLevel as String
                : AVVideoProfileLevelH264HighAutoLevel
            let writerVideo = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: codec,
                AVVideoWidthKey: Int(renderSize.width.rounded()),
                AVVideoHeightKey: Int(renderSize.height.rounded()),
                AVVideoColorPropertiesKey: [
                    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
                ],
                AVVideoCompressionPropertiesKey: compression
            ])
            writerVideo.expectsMediaDataInRealTime = false
            writerVideo.mediaTimeScale = 240_000
            guard writer.canAdd(writerVideo) else { throw MediaServiceError.exportUnavailable }
            writer.add(writerVideo)
            let writerVideoAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: writerVideo,
                sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: Int(renderSize.width.rounded()),
                    kCVPixelBufferHeightKey as String: Int(renderSize.height.rounded()),
                    kCVPixelBufferMetalCompatibilityKey as String: true,
                    kCVPixelBufferIOSurfacePropertiesKey as String: [String: String]()
                ]
            )

            let writerAudio: AVAssetWriterInput?
            if readerAudio != nil {
                let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 192_000
                ])
                input.expectsMediaDataInRealTime = false
                guard writer.canAdd(input) else { throw MediaServiceError.exportUnavailable }
                writer.add(input)
                writerAudio = input
            } else {
                writerAudio = nil
            }

            guard reader.startReading() else { throw reader.error ?? MediaServiceError.exportUnavailable }
            guard writer.startWriting() else { throw writer.error ?? MediaServiceError.exportUnavailable }
            writer.startSession(atSourceTime: .zero)
            let failures = ExportFailureBox()
            let queues = [
                DispatchQueue(label: "com.framewise.export.video", qos: .userInitiated),
                DispatchQueue(label: "com.framewise.export.audio", qos: .userInitiated)
            ]
            let group = DispatchGroup()
            let cancellation = ExportCancellationBox(reader: reader, writer: writer)
            let frameCounter = ExportFrameCounter()
            let publishFailure: @Sendable (Error) -> Void = { error in
                failures.set(error)
                cancellation.cancel()
                completion.fail(MediaServiceError.exportFailed(error.localizedDescription))
            }

            group.enter()
            writerVideo.requestMediaDataWhenReady(on: queues[0]) { [self] in
                while writerVideo.isReadyForMoreMediaData {
                    if let failure = failures.error {
                        writerVideo.markAsFinished()
                        group.leave()
                        completion.fail(MediaServiceError.exportFailed(failure.localizedDescription))
                        return
                    }
                    guard let sample = readerVideo.copyNextSampleBuffer() else {
                        writerVideo.markAsFinished()
                        let writtenFrames = frameCounter.value
                        if writtenFrames != expectedFrameCount {
                            publishFailure(MediaServiceError.exportFailed(
                                "Framewise rendered \(writtenFrames) frames; the project requires \(expectedFrameCount)."
                            ))
                        }
                        if reader.status == .failed {
                            publishFailure(reader.error ?? MediaServiceError.exportUnavailable)
                        }
                        group.leave()
                        return
                    }
                    let frameIndex = frameCounter.next()
                    guard frameIndex < expectedFrameCount else {
                        publishFailure(MediaServiceError.exportFailed(
                            "Framewise rendered more frames than the project timeline contains."
                        ))
                        writerVideo.markAsFinished()
                        group.leave()
                        return
                    }
                    let outputPTS = frameRate.time(forFrame: frameIndex).cmTime
                    guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample),
                          writerVideoAdaptor.append(pixelBuffer, withPresentationTime: outputPTS) else {
                        publishFailure(writer.error ?? MediaServiceError.exportUnavailable)
                        writerVideo.markAsFinished()
                        group.leave()
                        return
                    }
                    if expectedFrameCount > 0, frameIndex % 12 == 0 {
                        let fraction = min(max(Double(frameIndex) / Double(expectedFrameCount), 0), 0.98)
                        Task { @MainActor [progress] in progress?(fraction) }
                    }
                }
            }

            if let readerAudio, let writerAudio {
                group.enter()
                writerAudio.requestMediaDataWhenReady(on: queues[1]) { [self] in
                    while writerAudio.isReadyForMoreMediaData {
                        if let failure = failures.error {
                            writerAudio.markAsFinished()
                            group.leave()
                            completion.fail(MediaServiceError.exportFailed(failure.localizedDescription))
                            return
                        }
                        guard let sample = readerAudio.copyNextSampleBuffer() else {
                            writerAudio.markAsFinished()
                            if reader.status == .failed {
                                publishFailure(reader.error ?? MediaServiceError.exportUnavailable)
                            }
                            group.leave()
                            return
                        }
                        guard writerAudio.append(sample) else {
                            publishFailure(writer.error ?? MediaServiceError.exportUnavailable)
                            writerAudio.markAsFinished()
                            group.leave()
                            return
                        }
                    }
                }
            }

            group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                if let failure = failures.error {
                    completion.fail(MediaServiceError.exportFailed(failure.localizedDescription))
                    return
                }
                writer.finishWriting {
                    guard writer.status == .completed else {
                        completion.fail(MediaServiceError.exportFailed(writer.error?.localizedDescription ?? "The movie encoder stopped unexpectedly."))
                        return
                    }
                    completion.succeed()
                }
            }
        } catch {
            completion.fail(error)
        }
    }
}

public enum VideoExporter {
    private struct VideoLayer {
        let clip: TimelineClip
        let trackOrder: Int
        let destination: AVMutableCompositionTrack
        let preferredTransform: CGAffineTransform
        let naturalSize: CGSize
    }

    private struct AudioLayer {
        let clip: TimelineClip
        let destination: AVMutableCompositionTrack
    }

    public static func makePreviewComposition(
        _ project: ProjectDocument,
        includeAudioMeter: Bool = false,
        includeAudio: Bool = true,
        includeCoreAnimationOverlays: Bool = false,
        maximumPreviewDimension: Int? = nil,
        allowUnavailableMediaLayers: Bool = false,
        applyColorAdjustments: Bool = true,
        rasterizeOverlaysInVideoCompositor: Bool = false
    ) async throws -> TimelineComposition {
        try EditEngine.validate(project)
        let trackByID = Dictionary(uniqueKeysWithValues: project.tracks.map { ($0.id, $0) })
        let videoClips = project.clips.filter { clip in
            guard clip.enabled, let track = trackByID[clip.trackID] else { return false }
            return track.kind == .video && !track.isHidden
        }
        .sorted { clipOrder($0, $1, trackByID: trackByID) }
        guard !videoClips.isEmpty else { throw MediaServiceError.emptyTimeline }

        let composition = AVMutableComposition()
        var videoLayers: [VideoLayer] = []
        var audioLayers: [AudioLayer] = []
        var previewWarnings: [String] = []
        var recordedWarnings = Set<String>()
        func recordPreviewWarning(_ warning: String) {
            guard recordedWarnings.insert(warning).inserted else { return }
            previewWarnings.append(warning)
        }

        for clip in videoClips {
            guard let media = project.mediaAssets.first(where: { $0.id == clip.assetID }) else {
                throw TimelineError.unknownAsset(clip.assetID)
            }
            guard FileManager.default.fileExists(atPath: media.path) else {
                if allowUnavailableMediaLayers {
                    recordPreviewWarning("Video layer unavailable: \(media.name)")
                    continue
                }
                throw MediaServiceError.missingMedia(media.path)
            }

            let source = AVURLAsset(url: media.url)
            let sourceTracks: [AVAssetTrack]
            let preferredTransform: CGAffineTransform
            let naturalSize: CGSize
            let sourceDuration: CMTime
            do {
                sourceTracks = try await source.load(.tracks)
                guard let sourceVideo = sourceTracks.first(where: { $0.mediaType == .video }) else {
                    throw MediaServiceError.noVideoTrack(media.name)
                }
                preferredTransform = try await sourceVideo.load(.preferredTransform)
                naturalSize = try await sourceVideo.load(.naturalSize)
                sourceDuration = try await source.load(.duration)
            } catch let error as MediaServiceError {
                if allowUnavailableMediaLayers {
                    recordPreviewWarning("Video layer unavailable: \(media.name)")
                    continue
                }
                throw error
            } catch {
                if allowUnavailableMediaLayers {
                    recordPreviewWarning("Video layer unavailable: \(media.name)")
                    continue
                }
                throw MediaServiceError.unreadableMedia(media.name)
            }
            guard let sourceVideo = sourceTracks.first(where: { $0.mediaType == .video }) else {
                throw MediaServiceError.noVideoTrack(media.name)
            }
            let timelineStart = project.frameRate.time(forFrame: clip.timelineStartFrame).cmTime
            let sourceStart = clip.sourceIn.cmTime
            let duration = project.frameRate.time(forFrame: clip.durationFrames).cmTime
            let range = CMTimeRange(start: sourceStart, duration: duration)
            guard CMTimeCompare(CMTimeRangeGetEnd(range), sourceDuration) <= 0 else {
                throw MediaServiceError.rangeExceedsMedia(media.name)
            }
            guard let destination = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { throw MediaServiceError.exportUnavailable }
            do {
                try destination.insertTimeRange(range, of: sourceVideo, at: timelineStart)
            } catch {
                composition.removeTrack(destination)
                if allowUnavailableMediaLayers {
                    recordPreviewWarning("Video layer unavailable: \(media.name)")
                    continue
                }
                throw MediaServiceError.unreadableMedia(media.name)
            }
            videoLayers.append(VideoLayer(
                clip: clip,
                trackOrder: project.tracks.firstIndex(where: { $0.id == clip.trackID }) ?? 0,
                destination: destination,
                preferredTransform: preferredTransform,
                naturalSize: naturalSize
            ))
        }

        let soloedAudioTrackIDs = Set(project.tracks.filter { $0.kind == .audio && $0.isSoloed }.map(\.id))
        let hasSoloedAudioTrack = !soloedAudioTrackIDs.isEmpty
        let audioClips = includeAudio ? project.clips.filter { clip in
            guard clip.enabled, let track = trackByID[clip.trackID] else { return false }
            return track.kind == .audio && !track.isMuted
                && (!hasSoloedAudioTrack || soloedAudioTrackIDs.contains(track.id))
        } : []
        for clip in audioClips {
            do {
                if let audioLayer = try await insertAudio(clip, from: project, into: composition) {
                    audioLayers.append(audioLayer)
                }
            } catch {
                guard allowUnavailableMediaLayers,
                      let media = project.mediaAssets.first(where: { $0.id == clip.assetID }) else { throw error }
                recordPreviewWarning("Audio layer unavailable: \(media.name)")
            }
        }

        // Schema-1 projects placed source audio inside each video clip. Keep that behavior
        // for older/unlinked clips; newly-created clips use linked audio-lane clips instead.
        for clip in videoLayers.map(\.clip) where includeAudio && clip.linkedGroupID == nil && !hasSoloedAudioTrack {
            do {
                if let audioLayer = try await insertAudio(clip, from: project, into: composition, optional: true) {
                    audioLayers.append(audioLayer)
                }
            } catch {
                guard allowUnavailableMediaLayers,
                      let media = project.mediaAssets.first(where: { $0.id == clip.assetID }) else { throw error }
                recordPreviewWarning("Audio layer unavailable: \(media.name)")
            }
        }

        guard let baseLayer = videoLayers.min(by: { $0.trackOrder < $1.trackOrder }) else {
            throw MediaServiceError.emptyTimeline
        }
        let sourceRenderSize = outputSize(for: baseLayer)
        let renderSize = maximumPreviewDimension.map {
            previewRenderSize(for: sourceRenderSize, maximumDimension: $0)
        } ?? sourceRenderSize
        let videoComposition = makeVideoComposition(
            for: videoLayers,
            durationFrames: project.durationFrames,
            frameRate: project.frameRate,
            renderSize: renderSize,
            captions: project.captions,
            captionStyle: project.captionStyle ?? CaptionStyle(),
            titles: project.titles ?? [],
            hiddenTitleTrackIDs: Set(project.tracks.filter { $0.kind == .titles && $0.isHidden }.map(\.id)),
            includeCoreAnimationOverlays: includeCoreAnimationOverlays,
            applyColorAdjustments: applyColorAdjustments,
            rasterizeOverlaysInVideoCompositor: rasterizeOverlaysInVideoCompositor
        )
        var audioMix: AVMutableAudioMix?
        var audioMeterState: AudioMeterState?
        let audioTrackMeterStates = includeAudioMeter
            ? Dictionary(uniqueKeysWithValues: project.tracks.filter { $0.kind == .audio }.map { ($0.id, AudioMeterState()) })
            : [:]
        if !audioLayers.isEmpty {
            let mix = AVMutableAudioMix()
            let meterState = includeAudioMeter ? AudioMeterState() : nil
            var meterAttached = false
            let parametersForMix = audioLayers.map { layer in
                let parameters = AVMutableAudioMixInputParameters(track: layer.destination)
                let start = project.frameRate.time(forFrame: layer.clip.timelineStartFrame).cmTime
                let manualGain = layer.clip.audioGain ?? 1
                let normalizationGain = pow(10, (layer.clip.audioNormalizationGainDB ?? 0) / 20)
                let trackGainDB = trackByID[layer.clip.trackID]?.audioGainDB ?? 0
                let track = trackByID[layer.clip.trackID] ?? TimelineTrack(name: "A", kind: .audio)
                let trackGain = trackGainDB <= -60 ? 0 : pow(10, trackGainDB / 20)
                let masterGainDB = project.masterAudioGainDB ?? 0
                let masterGain = masterGainDB <= -60 ? 0 : pow(10, masterGainDB / 20)
                let gain = Float(manualGain * normalizationGain * trackGain * masterGain)
                parameters.setVolume(gain, at: start)
                if let fadeIn = layer.clip.audioFadeInFrames, fadeIn > 0 {
                    parameters.setVolumeRamp(fromStartVolume: 0, toEndVolume: gain, timeRange: CMTimeRange(
                        start: start, duration: project.frameRate.time(forFrame: fadeIn).cmTime
                    ))
                }
                if let fadeOut = layer.clip.audioFadeOutFrames, fadeOut > 0 {
                    parameters.setVolumeRamp(fromStartVolume: gain, toEndVolume: 0, timeRange: CMTimeRange(
                        start: project.frameRate.time(forFrame: layer.clip.timelineEndFrame - fadeOut).cmTime,
                        duration: project.frameRate.time(forFrame: fadeOut).cmTime
                    ))
                }
                let meterStates = [meterState, audioTrackMeterStates[track.id]].compactMap { $0 }
                let hasAudioProcessing = abs(track.audioLowEQDB) > 0.001 || abs(track.audioMidEQDB) > 0.001
                    || abs(track.audioHighEQDB) > 0.001 || track.audioCompressorRatio > 1.001
                    || abs(track.audioPan) > 0.001
                if (!meterStates.isEmpty || hasAudioProcessing),
                   let tap = makeAudioMeterTap(
                       states: meterStates, clip: layer.clip, frameRate: project.frameRate,
                       trackGainDB: trackGainDB, masterGainDB: masterGainDB, track: track
                   ) {
                    parameters.audioTapProcessor = tap
                    meterAttached = meterAttached || !meterStates.isEmpty
                }
                return parameters
            }
            if meterAttached { audioMeterState = meterState }
            mix.inputParameters = parametersForMix
            audioMix = mix
        }
        return TimelineComposition(
            asset: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            audioMeterState: audioMeterState,
            audioTrackMeterStates: audioTrackMeterStates,
            previewWarnings: previewWarnings
        )
    }

    /// Measures the post-clip, post-track and post-master stereo mix across the
    /// full timeline. This is an offline sample-peak scan, not a true-peak or
    /// real-time meter. It never changes project gain or audio processing.
    public static func analyzeAudioMixSamplePeak(
        _ project: ProjectDocument
    ) async throws -> AudioMixSamplePeakAnalysis? {
        let composition = try await makePreviewComposition(project, includeAudioMeter: false, includeAudio: true)
        let audioTracks = composition.asset.tracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else { return nil }

        let reader = try AVAssetReader(asset: composition.asset)
        reader.timeRange = CMTimeRange(start: .zero, duration: project.frameRate.time(forFrame: project.durationFrames).cmTime)
        let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48_000.0,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.audioMix = composition.audioMix
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw LoudnessAnalysisError.sampleReadFailed("timeline mix") }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? LoudnessAnalysisError.sampleReadFailed("timeline mix")
        }

        var leftPeak = 0.0
        var rightPeak = 0.0
        var measuredFrames: Int64 = 0
        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                throw LoudnessAnalysisError.sampleReadFailed("timeline mix")
            }
            let byteCount = CMBlockBufferGetDataLength(block)
            guard byteCount > 0, byteCount.isMultiple(of: MemoryLayout<Float>.size * 2) else {
                throw LoudnessAnalysisError.sampleReadFailed("timeline mix")
            }
            var samples = [Float](repeating: 0, count: byteCount / MemoryLayout<Float>.size)
            let status = samples.withUnsafeMutableBytes { destination in
                CMBlockBufferCopyDataBytes(
                    block,
                    atOffset: 0,
                    dataLength: byteCount,
                    destination: destination.baseAddress!
                )
            }
            guard status == kCMBlockBufferNoErr else {
                throw LoudnessAnalysisError.sampleReadFailed("timeline mix")
            }
            for index in stride(from: 0, to: samples.count, by: 2) {
                let left = Double(samples[index])
                let right = Double(samples[index + 1])
                if left.isFinite { leftPeak = max(leftPeak, abs(left)) }
                if right.isFinite { rightPeak = max(rightPeak, abs(right)) }
            }
            measuredFrames += Int64(samples.count / 2)
        }
        guard reader.status == .completed, measuredFrames > 0 else {
            throw reader.error ?? LoudnessAnalysisError.sampleReadFailed("timeline mix")
        }
        func dbfs(_ peak: Double) -> Double { peak > 0 ? 20 * log10(peak) : -120 }
        return AudioMixSamplePeakAnalysis(
            leftPeakDBFS: dbfs(leftPeak),
            rightPeakDBFS: dbfs(rightPeak),
            measuredSampleFrames: measuredFrames
        )
    }

    /// Captures the full composed Program image at a timeline frame. Scopes and
    /// other frame analysis use this so overlays, stacked shots, transforms and
    /// the requested grade/bypass state follow the actual edit.
    public static func makeProgramFrame(
        _ project: ProjectDocument,
        atFrame frame: Int64,
        maximumDimension: Int = 256,
        applyColorAdjustments: Bool = true
    ) async throws -> CGImage {
        let composition = try await makePreviewComposition(
            project,
            includeAudio: false,
            includeCoreAnimationOverlays: true,
            maximumPreviewDimension: maximumDimension,
            allowUnavailableMediaLayers: true,
            applyColorAdjustments: applyColorAdjustments,
            rasterizeOverlaysInVideoCompositor: true
        )
        let generator = AVAssetImageGenerator(asset: composition.asset)
        generator.videoComposition = composition.videoComposition
        generator.maximumSize = CGSize(width: maximumDimension, height: maximumDimension)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try generator.copyCGImage(
            at: project.frameRate.time(forFrame: max(0, min(frame, max(0, project.durationFrames - 1)))).cmTime,
            actualTime: nil
        )
    }

    /// Caps only the live-monitor raster size; timeline timing, transforms, titles,
    /// captions and colour parameters continue through the same composition path.
    public static func previewRenderSize(for sourceSize: CGSize, maximumDimension: Int) -> CGSize {
        guard sourceSize.width > 0, sourceSize.height > 0, maximumDimension > 0 else { return sourceSize }
        let scale = min(1, CGFloat(maximumDimension) / max(sourceSize.width, sourceSize.height))
        func evenDimension(_ value: CGFloat) -> CGFloat {
            let rounded = max(2, Int(value.rounded(.down)))
            return CGFloat(rounded - rounded % 2)
        }
        return CGSize(
            width: evenDimension(sourceSize.width * scale),
            height: evenDimension(sourceSize.height * scale)
        )
    }

    public static func export(
        _ project: ProjectDocument,
        to outputURL: URL,
        progress: (@MainActor @Sendable (Double) -> Void)? = nil
    ) async throws {
        let composition = try await makePreviewComposition(
            project,
            includeCoreAnimationOverlays: true,
            rasterizeOverlaysInVideoCompositor: true
        )
        let parent = outputURL.deletingLastPathComponent()
        let stagedURL = parent.appendingPathComponent(
            ".\(outputURL.deletingPathExtension().lastPathComponent)-\(UUID().uuidString).partial.mov"
        )
        defer { try? FileManager.default.removeItem(at: stagedURL) }

        let operation = FrameRateAwareExportOperation(
            composition: composition,
            frameRate: project.frameRate,
            expectedFrameCount: project.durationFrames,
            progress: progress
        )
        try await operation.export(to: stagedURL)
        try await verifyExport(
            at: stagedURL,
            frameRate: project.frameRate,
            expectedFrameCount: project.durationFrames,
            expectedSize: composition.videoComposition.renderSize,
            expectsAudio: !composition.asset.tracks(withMediaType: .audio).isEmpty
        )

        do {
            if FileManager.default.fileExists(atPath: outputURL.path) {
                _ = try FileManager.default.replaceItemAt(outputURL, withItemAt: stagedURL)
            } else {
                try FileManager.default.moveItem(at: stagedURL, to: outputURL)
            }
        } catch {
            throw MediaServiceError.exportFailed("The verified movie could not be saved to the chosen location. \(error.localizedDescription)")
        }

        if !project.captions.isEmpty {
            let subtitleURL = outputURL.deletingPathExtension().appendingPathExtension("srt")
            let visibleCaptions = SRTParser.clipped(project.captions, to: project.durationFrames)
            let srt = SRTParser.encode(visibleCaptions, frameRate: project.frameRate)
            try srt.write(to: subtitleURL, atomically: true, encoding: .utf8)
        }
        await progress?(1)
    }

    private static func verifyExport(
        at url: URL,
        frameRate: FrameRate,
        expectedFrameCount: Int64,
        expectedSize: CGSize,
        expectsAudio: Bool
    ) async throws {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        guard let videoTrack = tracks.first(where: { $0.mediaType == .video }) else {
            throw MediaServiceError.exportFailed("The rendered movie has no video track.")
        }
        let size = try await videoTrack.load(.naturalSize)
        guard Int(abs(size.width).rounded()) == Int(expectedSize.width.rounded()),
              Int(abs(size.height).rounded()) == Int(expectedSize.height.rounded()) else {
            throw MediaServiceError.exportFailed("The rendered movie's dimensions do not match the project.")
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MediaServiceError.exportUnavailable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? MediaServiceError.exportUnavailable }
        let frameDuration = frameRate.time(forFrame: 1).cmTime
        var frameTimestamps: [CMTime] = []
        while let sample = output.copyNextSampleBuffer() {
            // Compressed sample readers may emit one empty priming sample before
            // the first encoded picture. It has no frame and must not count.
            guard CMSampleBufferGetNumSamples(sample) > 0 else { continue }
            let timestamp = CMSampleBufferGetPresentationTimeStamp(sample)
            frameTimestamps.append(timestamp)
        }
        guard reader.status == .completed else { throw reader.error ?? MediaServiceError.exportUnavailable }
        guard Int64(frameTimestamps.count) == expectedFrameCount else {
            throw MediaServiceError.exportFailed("The rendered movie contains \(frameTimestamps.count) frames; the project requires \(expectedFrameCount). No incomplete file was saved.")
        }
        // Encoded samples can be returned in decode order (B-frames reorder PTS),
        // so verify the presentation cadence after sorting the bounded timestamp list.
        frameTimestamps.sort { CMTimeCompare($0, $1) < 0 }
        for (index, timestamp) in frameTimestamps.enumerated() {
            let expected = frameRate.time(forFrame: Int64(index)).cmTime
            guard CMTimeCompare(timestamp, expected) == 0 else {
                throw MediaServiceError.exportFailed("The rendered movie does not preserve the project's exact frame spacing.")
            }
        }

        if expectsAudio {
            guard let audioTrack = tracks.first(where: { $0.mediaType == .audio }) else {
                throw MediaServiceError.exportFailed("The project has audio, but the rendered movie has no audio track.")
            }
            let audioRange = try await audioTrack.load(.timeRange)
            guard abs(audioRange.start.seconds) <= frameDuration.seconds,
                  audioRange.duration.seconds > 0 else {
                throw MediaServiceError.exportFailed("The rendered audio track is missing or out of sync with the project start.")
            }
        }
    }

    private static func clipOrder(_ lhs: TimelineClip, _ rhs: TimelineClip, trackByID: [UUID: TimelineTrack]) -> Bool {
        if lhs.timelineStartFrame != rhs.timelineStartFrame { return lhs.timelineStartFrame < rhs.timelineStartFrame }
        return (trackByID[lhs.trackID]?.name ?? "") < (trackByID[rhs.trackID]?.name ?? "")
    }

    private static func insertAudio(
        _ clip: TimelineClip,
        from project: ProjectDocument,
        into composition: AVMutableComposition,
        optional: Bool = false
    ) async throws -> AudioLayer? {
        guard let media = project.mediaAssets.first(where: { $0.id == clip.assetID }) else {
            throw TimelineError.unknownAsset(clip.assetID)
        }
        guard FileManager.default.fileExists(atPath: media.path) else {
            throw MediaServiceError.missingMedia(media.path)
        }
        let source = AVURLAsset(url: media.url)
        let sourceTracks = try await source.load(.tracks)
        guard let sourceAudio = sourceTracks.first(where: { $0.mediaType == .audio }) else {
            if optional { return nil }
            throw MediaServiceError.noAudioTrack(media.name)
        }
        let range = CMTimeRange(
            start: clip.sourceIn.cmTime,
            duration: project.frameRate.time(forFrame: clip.durationFrames).cmTime
        )
        let sourceDuration = try await source.load(.duration)
        guard CMTimeCompare(CMTimeRangeGetEnd(range), sourceDuration) <= 0 else {
            throw MediaServiceError.rangeExceedsMedia(media.name)
        }
        guard let destination = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw MediaServiceError.exportUnavailable }
        try destination.insertTimeRange(
            range,
            of: sourceAudio,
            at: project.frameRate.time(forFrame: clip.timelineStartFrame).cmTime
        )
        return AudioLayer(clip: clip, destination: destination)
    }

    private static func outputSize(for layer: VideoLayer) -> CGSize {
        let bounds = CGRect(origin: .zero, size: layer.naturalSize).applying(layer.preferredTransform).standardized
        return CGSize(width: max(2, ceil(abs(bounds.width))), height: max(2, ceil(abs(bounds.height))))
    }

    private static func makeVideoComposition(
        for layers: [VideoLayer],
        durationFrames: Int64,
        frameRate: FrameRate,
        renderSize: CGSize,
        captions: [Caption],
        captionStyle: CaptionStyle,
        titles: [TitleOverlay],
        hiddenTitleTrackIDs: Set<UUID>,
        includeCoreAnimationOverlays: Bool,
        applyColorAdjustments: Bool,
        rasterizeOverlaysInVideoCompositor: Bool
    ) -> AVVideoComposition {
        let mutable = AVMutableVideoComposition()
        mutable.renderSize = renderSize
        mutable.frameDuration = frameRate.time(forFrame: 1).cmTime
        let effectBoundaries = layers.flatMap { layer -> [Int64] in
            var frames = [layer.clip.timelineStartFrame, layer.clip.timelineEndFrame]
            if let fade = layer.clip.videoFadeInFrames, fade > 0 { frames.append(layer.clip.timelineStartFrame + fade) }
            if let fade = layer.clip.videoFadeOutFrames, fade > 0 { frames.append(layer.clip.timelineEndFrame - fade) }
            return frames
        }
        let boundaries = Set([Int64(0), durationFrames] + effectBoundaries)
            .filter { $0 >= 0 && $0 <= durationFrames }
            .sorted()
        let visibleCaptions = SRTParser.clipped(captions, to: durationFrames)
        let visibleTitles = titles.filter { !hiddenTitleTrackIDs.contains($0.trackID) }
        let hasVisibleOverlays = !visibleCaptions.isEmpty || !visibleTitles.isEmpty
        let usesColorCompositor = applyColorAdjustments && layers.contains { $0.clip.colorAdjustment != nil }
        let usesFramewiseCompositor = usesColorCompositor || (
            rasterizeOverlaysInVideoCompositor && includeCoreAnimationOverlays && hasVisibleOverlays
        )
        let framewiseOverlays = usesFramewiseCompositor && includeCoreAnimationOverlays
            ? makeFramewiseOverlays(captions: visibleCaptions, captionStyle: captionStyle, titles: visibleTitles, renderSize: renderSize)
            : []
        var instructions: [AVVideoCompositionInstructionProtocol] = []
        guard boundaries.count >= 2 else {
            mutable.instructions = []
            return mutable
        }
        for index in 0..<(boundaries.count - 1) {
            let start = boundaries[index]
            let end = boundaries[index + 1]
            guard end > start else { continue }
            let active = layers.filter { $0.clip.timelineStartFrame < end && $0.clip.timelineEndFrame > start }
                .sorted { $0.trackOrder > $1.trackOrder }
            let timeRange = CMTimeRange(
                start: frameRate.time(forFrame: start).cmTime,
                duration: frameRate.time(forFrame: end - start).cmTime
            )
            if usesFramewiseCompositor {
                let renderLayers = active.reversed().map { layer in
                    let adjustment = layer.clip.videoAdjustment ?? VideoAdjustment()
                    return FramewiseRenderLayer(
                        trackID: layer.destination.trackID,
                        clip: layer.clip,
                        transform: fittedTransform(layer, into: renderSize),
                        cropRect: CGRect(
                            x: renderSize.width * adjustment.cropLeft,
                            y: renderSize.height * adjustment.cropBottom,
                            width: renderSize.width * (1 - adjustment.cropLeft - adjustment.cropRight),
                            height: renderSize.height * (1 - adjustment.cropTop - adjustment.cropBottom)
                        )
                    )
                }
                instructions.append(FramewiseVideoInstruction(
                    timeRange: timeRange,
                    renderSize: renderSize,
                    frameRate: frameRate,
                    layers: renderLayers,
                    overlays: framewiseOverlays,
                    appliesColorAdjustments: applyColorAdjustments
                ))
            } else {
                let instruction = AVMutableVideoCompositionInstruction()
                instruction.timeRange = timeRange
                instruction.backgroundColor = CGColor(gray: 0, alpha: 1)
                instruction.layerInstructions = active.map { layer in
                    let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: layer.destination)
                    let intervalStart = timeRange.start
                    layerInstruction.setTransform(fittedTransform(layer, into: renderSize), at: intervalStart)
                    let startOpacity = videoOpacity(layer.clip, at: start)
                    let endOpacity = videoOpacity(layer.clip, at: end)
                    if abs(startOpacity - endOpacity) > 0.0001 {
                        layerInstruction.setOpacityRamp(fromStartOpacity: startOpacity, toEndOpacity: endOpacity, timeRange: timeRange)
                    } else {
                        layerInstruction.setOpacity(startOpacity, at: intervalStart)
                    }
                    let adjustment = layer.clip.videoAdjustment ?? VideoAdjustment()
                    layerInstruction.setCropRectangle(CGRect(
                        x: layer.naturalSize.width * adjustment.cropLeft,
                        y: layer.naturalSize.height * adjustment.cropTop,
                        width: layer.naturalSize.width * (1 - adjustment.cropLeft - adjustment.cropRight),
                        height: layer.naturalSize.height * (1 - adjustment.cropTop - adjustment.cropBottom)
                    ), at: intervalStart)
                    return layerInstruction
                }
                instructions.append(instruction)
            }
        }
        mutable.instructions = instructions
        if usesFramewiseCompositor {
            mutable.customVideoCompositorClass = FramewiseVideoCompositor.self
        }
        guard includeCoreAnimationOverlays, (!visibleCaptions.isEmpty || !visibleTitles.isEmpty) else { return mutable }
        if usesFramewiseCompositor { return mutable }
        let animationParent = CALayer()
        animationParent.frame = CGRect(origin: .zero, size: renderSize)
        let videoLayer = CALayer()
        videoLayer.frame = animationParent.bounds
        animationParent.addSublayer(videoLayer)
        for caption in visibleCaptions {
            let fontSize = CGFloat(renderSize.height * captionStyle.fontScale)
            let captionHeight = fontSize * 3.1
            let horizontalMargin = renderSize.width * captionStyle.horizontalMarginFraction
            let captionFrame = CGRect(
                x: horizontalMargin,
                y: renderSize.height * captionStyle.bottomMarginFraction,
                width: renderSize.width - horizontalMargin * 2,
                height: captionHeight
            )
            let captionLayer = CALayer()
            captionLayer.frame = captionFrame
            captionLayer.opacity = 1
            let backplate = CALayer()
            backplate.frame = captionLayer.bounds
            backplate.backgroundColor = captionStyle.background.cgColor
            backplate.cornerRadius = fontSize * 0.18
            backplate.masksToBounds = true
            captionLayer.addSublayer(backplate)
            if let textImage = makeCaptionImage(
                caption.text,
                fontName: captionStyle.fontName,
                fontSize: fontSize,
                foreground: captionStyle.foreground,
                bounds: captionFrame.size,
                renderWidth: renderSize.width,
                textShadow: true
            ) {
                let textLayer = CALayer()
                textLayer.frame = captionLayer.bounds
                textLayer.contents = textImage
                textLayer.contentsGravity = .resize
                textLayer.contentsScale = 1
                captionLayer.addSublayer(textLayer)
            }
            addVisibilityAnimations(
                to: captionLayer,
                startFrame: caption.startFrame,
                endFrame: caption.endFrame,
                frameRate: frameRate,
                prefix: "caption"
            )
            animationParent.addSublayer(captionLayer)
        }
        for title in visibleTitles {
            let fontSize = CGFloat(renderSize.height * title.fontScale)
            let titleHeight = fontSize * 3.1
            let horizontalMargin = renderSize.width * title.horizontalMarginFraction
            let titleLayer = CALayer()
            titleLayer.frame = CGRect(
                x: horizontalMargin,
                y: renderSize.height * title.verticalPositionFraction - titleHeight / 2,
                width: renderSize.width - horizontalMargin * 2,
                height: titleHeight
            )
            titleLayer.opacity = 1
            if title.background.alpha > 0 {
                let backplate = CALayer()
                backplate.frame = titleLayer.bounds
                backplate.backgroundColor = title.background.cgColor
                backplate.cornerRadius = fontSize * 0.18
                backplate.masksToBounds = true
                titleLayer.addSublayer(backplate)
            }
            if let textImage = makeCaptionImage(
                title.text,
                fontName: title.fontName,
                fontSize: fontSize,
                foreground: title.foreground,
                bounds: titleLayer.bounds.size,
                renderWidth: renderSize.width
            ) {
                let textLayer = CALayer()
                textLayer.frame = titleLayer.bounds
                textLayer.contents = textImage
                textLayer.contentsGravity = .resize
                textLayer.contentsScale = 1
                titleLayer.addSublayer(textLayer)
            }
            addVisibilityAnimations(
                to: titleLayer,
                startFrame: title.startFrame,
                endFrame: title.endFrame,
                frameRate: frameRate,
                prefix: "title"
            )
            animationParent.addSublayer(titleLayer)
        }
        mutable.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: animationParent
        )
        return mutable
    }

    private static func makeCaptionImage(
        _ text: String,
        fontName: String,
        fontSize: CGFloat,
        foreground: RGBAColor,
        backplate: RGBAColor? = nil,
        bounds: CGSize,
        renderWidth: CGFloat,
        textShadow: Bool = false
    ) -> CGImage? {
        let rasterScale = min(1, 1920 / max(renderWidth, 1))
        let width = max(1, Int((bounds.width * rasterScale).rounded()))
        let height = max(1, Int((bounds.height * rasterScale).rounded()))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.clear(CGRect(x: 0, y: 0, width: width, height: height))
        let scaledFontSize = fontSize * rasterScale
        if let backplate, backplate.alpha > 0 {
            let backplateRect = CGRect(x: 0, y: 0, width: width, height: height)
            let cornerRadius = scaledFontSize * 0.18
            let path = CGPath(roundedRect: backplateRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            context.cgContext.setFillColor(backplate.cgColor)
            context.cgContext.addPath(path)
            context.cgContext.fillPath()
        }
        let font = NSFont(name: fontName, size: scaledFontSize)
            ?? NSFont.systemFont(ofSize: scaledFontSize, weight: .semibold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.88)
        shadow.shadowBlurRadius = max(1, scaledFontSize * 0.14)
        shadow.shadowOffset = CGSize(width: 0, height: -max(1, scaledFontSize * 0.04))
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(cgColor: foreground.cgColor) ?? NSColor.white,
            .paragraphStyle: paragraph
        ]
        if textShadow { attributes[.shadow] = shadow }
        NSAttributedString(
            string: text,
            attributes: attributes
        ).draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.cgImage
    }

    private static func makeFramewiseOverlays(
        captions: [Caption],
        captionStyle: CaptionStyle,
        titles: [TitleOverlay],
        renderSize: CGSize
    ) -> [FramewiseOverlay] {
        var overlays: [FramewiseOverlay] = []
        for caption in captions {
            let fontSize = renderSize.height * captionStyle.fontScale
            let height = fontSize * 3.1
            let margin = renderSize.width * captionStyle.horizontalMarginFraction
            let frame = CGRect(x: margin, y: renderSize.height * captionStyle.bottomMarginFraction,
                               width: renderSize.width - margin * 2, height: height)
            guard let image = makeCaptionImage(
                caption.text, fontName: captionStyle.fontName, fontSize: fontSize,
                foreground: captionStyle.foreground, backplate: captionStyle.background,
                bounds: frame.size, renderWidth: renderSize.width, textShadow: true
            ) else { continue }
            overlays.append(FramewiseOverlay(startFrame: caption.startFrame, endFrame: caption.endFrame, frame: frame, image: image))
        }
        for title in titles {
            let fontSize = renderSize.height * title.fontScale
            let height = fontSize * 3.1
            let margin = renderSize.width * title.horizontalMarginFraction
            let frame = CGRect(x: margin, y: renderSize.height * title.verticalPositionFraction - height / 2,
                               width: renderSize.width - margin * 2, height: height)
            guard let image = makeCaptionImage(
                title.text, fontName: title.fontName, fontSize: fontSize,
                foreground: title.foreground, backplate: title.background.alpha > 0 ? title.background : nil,
                bounds: frame.size, renderWidth: renderSize.width
            ) else { continue }
            overlays.append(FramewiseOverlay(startFrame: title.startFrame, endFrame: title.endFrame, frame: frame, image: image))
        }
        return overlays
    }

    private static func addVisibilityAnimations(
        to layer: CALayer,
        startFrame: Int64,
        endFrame: Int64,
        frameRate: FrameRate,
        prefix: String
    ) {
        let show = CABasicAnimation(keyPath: "opacity")
        show.fromValue = 0
        show.toValue = 1
        show.beginTime = AVCoreAnimationBeginTimeAtZero + frameRate.time(forFrame: startFrame).seconds
        show.duration = 0.01
        show.fillMode = .backwards
        show.isRemovedOnCompletion = false
        layer.add(show, forKey: "\(prefix)-show")
        let hide = CABasicAnimation(keyPath: "opacity")
        hide.fromValue = 1
        hide.toValue = 0
        hide.beginTime = AVCoreAnimationBeginTimeAtZero + frameRate.time(forFrame: endFrame).seconds
        hide.duration = 0.01
        hide.fillMode = .forwards
        hide.isRemovedOnCompletion = false
        layer.add(hide, forKey: "\(prefix)-hide")
    }

    private static func fittedTransform(_ layer: VideoLayer, into renderSize: CGSize) -> CGAffineTransform {
        let transform = layer.preferredTransform
        let bounds = CGRect(origin: .zero, size: layer.naturalSize).applying(transform).standardized
        let width = max(1, abs(bounds.width))
        let height = max(1, abs(bounds.height))
        let scale = min(renderSize.width / width, renderSize.height / height)
        let xOffset = (renderSize.width - width * scale) / 2
        let yOffset = (renderSize.height - height * scale) / 2
        let adjustment = layer.clip.videoAdjustment ?? VideoAdjustment()
        let userScale = adjustment.scale
        let centerX = renderSize.width / 2
        let centerY = renderSize.height / 2
        return CGAffineTransform(
            a: transform.a * scale * userScale,
            b: transform.b * scale * userScale,
            c: transform.c * scale * userScale,
            d: transform.d * scale * userScale,
            tx: ((transform.tx - bounds.minX) * scale + xOffset - centerX) * userScale + centerX + adjustment.offsetX * renderSize.width,
            ty: ((transform.ty - bounds.minY) * scale + yOffset - centerY) * userScale + centerY + adjustment.offsetY * renderSize.height
        )
    }

    private static func videoOpacity(_ clip: TimelineClip, at frame: Int64) -> Float {
        let opacity = clip.videoAdjustment?.opacity ?? 1
        var factor = 1.0
        if let fadeIn = clip.videoFadeInFrames, fadeIn > 0 {
            factor = min(factor, Double(frame - clip.timelineStartFrame) / Double(fadeIn))
        }
        if let fadeOut = clip.videoFadeOutFrames, fadeOut > 0 {
            factor = min(factor, Double(clip.timelineEndFrame - frame) / Double(fadeOut))
        }
        return Float(max(0, min(1, opacity * factor)))
    }
}

private final class AudioMeterTapContext {
    let states: [AudioMeterState]
    let clip: TimelineClip
    let framesPerSecond: Double
    let trackGainDB: Double
    let masterGainDB: Double
    let track: TimelineTrack
    var format = AudioStreamBasicDescription()
    var lowPassCoefficient = 0.025
    var upperPassCoefficient = 0.35
    var attackCoefficient = 0.85
    var releaseCoefficient = 0.15
    var lowState = [Double](repeating: 0, count: 2)
    var upperState = [Double](repeating: 0, count: 2)
    var envelopeState = [Double](repeating: 0, count: 2)
    let leftPanGain: Double
    let rightPanGain: Double
    let lowEQGain: Double
    let midEQGain: Double
    let highEQGain: Double
    let compressorThreshold: Double
    let compressorSlope: Double
    let hasProcessing: Bool

    init(states: [AudioMeterState], clip: TimelineClip, frameRate: FrameRate, trackGainDB: Double, masterGainDB: Double, track: TimelineTrack) {
        self.states = states
        self.clip = clip
        self.framesPerSecond = frameRate.framesPerSecond
        self.trackGainDB = trackGainDB
        self.masterGainDB = masterGainDB
        self.track = track
        self.leftPanGain = track.audioPan > 0 ? 1 - track.audioPan : 1
        self.rightPanGain = track.audioPan < 0 ? 1 + track.audioPan : 1
        self.lowEQGain = pow(10, track.audioLowEQDB / 20)
        self.midEQGain = pow(10, track.audioMidEQDB / 20)
        self.highEQGain = pow(10, track.audioHighEQDB / 20)
        self.compressorThreshold = pow(10, track.audioCompressorThresholdDB / 20)
        self.compressorSlope = 1 - 1 / track.audioCompressorRatio
        self.hasProcessing = abs(track.audioLowEQDB) > 0.001 || abs(track.audioMidEQDB) > 0.001
            || abs(track.audioHighEQDB) > 0.001 || track.audioCompressorRatio > 1.001 || abs(track.audioPan) > 0.001
    }

    func prepare(sampleRate: Double) {
        guard sampleRate > 0 else { return }
        lowPassCoefficient = 1 - exp(-2 * Double.pi * 180 / sampleRate)
        upperPassCoefficient = 1 - exp(-2 * Double.pi * 4_000 / sampleRate)
        attackCoefficient = 1 - exp(-1 / (0.010 * sampleRate))
        releaseCoefficient = 1 - exp(-1 / (0.100 * sampleRate))
    }

    func process(_ input: Double, channel: Int) -> Double {
        guard hasProcessing else { return input }
        let stateIndex = channel % 2
        lowState[stateIndex] += lowPassCoefficient * (input - lowState[stateIndex])
        upperState[stateIndex] += upperPassCoefficient * (input - upperState[stateIndex])
        let low = lowState[stateIndex]
        let mid = upperState[stateIndex] - low
        let high = input - upperState[stateIndex]
        var output = low * lowEQGain + mid * midEQGain + high * highEQGain

        if track.audioCompressorRatio > 1.001 {
            let magnitude = abs(output)
            let coefficient = magnitude > envelopeState[stateIndex] ? attackCoefficient : releaseCoefficient
            envelopeState[stateIndex] += coefficient * (magnitude - envelopeState[stateIndex])
            let envelope = envelopeState[stateIndex]
            if envelope > compressorThreshold {
                output *= pow(compressorThreshold / envelope, compressorSlope)
            }
        }
        // The current per-track processor is a balance control for stereo sources.
        // A mono sample cannot be spatially panned without a channel-layout transform;
        // keep mono centered instead of turning a pan gesture into an unintended gain change.
        if format.mChannelsPerFrame > 1 {
            if channel == 0 { output *= leftPanGain }
            else if channel == 1 { output *= rightPanGain }
        }
        return output
    }
}

private func audioMeterTapInit(
    _ tap: MTAudioProcessingTap,
    _ clientInfo: UnsafeMutableRawPointer?,
    _ tapStorageOut: UnsafeMutablePointer<UnsafeMutableRawPointer?>
) {
    tapStorageOut.pointee = clientInfo
}

private func audioMeterTapFinalize(_ tap: MTAudioProcessingTap) {
    let storage = MTAudioProcessingTapGetStorage(tap)
    Unmanaged<AudioMeterTapContext>.fromOpaque(storage).release()
}

private func audioMeterTapPrepare(
    _ tap: MTAudioProcessingTap,
    _ maximumFrames: CMItemCount,
    _ processingFormat: UnsafePointer<AudioStreamBasicDescription>
) {
    let context = Unmanaged<AudioMeterTapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    context.format = processingFormat.pointee
    context.prepare(sampleRate: processingFormat.pointee.mSampleRate)
}

private func audioMeterTapProcess(
    _ tap: MTAudioProcessingTap,
    _ requestedFrames: CMItemCount,
    _ flags: MTAudioProcessingTapFlags,
    _ bufferList: UnsafeMutablePointer<AudioBufferList>,
    _ actualFrames: UnsafeMutablePointer<CMItemCount>,
    _ outputFlags: UnsafeMutablePointer<MTAudioProcessingTapFlags>
) {
    var audioRange = CMTimeRange.invalid
    let status = MTAudioProcessingTapGetSourceAudio(tap, requestedFrames, bufferList, outputFlags, &audioRange, actualFrames)
    guard status == noErr, actualFrames.pointee > 0 else {
        actualFrames.pointee = 0
        return
    }
    let context = Unmanaged<AudioMeterTapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    let format = context.format
    let sourceChannelCount = Int(format.mChannelsPerFrame)
    guard sourceChannelCount > 0 else { return }
    let channelCount = min(2, sourceChannelCount)
    let isPlanar = (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
    let isFloat = (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0
    let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
    var leftPeak = 0.0
    var rightPeak = 0.0
    var leftSquares = 0.0
    var rightSquares = 0.0
    let frameCount = Int(actualFrames.pointee)
    let trackGain = context.trackGainDB <= -60 ? 0 : pow(10, context.trackGainDB / 20)
    let masterGain = context.masterGainDB <= -60 ? 0 : pow(10, context.masterGainDB / 20)
    let baseGain = (context.clip.audioGain ?? 1)
        * pow(10, (context.clip.audioNormalizationGainDB ?? 0) / 20)
        * trackGain * masterGain

    for frame in 0..<frameCount {
        let timelineFrame: Int64? = audioRange.isValid && format.mSampleRate > 0
            ? Int64(((audioRange.start.seconds + Double(frame) / format.mSampleRate) * context.framesPerSecond).rounded())
            : nil
        var envelope = baseGain
        if let timelineFrame {
            if let fadeIn = context.clip.audioFadeInFrames, fadeIn > 0,
               timelineFrame < context.clip.timelineStartFrame + fadeIn {
                envelope *= max(0, Double(timelineFrame - context.clip.timelineStartFrame) / Double(fadeIn))
            }
            if let fadeOut = context.clip.audioFadeOutFrames, fadeOut > 0,
               timelineFrame >= context.clip.timelineEndFrame - fadeOut {
                envelope *= max(0, Double(context.clip.timelineEndFrame - timelineFrame) / Double(fadeOut))
            }
        }
        for channel in 0..<sourceChannelCount {
            let bufferIndex = isPlanar ? channel : 0
            guard bufferIndex < buffers.count, let raw = buffers[bufferIndex].mData else { continue }
            let sampleIndex = isPlanar ? frame : frame * sourceChannelCount + channel
            let sourceValue: Double
            if isFloat, format.mBitsPerChannel == 32 {
                sourceValue = Double(raw.assumingMemoryBound(to: Float.self)[sampleIndex])
            } else if format.mBitsPerChannel == 16 {
                sourceValue = Double(raw.assumingMemoryBound(to: Int16.self)[sampleIndex]) / 32_768
            } else if format.mBitsPerChannel == 32 {
                sourceValue = Double(raw.assumingMemoryBound(to: Int32.self)[sampleIndex]) / 2_147_483_648
            } else {
                continue
            }
            let processed = context.process(sourceValue, channel: channel)
            let value = processed * envelope
            if isFloat, format.mBitsPerChannel == 32 {
                raw.assumingMemoryBound(to: Float.self)[sampleIndex] = Float(processed)
            } else if format.mBitsPerChannel == 16 {
                raw.assumingMemoryBound(to: Int16.self)[sampleIndex] = Int16(min(32_767, max(-32_768, Int((processed * 32_768).rounded()))))
            } else if format.mBitsPerChannel == 32 {
                raw.assumingMemoryBound(to: Int32.self)[sampleIndex] = Int32(min(2_147_483_647, max(-2_147_483_648, Int64((processed * 2_147_483_648).rounded()))))
            }
            guard channel < channelCount else { continue }
            if channel == 0 {
                leftPeak = max(leftPeak, abs(value))
                leftSquares += value * value
            } else {
                rightPeak = max(rightPeak, abs(value))
                rightSquares += value * value
            }
        }
    }
    if channelCount == 1 {
        rightPeak = leftPeak
        rightSquares = leftSquares
    }
    let denominator = Double(frameCount)
    func dbfs(_ value: Double) -> Double { max(-60, 20 * log10(max(value, 0.001))) }
    for state in context.states {
        state.publish(
            leftPeak: dbfs(leftPeak), rightPeak: dbfs(rightPeak),
            leftRMS: dbfs(sqrt(leftSquares / denominator)), rightRMS: dbfs(sqrt(rightSquares / denominator)),
            channelCount: channelCount
        )
    }
}

private func makeAudioMeterTap(
    states: [AudioMeterState],
    clip: TimelineClip,
    frameRate: FrameRate,
    trackGainDB: Double,
    masterGainDB: Double,
    track: TimelineTrack
) -> MTAudioProcessingTap? {
    let contextPointer = Unmanaged.passRetained(
        AudioMeterTapContext(states: states, clip: clip, frameRate: frameRate, trackGainDB: trackGainDB, masterGainDB: masterGainDB, track: track)
    ).toOpaque()
    var callbacks = MTAudioProcessingTapCallbacks(
        version: kMTAudioProcessingTapCallbacksVersion_0,
        clientInfo: contextPointer,
        init: audioMeterTapInit,
        finalize: audioMeterTapFinalize,
        prepare: audioMeterTapPrepare,
        unprepare: nil,
        process: audioMeterTapProcess
    )
    var tap: MTAudioProcessingTap?
    let status = MTAudioProcessingTapCreate(
        kCFAllocatorDefault,
        &callbacks,
        // Measure and process the dry track before AVAudioMix applies clip,
        // track, master, and fade gains. The tap applies those gains only to
        // its meter reading; AVFoundation applies them once to the output.
        kMTAudioProcessingTapCreationFlag_PreEffects,
        &tap
    )
    guard status == noErr, let tap else {
        Unmanaged<AudioMeterTapContext>.fromOpaque(contextPointer).release()
        return nil
    }
    return tap
}

private extension RGBAColor {
    var cgColor: CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}
