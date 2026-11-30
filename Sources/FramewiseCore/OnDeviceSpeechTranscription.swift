import AVFoundation
import Foundation
import Speech

public struct SpeechTranscriptionLanguage: Identifiable, Hashable, Sendable {
    public var identifier: String
    public var name: String
    public var isInstalled: Bool
    public var id: String { identifier }

    public init(identifier: String, name: String, isInstalled: Bool) {
        self.identifier = identifier
        self.name = name
        self.isInstalled = isInstalled
    }
}

/// Compatibility name for projects and callers that used the original Apple-only type.
public typealias OnDeviceSpeechLanguage = SpeechTranscriptionLanguage

public struct SpeechTranscriptionProgress: Hashable, Sendable {
    public var fractionCompleted: Double
    public var message: String

    public init(fractionCompleted: Double, message: String) {
        self.fractionCompleted = min(1, max(0, fractionCompleted.isFinite ? fractionCompleted : 0))
        self.message = message
    }
}

public struct SpeechTranscriptionRequest: Sendable {
    public var mediaURL: URL
    public var sourceStartSeconds: Double
    public var durationSeconds: Double
    public var timelineStartFrame: Int64
    public var clipDurationFrames: Int64
    public var frameRate: FrameRate
    public var localeIdentifier: String

    public init(
        mediaURL: URL,
        sourceStartSeconds: Double,
        durationSeconds: Double,
        timelineStartFrame: Int64,
        clipDurationFrames: Int64,
        frameRate: FrameRate,
        localeIdentifier: String
    ) {
        self.mediaURL = mediaURL
        self.sourceStartSeconds = sourceStartSeconds
        self.durationSeconds = durationSeconds
        self.timelineStartFrame = timelineStartFrame
        self.clipDurationFrames = clipDurationFrames
        self.frameRate = frameRate
        self.localeIdentifier = localeIdentifier
    }
}

public enum SpeechTranscriptionError: Error, LocalizedError, Equatable {
    case requiresMacOS26
    case recognizerUnavailable
    case unsupportedLanguage(String)
    case languageModelNotInstalled(String)
    case noAudioTrack
    case invalidAudioRange
    case audioExtractionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .requiresMacOS26:
            "On-device transcription requires macOS 26 or later."
        case .recognizerUnavailable:
            "Apple's on-device speech transcriber is unavailable on this Mac."
        case .unsupportedLanguage(let language):
            "The selected speech language (\(language)) is not supported on this Mac."
        case .languageModelNotInstalled(let language):
            "Install the \(language) on-device speech model before transcribing."
        case .noAudioTrack:
            "The selected source has no audio track to transcribe."
        case .invalidAudioRange:
            "The selected clip's audio range is outside the source media."
        case .audioExtractionFailed(let detail):
            "Framewise could not prepare a temporary audio chunk: \(detail)"
        }
    }
}

/// Engine boundary shared by on-device transcription providers. Cache revisions
/// are provider-owned so changing engines never reuses transcripts produced by a
/// different recognizer, while the existing Apple cache key remains stable.
public protocol SpeechTranscriptionEngine: Sendable {
    var identifier: String { get }
    var cacheRevision: String { get }
    var isAvailable: Bool { get }

    func supportedLanguages() async -> [SpeechTranscriptionLanguage]
    func prepareLanguage(
        identifier: String,
        progress onProgress: @escaping @Sendable (Double) -> Void
    ) async throws
    func transcribe(
        _ request: SpeechTranscriptionRequest,
        progress onProgress: @escaping @Sendable (SpeechTranscriptionProgress) -> Void
    ) async throws -> SpeechTranscriptionResult
}

/// Uses Apple's on-device SpeechAnalyzer. Language assets are installed only after the user requests it.
public struct OnDeviceSpeechTranscriptionService: SpeechTranscriptionEngine, Sendable {
    public let identifier = "apple-speech-analyzer"
    public let cacheRevision = "speech-analyzer-v2-confidence"

    public init() {}

    public var isAvailable: Bool {
        if #available(macOS 26.0, *) { return SpeechTranscriber.isAvailable }
        return false
    }

