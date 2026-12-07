import Foundation
import FramewiseCore

struct ProjectEditorialPreparationProgress: Sendable {
    var fractionCompleted: Double
    var message: String
}

struct PreparedEditorialSource: Sendable {
    var project: ProjectDocument
    var cacheHits: Int
    var transcribedSources: Int
    var skippedSources: Int
    var redundantSources: Int
    var redundantAssetIDs: Set<UUID>
    var transcriptCueCount: Int
}

enum ProjectEditorialPreparationError: Error, LocalizedError {
    case noVideoSources
    case noRecognizedSpeech
    case languageNotInstalled(String)
    case noAvailableSpeechLanguage

    var errorDescription: String? {
        switch self {
        case .noVideoSources:
            "Import at least one readable video source before building a project-wide edit."
        case .noRecognizedSpeech:
            "No usable speech transcript was found. Check that an on-device speech language is installed, then try again or add a transcript manually."
        case let .languageNotInstalled(identifier):
            "The on-device \(identifier) speech language is not installed. Install it from the Audio inspector before asking Framewise to analyse this footage. Framewise will not download it without your permission."
        case .noAvailableSpeechLanguage:
            "On-device speech transcription is unavailable on this Mac. Add a transcript manually to create a transcript-led project edit."
        }
    }
}

/// Produces a read-only working copy for the editor's deterministic transcript
/// compiler. Sources are processed serially and transcripts are cached locally.
actor ProjectEditorialMediaPreparer {
    private let speech: any SpeechTranscriptionEngine
    private let cache: LocalTranscriptCache

    init(
        speech: any SpeechTranscriptionEngine = OnDeviceSpeechTranscriptionService(),
        cache: LocalTranscriptCache = LocalTranscriptCache()
    ) {
        self.speech = speech
        self.cache = cache
    }

    func prepare(
        _ source: ProjectDocument,
        localeIdentifier: String,
        progress: @escaping @Sendable (ProjectEditorialPreparationProgress) -> Void
    ) async throws -> PreparedEditorialSource {
        if !source.captions.isEmpty {
            return PreparedEditorialSource(
                project: source, cacheHits: 0, transcribedSources: 0, skippedSources: 0, redundantSources: 0,
                redundantAssetIDs: [],
                transcriptCueCount: source.captions.count
            )
        }

        let primaryTrack = source.tracks.first(where: { $0.kind == .video })
        let primaryClips = source.clips
            .filter { $0.enabled && $0.trackID == primaryTrack?.id }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        let needsPrimarySelection = primaryClips.isEmpty
        let candidateAssets: [MediaAsset]
        if needsPrimarySelection {
            candidateAssets = source.mediaAssets
                .filter { $0.width > 0 && $0.height > 0 && $0.duration.seconds > 0 }
                .sorted {
                    if $0.duration.seconds != $1.duration.seconds { return $0.duration.seconds > $1.duration.seconds }
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
        } else {
            var seen = Set<UUID>()
            candidateAssets = primaryClips.compactMap { clip in
                guard seen.insert(clip.assetID).inserted else { return nil }
                return source.mediaAssets.first(where: { $0.id == clip.assetID })
            }
        }
        guard !candidateAssets.isEmpty else { throw ProjectEditorialPreparationError.noVideoSources }

        var spansByAsset: [UUID: [TranscriptionTimedSpan]] = [:]
        var cacheHits = 0
        var transcribedSources = 0
        var skippedSources = 0
        var redundantSources = 0
        var redundantAssetIDs = Set<UUID>()

        for (index, asset) in candidateAssets.enumerated() {
            try Task.checkCancellation()
            let sourceFrameCount = Int64((asset.duration.seconds * source.frameRate.framesPerSecond).rounded(.down))
            guard sourceFrameCount > 0 else {
                skippedSources += 1
                continue
            }
            let exactDuration = source.frameRate.time(forFrame: sourceFrameCount).seconds
            let cacheKey = try? TranscriptCacheKey(
                mediaURL: asset.url,
                localeIdentifier: localeIdentifier,
                engineRevision: speech.cacheRevision
            )
            if let cacheKey, let cached = cache.load(for: cacheKey) {
                spansByAsset[asset.id] = cached
                cacheHits += 1
                progress(.init(
                    fractionCompleted: (Double(index) + 0.97) / Double(candidateAssets.count),
                    message: "Using saved transcript · \(asset.name) (\(index + 1) of \(candidateAssets.count))"
                ))
                continue
            }

            progress(.init(
                fractionCompleted: Double(index) / Double(candidateAssets.count),
                message: "Transcribing \(asset.name) locally · \(index + 1) of \(candidateAssets.count)"
            ))
            do {
                let result = try await speech.transcribe(
                    SpeechTranscriptionRequest(
                        mediaURL: asset.url,
                        sourceStartSeconds: 0,
                        durationSeconds: exactDuration,
                        timelineStartFrame: 0,
                        clipDurationFrames: sourceFrameCount,
                        frameRate: source.frameRate,
                        localeIdentifier: localeIdentifier
                    )
                ) { update in
                    // Reserve the final few percent for assembling and validating the
                    // temporary timeline after source transcription has completed.
                    let nestedFraction = min(0.97, max(0, update.fractionCompleted))
                    let stage = update.message.hasPrefix("Preparing audio")
                        ? "Preparing audio for \(asset.name) locally"
                        : "Transcribing \(asset.name) locally"
                    progress(.init(
                        fractionCompleted: (Double(index) + nestedFraction) / Double(candidateAssets.count),
                        message: stage
                    ))
                }
                try Task.checkCancellation()
                spansByAsset[asset.id] = result.timedSpans
                transcribedSources += 1
                if let cacheKey { try? cache.store(result.timedSpans, for: cacheKey) }
            } catch is CancellationError {
                throw CancellationError()
            } catch SpeechTranscriptionError.noAudioTrack {
                skippedSources += 1
            } catch {
                // A corrupt, inaccessible, or unsupported source should not erase
                // usable transcripts from the remaining local footage.
                skippedSources += 1
            }
        }

        try Task.checkCancellation()
        var prepared = source
        var allCaptions: [Caption] = []
        var acceptedTranscriptSources: [[TranscriptionTimedSpan]] = []
        if needsPrimarySelection {
            let videoTrack: TimelineTrack
            if let existing = prepared.videoTrack {
                videoTrack = existing
            } else {
                videoTrack = TimelineTrack(name: "V1", kind: .video)
                prepared.tracks.insert(videoTrack, at: prepared.tracks.firstIndex(where: { $0.kind != .video }) ?? prepared.tracks.endIndex)
            }
            let audioTrack: TimelineTrack
            if let existing = prepared.audioTrack {
                audioTrack = existing
            } else {
                audioTrack = TimelineTrack(name: "A1", kind: .audio)
                prepared.tracks.insert(audioTrack, at: prepared.tracks.firstIndex(where: { $0.kind == .captions }) ?? prepared.tracks.endIndex)
            }
            let captionTrackID = ensureCaptionTrack(in: &prepared)
            var destinationFrame: Int64 = 0
            var dialogueSourceCount = 0
            // Put every source with a meaningful on-device transcript in a temporary
            // sequential dialogue reel. The model can select from every interview;
            // imported order only gives cues stable timeline locations.
            for asset in candidateAssets {
                guard let spans = spansByAsset[asset.id],
                      MeaningfulSpeechDetector.containsMeaningfulSpeech(
                        spans, sourceDurationSeconds: asset.duration.seconds
                      ) else { continue }
                if TranscriptRedundancyDetector.isNearDuplicate(spans, of: acceptedTranscriptSources) {
                    redundantSources += 1
                    redundantAssetIDs.insert(asset.id)
                    continue
                }
                let durationFrames = Int64((asset.duration.seconds * prepared.frameRate.framesPerSecond).rounded(.down))
                guard durationFrames > 0, destinationFrame <= Int64.max - durationFrames else { continue }
                let linkedGroupID = UUID()
                prepared.clips.append(TimelineClip(
                    assetID: asset.id, trackID: videoTrack.id, timelineStartFrame: destinationFrame,
                    durationFrames: durationFrames, linkedGroupID: linkedGroupID
                ))
                prepared.clips.append(TimelineClip(
                    assetID: asset.id, trackID: audioTrack.id, timelineStartFrame: destinationFrame,
                    durationFrames: durationFrames, linkedGroupID: linkedGroupID
                ))
                let drafts = TranscriptCueBuilder.build(
                    spans: spans, timelineStartFrame: destinationFrame,
                    clipDurationFrames: durationFrames, frameRate: prepared.frameRate
                )
                allCaptions.append(contentsOf: drafts.map {
                    Caption(
                        trackID: captionTrackID, startFrame: $0.startFrame, endFrame: $0.endFrame,
                        text: $0.text, transcriptionConfidence: $0.confidence,
                        minimumTranscriptionConfidence: $0.minimumConfidence
                    )
                })
                acceptedTranscriptSources.append(spans)
                destinationFrame += durationFrames
                dialogueSourceCount += 1
            }
            guard dialogueSourceCount > 0 else { throw ProjectEditorialPreparationError.noRecognizedSpeech }
        } else {
            let captionTrackID = ensureCaptionTrack(in: &prepared)
            for clip in primaryClips {
                guard let spans = spansByAsset[clip.assetID] else { continue }
                let sourceStart = clip.sourceIn.seconds
                let sourceEnd = sourceStart + prepared.frameRate.time(forFrame: clip.durationFrames).seconds
                let clipped = spans.compactMap { span -> TranscriptionTimedSpan? in
                    let start = max(sourceStart, span.startSeconds)
                    let end = min(sourceEnd, span.endSeconds)
                    guard end > start else { return nil }
                    return TranscriptionTimedSpan(
                        startSeconds: start - sourceStart,
                        endSeconds: end - sourceStart,
                        text: span.text,
                        confidence: span.confidence
                    )
                }
                if TranscriptRedundancyDetector.isNearDuplicate(clipped, of: acceptedTranscriptSources) {
                    redundantSources += 1
                    redundantAssetIDs.insert(clip.assetID)
                    continue
                }
                let drafts = TranscriptCueBuilder.build(
                    spans: clipped, timelineStartFrame: clip.timelineStartFrame,
                    clipDurationFrames: clip.durationFrames, frameRate: prepared.frameRate
                )
                allCaptions.append(contentsOf: drafts.map {
                    Caption(
                        trackID: captionTrackID, startFrame: $0.startFrame, endFrame: $0.endFrame,
                        text: $0.text, transcriptionConfidence: $0.confidence,
                        minimumTranscriptionConfidence: $0.minimumConfidence
                    )
                })
                acceptedTranscriptSources.append(clipped)
            }
        }
        guard !allCaptions.isEmpty else { throw ProjectEditorialPreparationError.noRecognizedSpeech }
        prepared.captions.append(contentsOf: allCaptions)
        try EditEngine.validate(prepared)
        progress(.init(fractionCompleted: 1, message: "Transcript ready · \(allCaptions.count) timed caption cues"))
        return PreparedEditorialSource(
            project: prepared, cacheHits: cacheHits, transcribedSources: transcribedSources,
            skippedSources: skippedSources, redundantSources: redundantSources, redundantAssetIDs: redundantAssetIDs,
            transcriptCueCount: allCaptions.count
        )
    }

    private func ensureCaptionTrack(in project: inout ProjectDocument) -> UUID {
        if let track = project.captionTrack { return track.id }
        let track = TimelineTrack(name: "CC", kind: .captions)
        project.tracks.append(track)
        return track.id
    }

}