    public func supportedLanguages() async -> [SpeechTranscriptionLanguage] {
        guard #available(macOS 26.0, *) else { return [] }
        let supported = await SpeechTranscriber.supportedLocales
        let installed = Set((await SpeechTranscriber.installedLocales).map(Self.canonicalIdentifier))
        return supported.map { locale in
            let identifier = Self.canonicalIdentifier(locale)
            let name = Locale.current.localizedString(forIdentifier: locale.identifier)
                ?? locale.localizedString(forIdentifier: identifier)
                ?? identifier
            return SpeechTranscriptionLanguage(
                identifier: identifier,
                name: name,
                isInstalled: installed.contains(identifier)
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func prepareLanguage(
        identifier: String,
        progress onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard #available(macOS 26.0, *) else { throw SpeechTranscriptionError.requiresMacOS26 }
        guard SpeechTranscriber.isAvailable else { throw SpeechTranscriptionError.recognizerUnavailable }
        let transcriber = try await Self.makeTranscriber(identifier: identifier)
        let installed = Set((await SpeechTranscriber.installedLocales).map(Self.canonicalIdentifier))
        if installed.contains(Self.canonicalIdentifier(transcriber.selectedLocales[0])) {
            onProgress(1)
            return
        }
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
            onProgress(1)
            return
        }
        let progress = ProgressBox(request.progress)
        let watcher = Task.detached(priority: .utility) {
            while !Task.isCancelled {
                onProgress(progress.value.fractionCompleted)
                if progress.value.isFinished { break }
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        defer { watcher.cancel() }
        try await request.downloadAndInstall()
        onProgress(1)
    }

    /// Preserved for existing Apple-specific callers.
    public func installLanguage(
        identifier: String,
        progress onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try await prepareLanguage(identifier: identifier, progress: onProgress)
    }

    public func transcribe(
        _ request: SpeechTranscriptionRequest,
        progress onProgress: @escaping @Sendable (SpeechTranscriptionProgress) -> Void
    ) async throws -> SpeechTranscriptionResult {
        guard #available(macOS 26.0, *) else { throw SpeechTranscriptionError.requiresMacOS26 }
        guard SpeechTranscriber.isAvailable else { throw SpeechTranscriptionError.recognizerUnavailable }
        guard request.sourceStartSeconds.isFinite, request.sourceStartSeconds >= 0,
              request.durationSeconds.isFinite, request.durationSeconds > 0,
              request.clipDurationFrames > 0 else {
            throw SpeechTranscriptionError.invalidAudioRange
        }
        let transcriber = try await Self.makeTranscriber(identifier: request.localeIdentifier)
        let installed = Set((await SpeechTranscriber.installedLocales).map(Self.canonicalIdentifier))
        guard installed.contains(Self.canonicalIdentifier(transcriber.selectedLocales[0])) else {
            throw SpeechTranscriptionError.languageModelNotInstalled(request.localeIdentifier)
        }

        let asset = AVURLAsset(url: request.mediaURL)
        guard !(try await asset.loadTracks(withMediaType: .audio)).isEmpty else {
            throw SpeechTranscriptionError.noAudioTrack
        }
        let sourceDuration = try await asset.load(.duration).seconds
        guard sourceDuration.isFinite,
              request.sourceStartSeconds + request.durationSeconds <= sourceDuration + 0.05 else {
            throw SpeechTranscriptionError.invalidAudioRange
        }

        let chunks = TranscriptionChunkPlanner.make(durationSeconds: request.durationSeconds)
        guard !chunks.isEmpty else { throw SpeechTranscriptionError.invalidAudioRange }
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseTranscription-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        var transcriptSpans: [TranscriptionTimedSpan] = []
        for chunk in chunks {
            try Task.checkCancellation()
            let chunkFile = temporaryDirectory.appending(path: "chunk-\(chunk.index).m4a")
            let sourceStart = request.sourceStartSeconds + chunk.sourceOffsetSeconds
            try await Self.extractAudioChunk(
                from: asset,
                sourceStartSeconds: sourceStart,
                durationSeconds: chunk.durationSeconds,
                destination: chunkFile
            ) { exportProgress in
                let fraction = TranscriptionProgressMapper.extractingAudio(
                    fraction: exportProgress, chunkIndex: chunk.index, chunkCount: chunks.count
                )
                onProgress(.init(fractionCompleted: fraction, message: "Preparing audio · \(chunk.index + 1) of \(chunks.count)"))
            }

            let transcriber = try await Self.makeTranscriber(identifier: request.localeIdentifier)
            let audioFile = try AVAudioFile(forReading: chunkFile)
            let analyzer = try await SpeechAnalyzer(
                inputAudioFile: audioFile,
                modules: [transcriber],
                options: SpeechAnalyzer.Options(priority: .utility, modelRetention: .whileInUse),
                finishAfterFile: true
            )
            do {
                try await withTaskCancellationHandler {
                    for try await result in transcriber.results {
                        try Task.checkCancellation()
                        let localSpans = Self.spans(from: result)
                        transcriptSpans.append(contentsOf: localSpans.filter(chunk.owns).map(chunk.movingToSourceTime))
                        let withinChunk = min(1, max(0, result.range.end.seconds / chunk.durationSeconds))
                        let fraction = TranscriptionProgressMapper.recognizingSpeech(
                            fraction: withinChunk, chunkIndex: chunk.index, chunkCount: chunks.count
                        )
                        onProgress(.init(
                            fractionCompleted: fraction,
                            message: "Transcribing selected clip · \(chunk.index + 1) of \(chunks.count)"
                        ))
                    }
                } onCancel: {
                    Task { await analyzer.cancelAndFinishNow() }
                }
            } catch {
                await analyzer.cancelAndFinishNow()
                throw error
            }
        }

        let cues = TranscriptCueBuilder.build(
            spans: transcriptSpans,
            timelineStartFrame: request.timelineStartFrame,
            clipDurationFrames: request.clipDurationFrames,
            frameRate: request.frameRate
        )
        onProgress(.init(fractionCompleted: 1, message: cues.isEmpty ? "No speech was recognized." : "Transcript ready for review."))
        return SpeechTranscriptionResult(captions: cues, timedSpans: transcriptSpans)
    }

    @available(macOS 26.0, *)
    private static func makeTranscriber(identifier: String) async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable else { throw SpeechTranscriptionError.recognizerUnavailable }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)),
              canonicalIdentifier(locale) == canonicalIdentifier(Locale(identifier: identifier)) else {
            throw SpeechTranscriptionError.unsupportedLanguage(identifier)
        }
        let preset = SpeechTranscriber.Preset.timeIndexedTranscriptionWithAlternatives
        return SpeechTranscriber(
            locale: locale,
            transcriptionOptions: preset.transcriptionOptions,
            reportingOptions: preset.reportingOptions,
            attributeOptions: preset.attributeOptions.union([.transcriptionConfidence])
        )
    }

    @available(macOS 26.0, *)
    private static func spans(from result: SpeechTranscriber.Result) -> [TranscriptionTimedSpan] {
        var spans: [TranscriptionTimedSpan] = []
        for run in result.text.runs {
            let text = String(result.text[run.range].characters)
            guard !text.isEmpty else { continue }
            if let range = run.audioTimeRange,
               range.start.isNumeric, range.duration.isNumeric,
               range.start.seconds.isFinite, range.duration.seconds.isFinite,
               range.start.seconds >= 0, range.duration.seconds > 0 {
                spans.append(TranscriptionTimedSpan(
                    startSeconds: range.start.seconds,
                    endSeconds: range.end.seconds,
                    text: text,
                    confidence: run.transcriptionConfidence
                ))
            } else if !spans.isEmpty {
                spans[spans.count - 1].text.append(text)
            }
        }
        if !spans.isEmpty { return spans }
        let text = String(result.text.characters)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              result.range.start.seconds.isFinite, result.range.end.seconds.isFinite,
              result.range.start.seconds >= 0, result.range.end.seconds > result.range.start.seconds else { return [] }
        return [TranscriptionTimedSpan(
            startSeconds: result.range.start.seconds,
            endSeconds: result.range.end.seconds,
            text: text
        )]
    }

    private static func canonicalIdentifier(_ locale: Locale) -> String {
        locale.identifier(.bcp47).lowercased()
    }

    @available(macOS 26.0, *)
    private static func extractAudioChunk(
        from asset: AVAsset,
        sourceStartSeconds: Double,
        durationSeconds: Double,
        destination: URL,
        progress onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw SpeechTranscriptionError.audioExtractionFailed("The system could not create an audio exporter.")
        }
        exporter.outputURL = destination
        exporter.outputFileType = .m4a
        exporter.timeRange = CMTimeRange(
            start: CMTime(seconds: sourceStartSeconds, preferredTimescale: 60_000),
            duration: CMTime(seconds: durationSeconds, preferredTimescale: 60_000)
        )
        let box = ExportSessionBox(exporter)
        let watcher = Task.detached(priority: .utility) {
            while !Task.isCancelled {
                onProgress(Double(box.session.progress))
                if box.session.status != .exporting { break }
                try? await Task.sleep(for: .milliseconds(120))
            }
        }
        defer { watcher.cancel() }
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    box.session.exportAsynchronously {
                        switch box.session.status {
                        case .completed:
                            continuation.resume()
                        case .cancelled:
                            continuation.resume(throwing: CancellationError())
                        default:
                            continuation.resume(throwing: box.session.error ?? SpeechTranscriptionError.audioExtractionFailed("Audio export ended with status \(box.session.status.rawValue)."))
                        }
                    }
                }
            } onCancel: {
                box.session.cancelExport()
            }
        } catch {
            throw error
        }
    }

    private final class ProgressBox: @unchecked Sendable {
        let value: Progress
        init(_ value: Progress) { self.value = value }
    }

    private final class ExportSessionBox: @unchecked Sendable {
        let session: AVAssetExportSession
        init(_ session: AVAssetExportSession) { self.session = session }
    }
}
