import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

public enum ProjectVisualFrameOrigin: String, Hashable, Sendable {
    case source
    case programOutput
}

/// A transient local frame sample. JPEG bytes stay on-device for Apple Vision
/// classification and deterministic image measurements; they are never sent to
/// an inference provider or written to an analysis cache.
public struct ProjectVisualFrameSample: Hashable, Sendable {
    public var jpegData: Data
    public var timestamp: RationalTime
    public var origin: ProjectVisualFrameOrigin

    public init(jpegData: Data, sourceTime: RationalTime) {
        self.jpegData = jpegData
        self.timestamp = sourceTime
        self.origin = .source
    }

    public init(jpegData: Data, timelineTime: RationalTime) {
        self.jpegData = jpegData
        self.timestamp = timelineTime
        self.origin = .programOutput
    }
}

/// A nearby edit point described in timeline terms so the Mentor can inspect
/// the rendered pictures on both sides without asking a model to find frames.
public struct MentorCutBoundary: Hashable, Sendable {
    public enum Kind: String, Sendable {
        case hardCut
        case pictureLayerChange
        case dissolve
        case fadeIn
        case fadeOut

        public var title: String {
            switch self {
            case .hardCut: "Hard cut"
            case .pictureLayerChange: "Visible picture-layer change"
            case .dissolve: "Overlapping fade / dissolve"
            case .fadeIn: "Video fade in"
            case .fadeOut: "Video fade out"
            }
        }
    }

    public let kind: Kind
    /// The edit range is half-open. A hard cut has the same start and end.
    public let startFrame: Int64
    public let endFrame: Int64
    public let beforeClipID: UUID?
    public let afterClipID: UUID?
    public let selectedClipID: UUID

    public var midpointFrame: Int64 { startFrame + max(0, endFrame - startFrame) / 2 }
    public var durationFrames: Int64 { max(0, endFrame - startFrame) }

    /// At most three exact timeline positions, ordered for low-memory sampling.
    public func sampleFrames(projectDurationFrames: Int64) -> [Int64] {
        guard projectDurationFrames > 0 else { return [] }
        let lastFrame = projectDurationFrames - 1
        let candidates: [Int64]
        switch kind {
        case .hardCut, .pictureLayerChange:
            candidates = [startFrame - 1, startFrame]
        case .dissolve:
            candidates = [startFrame - 1, midpointFrame, endFrame]
        case .fadeIn:
            candidates = [startFrame - 1, midpointFrame, endFrame]
        case .fadeOut:
            candidates = [startFrame - 1, midpointFrame, endFrame < projectDurationFrames ? endFrame : endFrame - 1]
        }
        var seen = Set<Int64>()
        return candidates
            .filter { $0 >= 0 && $0 <= lastFrame && seen.insert($0).inserted }
            .sorted()
            .prefix(3)
            .map { $0 }
    }
}

/// Finds only edit points involving the selected video clip. Detection is
/// deterministic and uses existing clip positions and fade parameters.
public enum MentorCutBoundaryAnalyzer {
    public static func nearest(
        in project: ProjectDocument,
        selectedClipID: UUID,
        focusFrame: Int64,
        toleranceFrames: Int64? = nil
    ) -> MentorCutBoundary? {
        let defaultTolerance = Int64((project.frameRate.framesPerSecond * 0.5).rounded(.up))
        let allowedDistance = max(0, toleranceFrames ?? defaultTolerance)
        let tracksByID = Dictionary(project.tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let visibleVideoClips = project.clips.filter { clip in
            clip.enabled && clip.durationFrames > 0
                && tracksByID[clip.trackID]?.kind == .video
                && tracksByID[clip.trackID]?.isHidden != true
        }
        guard let selected = visibleVideoClips.first(where: { $0.id == selectedClipID }) else { return nil }

        var candidates: [(boundary: MentorCutBoundary, distance: Int64, priority: Int)] = []
        func append(_ boundary: MentorCutBoundary, priority: Int) {
            let distance: Int64
            if focusFrame < boundary.startFrame {
                distance = boundary.startFrame - focusFrame
            } else if focusFrame > boundary.endFrame {
                distance = focusFrame - boundary.endFrame
            } else {
                distance = 0
            }
            guard distance <= allowedDistance else { return }
            candidates.append((boundary, distance, priority))
        }

        // Cross-track overlaps with a video fade are the editor's current
        // representation for a dissolve. The overlap itself defines the
        // transition window; names remain deliberately cautious for overlays.
        for other in visibleVideoClips where other.id != selected.id && other.trackID != selected.trackID {
            let overlapStart = max(selected.timelineStartFrame, other.timelineStartFrame)
            let overlapEnd = min(selected.timelineEndFrame, other.timelineEndFrame)
            guard overlapEnd - overlapStart >= 2 else { continue }

            var fadeWindows: [(start: Int64, end: Int64)] = []
            func appendFadeWindows(for clip: TimelineClip) {
                if let frames = clip.videoFadeInFrames, frames > 1 {
                    let start = max(overlapStart, clip.timelineStartFrame)
                    let end = min(overlapEnd, clip.timelineStartFrame + frames)
                    if end - start > 1 { fadeWindows.append((start, end)) }
                }
                if let frames = clip.videoFadeOutFrames, frames > 1 {
                    let start = max(overlapStart, clip.timelineEndFrame - frames)
                    let end = min(overlapEnd, clip.timelineEndFrame)
                    if end - start > 1 { fadeWindows.append((start, end)) }
                }
            }
            appendFadeWindows(for: selected)
            appendFadeWindows(for: other)
            guard !fadeWindows.isEmpty else { continue }

            let selectedFadesOut = (selected.videoFadeOutFrames ?? 0) > 0
            let otherFadesIn = (other.videoFadeInFrames ?? 0) > 0
            let otherFadesOut = (other.videoFadeOutFrames ?? 0) > 0
            let selectedFadesIn = (selected.videoFadeInFrames ?? 0) > 0
            let outgoing: TimelineClip
            let incoming: TimelineClip
            if selectedFadesOut && otherFadesIn {
                outgoing = selected
                incoming = other
            } else if otherFadesOut && selectedFadesIn {
                outgoing = other
                incoming = selected
            } else if selectedFadesIn && !otherFadesIn {
                outgoing = other
                incoming = selected
            } else if otherFadesIn && !selectedFadesIn {
                outgoing = selected
                incoming = other
            } else if selected.timelineStartFrame <= other.timelineStartFrame {
                outgoing = selected
                incoming = other
            } else {
                outgoing = other
                incoming = selected
            }
            for window in fadeWindows.sorted(by: { $0.start < $1.start }) {
                append(MentorCutBoundary(
                    kind: .dissolve,
                    startFrame: window.start,
                    endFrame: window.end,
                    beforeClipID: outgoing.id,
                    afterClipID: incoming.id,
                    selectedClipID: selectedClipID
                ), priority: 0)
            }
        }

        func appendFade(_ clip: TimelineClip, frames: Int64?, isIn: Bool) {
            guard let frames, frames > 1 else { return }
            let start = isIn ? clip.timelineStartFrame : max(clip.timelineStartFrame, clip.timelineEndFrame - frames)
            let end = isIn ? min(clip.timelineEndFrame, clip.timelineStartFrame + frames) : clip.timelineEndFrame
            guard end - start > 1 else { return }
            append(MentorCutBoundary(
                kind: isIn ? .fadeIn : .fadeOut,
                startFrame: start,
                endFrame: end,
                beforeClipID: isIn ? nil : clip.id,
                afterClipID: isIn ? clip.id : nil,
                selectedClipID: selectedClipID
            ), priority: 1)
        }
        appendFade(selected, frames: selected.videoFadeInFrames, isIn: true)
        appendFade(selected, frames: selected.videoFadeOutFrames, isIn: false)

        var trackOrder: [UUID: Int] = [:]
        for (index, track) in project.tracks.enumerated() { trackOrder[track.id] = index }
        func topVideoClip(at frame: Int64) -> TimelineClip? {
            visibleVideoClips
                .filter { $0.timelineStartFrame <= frame && $0.timelineEndFrame > frame }
                .max { (trackOrder[$0.trackID] ?? -1) < (trackOrder[$1.trackID] ?? -1) }
        }

        // Include visible layer changes such as a B-roll overlay entering or
        // leaving while the selected interview clip continues underneath.
        let hardEditFrames = Set(visibleVideoClips.flatMap { [$0.timelineStartFrame, $0.timelineEndFrame] })
        for frame in hardEditFrames where frame > 0 && frame < project.durationFrames
            && frame >= focusFrame - allowedDistance && frame <= focusFrame + allowedDistance {
            let beforeFrame = frame - 1
            let before = topVideoClip(at: beforeFrame)
            let after = topVideoClip(at: frame)
            guard before?.id != after?.id else { continue }
            let selectedIsActive = (selected.timelineStartFrame <= beforeFrame && selected.timelineEndFrame > beforeFrame)
                || (selected.timelineStartFrame <= frame && selected.timelineEndFrame > frame)
            guard selectedIsActive else { continue }
            append(MentorCutBoundary(
                kind: before?.timelineEndFrame == frame && after?.timelineStartFrame == frame
                    ? .hardCut
                    : .pictureLayerChange,
                startFrame: frame,
                endFrame: frame,
                beforeClipID: before?.id,
                afterClipID: after?.id,
                selectedClipID: selectedClipID
            ), priority: 2)
        }

        return candidates.min { lhs, rhs in
            lhs.distance == rhs.distance ? lhs.priority < rhs.priority : lhs.distance < rhs.distance
        }?.boundary
    }
}

public struct ProjectVisualLuminanceStatistics: Sendable, Equatable {
    public let mean: Double
    public let fifthPercentile: Double
    public let ninetyFifthPercentile: Double
    public let nearBlackPercent: Double
    public let nearWhitePercent: Double
    public let nearBlackThreshold: Double
    public let nearWhiteThreshold: Double

    /// A conservative flag for a frame with essentially no visible picture.
    /// The p95 guard prevents a predominantly dark but still informative frame
    /// from being treated as absent imagery.
    public var isVisuallyBlack: Bool {
        mean <= 1.0 / 128.0
            && ninetyFifthPercentile <= 2.0 / 64.0
            && nearBlackPercent >= 0.98
    }

    public var mentorDescription: String {
        "mean luma \(percent(mean)); p05 luma \(percent(fifthPercentile)); p95 luma \(percent(ninetyFifthPercentile)); near-black pixel share below approximately \(percent(nearBlackThreshold)) luma \(percent(nearBlackPercent)); near-white pixel share above approximately \(percent(nearWhiteThreshold)) luma \(percent(nearWhitePercent))"
    }

    public static func pairedComparisonDescription(
        source: ProjectVisualLuminanceStatistics,
        program: ProjectVisualLuminanceStatistics
    ) -> String {
        func delta(_ programValue: Double, _ sourceValue: Double) -> String {
            let value = (programValue - sourceValue) * 100
            let sign = value > 0 ? "+" : ""
            return "\(sign)\(value.formatted(.number.precision(.fractionLength(1)))) percentage points"
        }

        return "Signed Program-minus-source deltas: mean luma \(delta(program.mean, source.mean)); p05 luma level \(delta(program.fifthPercentile, source.fifthPercentile)); p95 luma level \(delta(program.ninetyFifthPercentile, source.ninetyFifthPercentile)); near-black pixel share \(delta(program.nearBlackPercent, source.nearBlackPercent)); near-white pixel share \(delta(program.nearWhitePercent, source.nearWhitePercent))."
    }

    private func percent(_ value: Double) -> String {
        "\((value * 100).formatted(.number.precision(.fractionLength(1))))%"
    }
}

/// Detects requests where seeing both the unmodified source and the finished
/// timeline image is materially more useful than another Program-only sample.
public enum EditingMentorVisualRequest {
    private static func containsCue(_ cue: String, in text: String) -> Bool {
        var start = text.startIndex
        while start < text.endIndex,
              let range = text.range(of: cue, options: [], range: start..<text.endIndex) {
            let leftIsBoundary = range.lowerBound == text.startIndex
                || !text[text.index(before: range.lowerBound)].isLetter && !text[text.index(before: range.lowerBound)].isNumber
            let rightIsBoundary = range.upperBound == text.endIndex
                || !text[range.upperBound].isLetter && !text[range.upperBound].isNumber
            if leftIsBoundary && rightIsBoundary { return true }
            start = range.upperBound
        }
        return false
    }

    /// These questions need stills on both sides of a nearby timeline edit,
    /// rather than representative frames from the middle of one clip.
    public static func needsCutBoundaryInspection(for question: String) -> Bool {
        let normalized = question.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let audioOnlyCues = [
            "audio transition", "audio crossfade", "music transition", "sound transition", "fade between songs",
            "audio at this cut", "sound at this cut", "dialogue at this cut", "music at this cut",
            "does this cut sound", "does the cut sound", "audio fade at the cut", "sound fade at the cut"
        ]
        let visualEvidenceCues = ["shot", "shots", "video", "picture", "visual", "continuity", "image", "frame", "b-roll"]
        if audioOnlyCues.contains(where: { containsCue($0, in: normalized) }), !visualEvidenceCues.contains(where: { containsCue($0, in: normalized) }) {
            return false
        }
        // A bare mention of a cut or transition can be a metadata question
        // (for example, asking for its time). Require an evaluation of visual
        // continuity before asking for selected frames and a nearby playhead.
        let boundaryCues = ["cut", "transition", "edit point", "shot change", "these shots"]
        let evaluationCues = [
            "continuity", "jump cut", "jarring", "abrupt", "smooth", "flow", "look", "feel",
            "good", "bad", "works", "work", "visibly changes", "visible change", "changes on either side",
            "match cut", "eyeline match", "match on action"
        ]
        return boundaryCues.contains(where: { containsCue($0, in: normalized) })
            && evaluationCues.contains(where: { containsCue($0, in: normalized) })
    }

    /// Identifies questions where the image itself should be the primary
    /// evidence. These requests use a frame-scoped context instead of adding
    /// the selected clip's potentially long transcript to the same prompt.
    public static func needsFrameGroundedContext(for question: String) -> Bool {
        if needsCutBoundaryInspection(for: question) { return true }
        if asksAboutTextOverlays(for: question) { return true }
        let normalized = question.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let cues = [
            "what is happening", "what's happening", "what do you see", "what can you see", "describe this", "describe the shot",
            "compare", "before and after", "which version looks better", "did i improve", "has this improved",
            "how does this look", "what does this look", "what do you think of this clip", "what do you think of this shot",
            "is this shot", "interview shot", "framing", "composition",
            "lighting", "too dark", "too bright", "too warm", "too cool", "too contrasty", "colour", "color",
            "grade", "contrast", "saturation", "crop", "sharp", "focus", "background", "visual", "picture",
            "image", "on screen", "visible", "title overlay", "text overlay",
            "what is in this frame", "what's in this frame", "describe this frame", "how does this frame look",
            "lower third", "improve the image", "improve the composition", "what could improve", "what could be improved", "what would you change"
        ]
        return cues.contains(where: { containsCue($0, in: normalized) })
    }

    /// Overlay wording is relevant only when the user asks about on-screen
    /// graphics. Callers must still treat these entries as timeline metadata,
    /// not proof that a graphic is visible in the attached pixels.
    public static func asksAboutTextOverlays(for question: String) -> Bool {
        let normalized = question.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let cues = [
            "caption appear", "captions appear", "caption visible", "captions visible", "caption placement", "caption position", "caption style",
            "subtitle appear", "subtitles appear", "subtitle visible", "subtitles visible", "subtitle placement", "subtitle position",
            "title overlay", "lower third", "text overlay", "on-screen text", "on screen text", "words on screen"
        ]
        return cues.contains(where: { containsCue($0, in: normalized) })
    }

    public static func needsSourceProgramComparison(for question: String) -> Bool {
        let normalized = question.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let cues = [
            "compare", "before and after", "difference", "which looks better", "does this look better",
            "did i improve", "has this improved", "too warm", "too cool", "too dark", "too bright",
            "too contrasty", "color", "colour", "grade", "contrast", "saturation", "crop", "natural"
        ]
        return cues.contains(where: { containsCue($0, in: normalized) })
    }

    /// Frame-grounded questions need a selected video clip so the Mentor can
    /// inspect the rendered Program instead of answering from text alone.
    /// Keep the question in the editor until suitable picture evidence exists.
    public static func frameInspectionPreflightNotice(
        for question: String,
        hasSelectedVideoClip: Bool
    ) -> String? {
        guard needsFrameGroundedContext(for: question), !hasSelectedVideoClip else { return nil }
        let action = needsSourceProgramComparison(for: question)
            ? "compare its original source with the rendered Program"
            : "inspect its rendered Program frame"
        return "Select a video clip on the timeline to \(action). Your question is still here, and the project has not changed."
    }

    /// Kept as a focused helper for callers and tests that handle only paired
    /// source/Program comparisons.
    public static func sourceProgramComparisonPreflightNotice(
        for question: String,
        hasSelectedVideoClip: Bool
    ) -> String? {
        guard needsSourceProgramComparison(for: question) else { return nil }
        return frameInspectionPreflightNotice(for: question, hasSelectedVideoClip: hasSelectedVideoClip)
    }
}

/// Reduces the same 64-bin luma histogram used by Framewise's scopes into
/// bounded, approximate measurements for Mentor comparisons.
public enum ProjectVisualFrameStatisticsAnalyzer {
    public static func luminance(for sample: ProjectVisualFrameSample) -> ProjectVisualLuminanceStatistics? {
        guard let source = CGImageSourceCreateWithData(sample.jpegData as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(
                source,
                0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 256,
                    kCGImageSourceShouldCacheImmediately: true
                ] as CFDictionary
              ),
              let scopes = FramewiseColorScopeAnalyzer.shared.analyze(frame: image, adjustment: ColorAdjustment()),
              scopes.histogram.count == scopes.histogramBins,
              scopes.histogramBins > 0 else { return nil }

        let bins = scopes.histogram
        let total = bins.reduce(0.0) { $0 + Double(max(0, $1)) }
        guard total > 0 else { return nil }

        let mean = bins.enumerated().reduce(0.0) { partial, entry in
            let (index, count) = entry
            return partial + ((Double(index) + 0.5) / Double(bins.count)) * Double(max(0, count))
        } / total

        func percentile(_ quantile: Double) -> Double {
            let target = total * min(1, max(0, quantile))
            var cumulative = 0.0
            for (index, count) in bins.enumerated() {
                cumulative += Double(max(0, count))
                if cumulative >= target { return (Double(index) + 0.5) / Double(bins.count) }
            }
            return 1
        }

        let edgeBinCount = max(1, Int(ceil(Double(bins.count) * 0.03)))
        let nearBlack = bins.prefix(edgeBinCount).reduce(0.0) { $0 + Double(max(0, $1)) } / total
        let nearWhite = bins.suffix(edgeBinCount).reduce(0.0) { $0 + Double(max(0, $1)) } / total
        return ProjectVisualLuminanceStatistics(
            mean: mean,
            fifthPercentile: percentile(0.05),
            ninetyFifthPercentile: percentile(0.95),
            nearBlackPercent: nearBlack,
            nearWhitePercent: nearWhite,
            nearBlackThreshold: Double(edgeBinCount) / Double(bins.count),
            nearWhiteThreshold: 1 - Double(edgeBinCount) / Double(bins.count)
        )
    }
}

/// Labels the local still samples used to prepare a Mentor request and reports
/// when a sample contains no usable picture detail.
public enum EditingMentorVisualEvidence {
    public static func hasMeasuredBlackSample(_ samples: [ProjectVisualFrameSample]) -> Bool {
        samples.contains {
            ProjectVisualFrameStatisticsAnalyzer.luminance(for: $0)?.isVisuallyBlack == true
        }
    }

    public static func frameNote(for samples: [ProjectVisualFrameSample], question: String) async -> String {
        guard !samples.isEmpty else {
            return "Visual evidence: Framewise did not obtain any sample frames. Visual inspection was unavailable; do not infer what is visible."
        }
        let isCutInspection = EditingMentorVisualRequest.needsCutBoundaryInspection(for: question)
            && samples.count >= 2
            && samples.allSatisfy { $0.origin == .programOutput }
        let labels = samples.enumerated().map { index, sample -> String in
            let timestamp = String(format: "%.2f s", sample.timestamp.seconds)
            let location: String
            if isCutInspection, samples.count == 2 {
                location = index == 0 ? "before cut" : "after cut"
            } else if isCutInspection, index == 0 {
                location = "earlier cut sample"
            } else if isCutInspection, index == samples.count - 1 {
                location = "later cut sample"
            } else if isCutInspection {
                location = "middle cut sample"
            } else {
                location = sample.origin == .source ? "original source" : "rendered Program output"
            }
            let timebase = sample.origin == .source ? "source" : "timeline"
            let image = "sample \(index + 1) (\(location), \(timebase) time \(timestamp))"
            guard let stats = ProjectVisualFrameStatisticsAnalyzer.luminance(for: sample) else {
                return image + " · local image measurement unavailable"
            }
            if stats.isVisuallyBlack {
                return image + " · measured near-black; no reliable subject or action detail"
            }
            return image
        }
        let localClassifications = await ProjectMediaVisionAnalyzer.classifySampledFramesLocally(samples)
        return "Visual evidence was analyzed on this Mac from isolated still samples: \(labels.joined(separator: "; ")). Apple Vision labels: \(localClassifications). The still pixels were not included in the local model request. Labels are coarse, unverified classifications of each sampled moment, not descriptions of every action in a clip. Do not infer motion, continuity, or sound between stills. A measured near-black still provides no reliable subject or action detail."
    }

    public static func deterministicCutReview(for samples: [ProjectVisualFrameSample], question: String) -> String? {
        guard EditingMentorVisualRequest.needsCutBoundaryInspection(for: question),
              samples.count >= 2,
              samples.allSatisfy({ $0.origin == .programOutput }) else { return nil }
        let measurements = samples.map { ProjectVisualFrameStatisticsAnalyzer.luminance(for: $0) }
        guard measurements.contains(where: { $0?.isVisuallyBlack == true }) else { return nil }
        let blackDescriptions = samples.enumerated().compactMap { index, sample -> String? in
            guard measurements[index]?.isVisuallyBlack == true else { return nil }
            let timestamp = String(format: "%.2f s", sample.timestamp.seconds)
            let location: String
            if samples.count == 2 {
                location = index == 0 ? "before-cut still" : "after-cut still"
            } else if index == 0 {
                location = "earlier cut sample"
            } else if index == samples.count - 1 {
                location = "later cut sample"
            } else {
                location = "middle cut sample"
            }
            return "the \(location) at \(timestamp) is measured near-black"
        }
        return "\(blackDescriptions.joined(separator: "; ")). A near-black still has no reliable subject or action detail. These snapshots cannot establish motion, continuity, or sound. Play the Program viewer across the edit and listen to the audio before judging whether the cut flows."
    }

    /// Prevents a visual model from inventing content when the only supplied
    /// picture is measured as black, regardless of whether the question is a
    /// cut review or a single-frame inspection.
    public static func deterministicBlackFrameAnswer(
        for samples: [ProjectVisualFrameSample],
        question: String
    ) -> String? {
        guard EditingMentorVisualRequest.needsFrameGroundedContext(for: question),
              !samples.isEmpty else { return nil }
        if let cutReview = deterministicCutReview(for: samples, question: question) {
            return cutReview
        }
        let blackSamples = samples.enumerated().compactMap { index, sample -> (Int, ProjectVisualFrameSample)? in
            guard ProjectVisualFrameStatisticsAnalyzer.luminance(for: sample)?.isVisuallyBlack == true else { return nil }
            return (index, sample)
        }
        guard !blackSamples.isEmpty else { return nil }
        let descriptions = blackSamples.map { index, sample in
            let timestamp = String(format: "%.2f s", sample.timestamp.seconds)
            let origin = sample.origin == .source ? "source" : "Program"
            return "image \(index + 1) (\(origin) still at \(timestamp))"
        }.joined(separator: "; ")
        return "Framewise measured \(descriptions) as near-black. Those stills provide no reliable subject or action detail, and isolated frames cannot establish motion or continuity. Scrub or play a nearby section to inspect the picture; Ask did not change the timeline."
    }
}

/// Samples a few small frames from each local video and classifies them with
/// Apple's on-device Vision model. It never uploads frames or reads source audio.
public enum ProjectMediaVisionAnalyzer {
    private static let observationCache = ProjectMediaVisionObservationCache()

    /// Converts transient sampled frames to small, timestamp-scoped Apple Vision
    /// labels on-device. The returned text is suitable as bounded model context;
    /// the image bytes themselves never leave this process.
    public static func classifySampledFramesLocally(
        _ samples: [ProjectVisualFrameSample],
        maximumLabelsPerFrame: Int = 5
    ) async -> String {
        let boundedSamples = Array(samples.prefix(3))
        guard !boundedSamples.isEmpty else { return "no frame samples" }
        return await Task.detached(priority: .utility) {
            boundedSamples.enumerated().map { index, sample in
                let label = "sample \(index + 1) at \(String(format: "%.2f", sample.timestamp.seconds)) s"
                if ProjectVisualFrameStatisticsAnalyzer.luminance(for: sample)?.isVisuallyBlack == true {
                    return "\(label): measured near-black; no subject labels"
                }
                guard let source = CGImageSourceCreateWithData(sample.jpegData as CFData, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                    return "\(label): local classification unavailable"
                }
                let request = VNClassifyImageRequest()
                do {
                    try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                    let names = (request.results ?? [])
                        .prefix(max(1, min(8, maximumLabelsPerFrame)))
                        .filter { $0.confidence >= 0.10 }
                        .map { "\($0.identifier) (\(Int(($0.confidence * 100).rounded()))%)" }
                    return names.isEmpty
                        ? "\(label): no confident Apple Vision labels"
                        : "\(label): \(names.joined(separator: ", "))"
                } catch {
                    return "\(label): local classification unavailable"
                }
            }.joined(separator: "; ")
        }.value
    }

    /// Samples at most three small frames from the selected clip's original
    /// source range. The current playhead is included when it falls inside the
    /// selected clip. These are source frames before timeline grading, effects,
    /// transitions, overlays, or audio mixing.
    public static func mentorSourceFrames(
        for clip: TimelineClip,
        asset: MediaAsset,
        projectFrameRate: FrameRate,
        focusFrame: Int64
    ) async throws -> [ProjectVisualFrameSample] {
        let rate = projectFrameRate.framesPerSecond
        let startSeconds = clip.sourceIn.seconds
        let clipDuration = Double(clip.durationFrames) / rate
        guard rate > 0, startSeconds.isFinite, startSeconds >= 0,
              clipDuration.isFinite, clipDuration > 0.08,
              asset.duration.seconds.isFinite, asset.duration.seconds > startSeconds,
              FileManager.default.isReadableFile(atPath: asset.path) else { return [] }

        return try await Task.detached(priority: .utility) {
            try Task.checkCancellation()
            let sourceEnd = min(asset.duration.seconds, startSeconds + clipDuration)
            guard sourceEnd - startSeconds > 0.04 else { return [] }

            let focusIsInsideClip = focusFrame >= clip.timelineStartFrame && focusFrame < clip.timelineEndFrame
            let focusFraction = focusIsInsideClip
                ? Double(focusFrame - clip.timelineStartFrame) / Double(max(1, clip.durationFrames))
                : 0.5
            var fractions: [Double] = []
            for fraction in [0.14, min(0.99, max(0, focusFraction)), 0.86].sorted() {
                if let last = fractions.last, abs(last - fraction) < 0.08 { continue }
                fractions.append(fraction)
            }

            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: asset.url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 512, height: 512)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let sourceFrameRate = asset.nominalFrameRate.isFinite && asset.nominalFrameRate > 0
                ? asset.nominalFrameRate
                : rate

            var samples: [ProjectVisualFrameSample] = []
            for fraction in fractions.prefix(3) {
                try Task.checkCancellation()
                let requestedSeconds = startSeconds + (sourceEnd - startSeconds) * fraction
                let frameAlignedSeconds = (requestedSeconds * sourceFrameRate).rounded() / sourceFrameRate
                let safeSeconds = min(sourceEnd - 0.02, max(startSeconds, frameAlignedSeconds))
                var actualTime = CMTime.invalid
                guard let image = try? generator.copyCGImage(
                    at: CMTime(seconds: safeSeconds, preferredTimescale: 600),
                    actualTime: &actualTime
                ), let sourceTime = try? RationalTime(actualTime),
                   sourceTime.seconds >= startSeconds,
                   sourceTime.seconds < sourceEnd else { continue }

                let data = NSMutableData()
                guard let destination = CGImageDestinationCreateWithData(
                    data,
                    UTType.jpeg.identifier as CFString,
                    1,
                    nil
                ) else { continue }
                CGImageDestinationAddImage(
                    destination,
                    image,
                    [kCGImageDestinationLossyCompressionQuality: 0.52] as CFDictionary
                )
                guard CGImageDestinationFinalize(destination), data.length <= 1_500_000 else { continue }
                samples.append(ProjectVisualFrameSample(jpegData: data as Data, sourceTime: sourceTime))
            }
            return samples.sorted { $0.timestamp.seconds < $1.timestamp.seconds }
        }.value
    }

    /// Samples the selected clip from the actual composed Program timeline.
    /// This uses Framewise's preview/export compositor for visible video layers,
    /// color, transforms, fades, titles and captions, without building audio or
    /// seeking the user's live Program player.
    public static func mentorProgramFrames(
        in project: ProjectDocument,
        selectedClipID: UUID,
        focusFrame: Int64,
        maximumDimension: Int = 960
    ) async throws -> [ProjectVisualFrameSample] {
        guard let clip = project.clips.first(where: { $0.id == selectedClipID }),
              let track = project.tracks.first(where: { $0.id == clip.trackID }),
              track.kind == .video,
              clip.enabled,
              !track.isHidden else { return [] }

        let frameRate = project.frameRate.framesPerSecond
        let visibleStart = max(0, clip.timelineStartFrame)
        let visibleEnd = min(project.durationFrames, clip.timelineEndFrame)
        let visibleDuration = visibleEnd - visibleStart
        guard frameRate > 0, visibleDuration > 2 else { return [] }

        let focusIsInsideClip = focusFrame >= visibleStart && focusFrame < visibleEnd
        let focusFraction = focusIsInsideClip
            ? Double(focusFrame - visibleStart) / Double(max(1, visibleDuration))
            : 0.5
        var offsets: [Int64] = []
        for fraction in [0.14, min(0.99, max(0, focusFraction)), 0.86].sorted() {
            let offset = min(visibleDuration - 1, max(0, Int64((Double(visibleDuration - 1) * fraction).rounded())))
            if let last = offsets.last, abs(last - offset) < 2 { continue }
            offsets.append(offset)
        }

        return try await mentorProgramFrames(
            atTimelineFrames: offsets.map { visibleStart + $0 },
            in: project,
            maximumDimension: maximumDimension
        )
    }

    /// Samples explicit Program timeline frames. Used for edit-boundary checks
    /// where fixed clip-fraction samples would miss the actual cut.
    public static func mentorProgramFrames(
        atTimelineFrames requestedFrames: [Int64],
        in project: ProjectDocument,
        maximumDimension: Int = 960
    ) async throws -> [ProjectVisualFrameSample] {
        let frameRate = project.frameRate
        let durationFrames = project.durationFrames
        guard frameRate.framesPerSecond > 0, durationFrames > 0 else { return [] }
        var seen = Set<Int64>()
        let frames = requestedFrames
            .filter { $0 >= 0 && $0 < durationFrames && seen.insert($0).inserted }
            .sorted()
            .prefix(3)
            .map { $0 }
        guard !frames.isEmpty else { return [] }

        // Reuse the preview/export compositor; no audio graph is built.
        let composition = try await VideoExporter.makePreviewComposition(
            project,
            includeAudio: false,
            includeCoreAnimationOverlays: true,
            maximumPreviewDimension: max(256, maximumDimension),
            applyColorAdjustments: true,
            rasterizeOverlaysInVideoCompositor: true
        )

        return try await Task.detached(priority: .utility) {
            try Task.checkCancellation()
            let generator = AVAssetImageGenerator(asset: composition.asset)
            generator.videoComposition = composition.videoComposition
            let dimension = max(256, maximumDimension)
            generator.maximumSize = CGSize(width: dimension, height: dimension)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero

            var samples: [ProjectVisualFrameSample] = []
            for requestedFrame in frames {
                try Task.checkCancellation()
                let requestedTime = frameRate.time(forFrame: requestedFrame)
                var actualTime = CMTime.invalid
                guard let image = try? generator.copyCGImage(
                    at: requestedTime.cmTime,
                    actualTime: &actualTime
                ), let timelineTime = try? RationalTime(actualTime),
                   timelineTime.seconds >= 0,
                   timelineTime.seconds < frameRate.time(forFrame: durationFrames).seconds else { continue }

                let data = NSMutableData()
                guard let destination = CGImageDestinationCreateWithData(
                    data,
                    UTType.jpeg.identifier as CFString,
                    1,
                    nil
                ) else { continue }
                CGImageDestinationAddImage(
                    destination,
                    image,
                    [kCGImageDestinationLossyCompressionQuality: 0.52] as CFDictionary
                )
                guard CGImageDestinationFinalize(destination), data.length <= 1_500_000 else { continue }
                samples.append(ProjectVisualFrameSample(jpegData: data as Data, timelineTime: timelineTime))
            }
            return samples.sorted { $0.timestamp.seconds < $1.timestamp.seconds }
        }.value
    }

    /// Returns one source image and one rendered Program image from the same
    /// selected-clip position for an optional before/after comparison.
    public static func mentorSourceAndProgramFrames(
        in project: ProjectDocument,
        selectedClipID: UUID,
        focusFrame: Int64,
        maximumDimension: Int = 960
    ) async throws -> [ProjectVisualFrameSample] {
        guard let clip = project.clips.first(where: { $0.id == selectedClipID }),
              let asset = project.mediaAssets.first(where: { $0.id == clip.assetID }),
              let track = project.tracks.first(where: { $0.id == clip.trackID }),
              track.kind == .video, clip.enabled, !track.isHidden else { return [] }

        let visibleStart = max(0, clip.timelineStartFrame)
        let visibleEnd = min(project.durationFrames, clip.timelineEndFrame)
        guard visibleEnd > visibleStart else { return [] }
        let comparisonFrame = focusFrame >= visibleStart && focusFrame < visibleEnd
            ? focusFrame
            : visibleStart + (visibleEnd - visibleStart) / 2
        let sourceTarget = clip.sourceIn.seconds
            + Double(comparisonFrame - clip.timelineStartFrame) / project.frameRate.framesPerSecond

        let sourceFrames = try await mentorSourceFrames(
            for: clip,
            asset: asset,
            projectFrameRate: project.frameRate,
            focusFrame: comparisonFrame
        )
        let programFrames = try await mentorProgramFrames(
            atTimelineFrames: [comparisonFrame],
            in: project,
            maximumDimension: maximumDimension
        )
        guard let source = sourceFrames.min(by: {
                  abs($0.timestamp.seconds - sourceTarget) < abs($1.timestamp.seconds - sourceTarget)
              }), let program = programFrames.first else {
            return []
        }
        return [source, program]
    }

    static func isWithinSourceSegment(
        _ sourceTime: RationalTime,
        segment: ProjectEditorialFootageSegment,
        projectFrameRate: FrameRate
    ) -> Bool {
        let start = projectFrameRate.time(forFrame: segment.sourceStartFrame).seconds
        let end = projectFrameRate.time(
            forFrame: segment.sourceStartFrame + max(0, segment.durationFrames)
        ).seconds
        return sourceTime.seconds.isFinite
            && sourceTime.seconds >= max(0, start)
            && sourceTime.seconds < end
    }

    /// Picks a small, visually diverse subset for a local multimodal model. This is
    /// retrieval only: the model still chooses whether a segment belongs in the edit.
    public static func visualReviewCandidates(
        from segments: [ProjectEditorialFootageSegment],
        beats: [ProjectEditorialBeatContext],
        creativeBrief: String,
        maximumImages: Int = 10,
        maximumPerAsset: Int = 3
    ) -> [ProjectEditorialFootageSegment] {
        let limit = max(0, maximumImages)
        guard limit > 0 else { return [] }
        func score(_ segment: ProjectEditorialFootageSegment) -> Int {
            beats.reduce(into: 0) { total, beat in
                if ProjectBrollGrounding.isRelevant(segment: segment.context, to: beat.transcript, brief: creativeBrief) {
                    total += 1
                }
            }
        }
        let ranked = segments.enumerated().map { ($0.offset, $0.element, score($0.element)) }
            .filter { $0.2 > 0 }
            .sorted {
                if $0.2 != $1.2 { return $0.2 > $1.2 }
                return $0.0 < $1.0
            }
        var counts: [UUID: Int] = [:]
        var chosen: [(Int, ProjectEditorialFootageSegment)] = []
        for (index, segment, _) in ranked where counts[segment.context.assetID, default: 0] < max(1, maximumPerAsset) {
            chosen.append((index, segment))
            counts[segment.context.assetID, default: 0] += 1
            if chosen.count == limit { break }
        }
        return chosen.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Chooses a small, source-diverse set for an optional local VLM pass. It
    /// deliberately does not prefilter on coarse object labels, which may miss
    /// useful actions or contextual shots.
    public static func visualModelCandidates(
        from segments: [ProjectEditorialFootageSegment],
        maximumSegments: Int = 4,
        maximumPerAsset: Int = 2
    ) -> [ProjectEditorialFootageSegment] {
        let limit = max(0, maximumSegments)
        guard limit > 0 else { return [] }
        let groups = Dictionary(grouping: segments.enumerated(), by: { $0.element.context.assetID })
            .values
            .map { $0.sorted { $0.offset < $1.offset } }
            .sorted { ($0.first?.offset ?? 0) < ($1.first?.offset ?? 0) }
        guard !groups.isEmpty else { return [] }

        var selected: [(Int, ProjectEditorialFootageSegment)] = []
        let firstPassCount = min(limit, groups.count)
        for slot in 0..<firstPassCount {
            let groupIndex = firstPassCount <= 1
                ? 0
                : Int((Double(slot) * Double(groups.count - 1) / Double(firstPassCount - 1)).rounded())
            guard let first = groups[groupIndex].first else { continue }
            selected.append((first.offset, first.element))
        }
        if selected.count < limit, maximumPerAsset > 1 {
            let selectedIDs = Set(selected.map { $0.1.id })
            for ordinal in 1..<maximumPerAsset {
                for group in groups {
                    guard group.count > ordinal else { continue }
                    let candidate = group[ordinal]
                    guard !selectedIDs.contains(candidate.element.id) else { continue }
                    selected.append((candidate.offset, candidate.element))
                    if selected.count == limit { break }
                }
                if selected.count == limit { break }
            }
        }
        return selected.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Returns three bounded JPEG samples in source order for each shot, paired
    /// with the decoded source timestamp. These stay in-process for Apple Vision
    /// classification; only their short labels become model context.
    public static func keyframeSequencesJPEGs(
        for segments: [ProjectEditorialFootageSegment],
        assets: [UUID: MediaAsset],
        projectFrameRate: FrameRate,
        maximumSegments: Int = 4
    ) async throws -> [String: [ProjectVisualFrameSample]] {
        let bounded = Array(segments.prefix(max(0, min(8, maximumSegments))))
        let rate = projectFrameRate.framesPerSecond
        guard rate > 0, !bounded.isEmpty else { return [:] }
        return try await Task.detached(priority: .utility) {
            var result: [String: [ProjectVisualFrameSample]] = [:]
            for segment in bounded {
                try Task.checkCancellation()
                guard let asset = assets[segment.context.assetID],
                      FileManager.default.isReadableFile(atPath: asset.path) else { continue }
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: asset.url))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 512, height: 512)
                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = .zero
                let fractions = [0.12, 0.50, 0.88]
                var frames: [ProjectVisualFrameSample] = []
                for fraction in fractions {
                    try Task.checkCancellation()
                    let offset = Int64((Double(max(0, segment.durationFrames - 1)) * fraction).rounded())
                    let frameIndex = segment.sourceStartFrame + offset
                    let requestedTime = projectFrameRate.time(forFrame: frameIndex).cmTime
                    var actualTime = CMTime.invalid
                    guard let frame = try? generator.copyCGImage(
                        at: requestedTime, actualTime: &actualTime
                    ),
                    let sourceTime = try? RationalTime(actualTime),
                    isWithinSourceSegment(sourceTime, segment: segment, projectFrameRate: projectFrameRate),
                    sourceTime.seconds < asset.duration.seconds else { continue }
                    let mutable = NSMutableData()
                    guard let destination = CGImageDestinationCreateWithData(
                        mutable, UTType.jpeg.identifier as CFString, 1, nil
                    ) else { continue }
                    CGImageDestinationAddImage(
                        destination,
                        frame,
                        [kCGImageDestinationLossyCompressionQuality: 0.58] as CFDictionary
                    )
                    guard CGImageDestinationFinalize(destination) else { continue }
                    frames.append(ProjectVisualFrameSample(
                        jpegData: mutable as Data,
                        sourceTime: sourceTime
                    ))
                }
                if !frames.isEmpty { result[segment.id] = frames }
            }
            return result
        }.value
    }

    public static func analyze(
        _ assets: [MediaAsset],
        maximumAssets: Int = 100,
        samplesPerAsset: Int = 3
    ) async throws -> [ProjectMediaVisualProfile] {
        let boundedAssets = Array(assets.filter { $0.width > 0 && $0.height > 0 }.prefix(max(0, maximumAssets)))
        return try await Task.detached(priority: .userInitiated) {
            var profiles: [ProjectMediaVisualProfile] = []
            for asset in boundedAssets {
                try Task.checkCancellation()
                if let profile = Self.analyzeSynchronously(asset, samplesPerAsset: min(3, max(1, samplesPerAsset))) {
                    profiles.append(profile)
                }
            }
            return profiles
        }.value
    }

    /// Builds a bounded catalogue from contiguous windows of local footage. Each
    /// window has a stable ID and a sampled visual description; exact source frames
    /// stay in the engine-side entry and are not included in the model context.
    public static func analyzeEditorialSegments(
        _ assets: [MediaAsset],
        projectFrameRate: FrameRate,
        excludingAssetIDs: Set<UUID> = [],
        maximumSegmentsPerAsset: Int = 4,
        maximumTotalSegments: Int = 128,
        minimumUsefulDurationSeconds: Double = 1.2
    ) async throws -> [ProjectEditorialFootageSegment] {
        let minimumUsefulDuration = max(0.4, minimumUsefulDurationSeconds)
        let candidates = assets.filter {
            $0.width > 0 && $0.height > 0
                && !excludingAssetIDs.contains($0.id)
                && $0.duration.seconds.isFinite
                && $0.duration.seconds >= minimumUsefulDuration
        }
        let perAssetLimit = max(1, maximumSegmentsPerAsset)
        let totalLimit = max(0, maximumTotalSegments)
        guard totalLimit > 0, !candidates.isEmpty else { return [] }
        return try await Task.detached(priority: .utility) {
            var segments: [ProjectEditorialFootageSegment] = []
            let rate = projectFrameRate.framesPerSecond
            let segmentCounts = candidates.map { asset in
                let usefulCount = max(1, Int((asset.duration.seconds / 3.2).rounded(.down)))
                return min(perAssetLimit, usefulCount)
            }

            // Spread a small analysis budget across the whole bin first, then add
            // more windows per source. This avoids spending Fast mode on only the
            // first few imported files.
            var selectedCounts = Array(repeating: 0, count: candidates.count)
            var remaining = min(totalLimit, segmentCounts.reduce(0, +))
            if candidates.count > remaining {
                for slot in 0..<remaining {
                    let index = remaining <= 1
                        ? 0
                        : Int((Double(slot) * Double(candidates.count - 1) / Double(remaining - 1)).rounded())
                    selectedCounts[index] = 1
                }
            } else {
                selectedCounts = Array(repeating: 1, count: candidates.count)
                remaining -= candidates.count
                var madeProgress = true
                while remaining > 0 && madeProgress {
                    madeProgress = false
                    for index in selectedCounts.indices where selectedCounts[index] < segmentCounts[index] {
                        selectedCounts[index] += 1
                        remaining -= 1
                        madeProgress = true
                        if remaining == 0 { break }
                    }
                }
            }

            for (assetIndex, asset) in candidates.enumerated() where selectedCounts[assetIndex] > 0 {
                try Task.checkCancellation()
                guard FileManager.default.isReadableFile(atPath: asset.path), rate > 0 else { continue }
                let sourceFrameCount = Int64((asset.duration.seconds * rate).rounded(.down))
                guard sourceFrameCount > 0 else { continue }
                let windowFrames = min(sourceFrameCount, max(1, Int64((3.2 * rate).rounded(.down))))
                let count = min(selectedCounts[assetIndex], max(1, Int(sourceFrameCount / windowFrames)))
                let latestStart = sourceFrameCount - windowFrames
                for ordinal in 0..<count {
                    try Task.checkCancellation()
                    let start = count == 1
                        ? latestStart / 2
                        : latestStart * Int64(ordinal) / Int64(count - 1)
                    let length = windowFrames
                    guard length > 0, start >= 0, start + length <= sourceFrameCount else { continue }
                    let sampleFrame = start + length / 2
                    let sampleSeconds = Double(sampleFrame) / rate
                    guard let labels = Self.classifyFrame(asset: asset, seconds: sampleSeconds) else { continue }
                    let labelText = labels.prefix(5).map(\.name).joined(separator: ", ")
                    let description = labelText.isEmpty
                        ? "A short local footage excerpt. Its midpoint sample could not be classified, so its subject should be checked in the viewer."
                        : "A short local footage excerpt whose midpoint sample is classified as \(labelText). These visual categories describe the sampled frame, not every action in the excerpt."
                    let context = ProjectEditorialSegmentContext(
                        id: "\(asset.id.uuidString.lowercased())-segment-\(String(format: "%02d", ordinal + 1))",
                        assetID: asset.id,
                        sourceName: String(asset.name.prefix(120)),
                        semanticDescription: description,
                        availableDurationSeconds: Double(length) / rate,
                        visualLabels: labels
                    )
                    segments.append(ProjectEditorialFootageSegment(
                        context: context,
                        sourceStartFrame: start,
                        durationFrames: length
                    ))
                }
            }
            return segments
        }.value
    }

    public static func visualProfiles(from segments: [ProjectEditorialFootageSegment]) -> [ProjectMediaVisualProfile] {
        Dictionary(grouping: segments, by: { $0.context.assetID })
            .map { assetID, sourceSegments in
                ProjectMediaVisualProfile(
                    assetID: assetID,
                    sampledFrameCount: sourceSegments.count,
                    labels: aggregate(sourceSegments.map { $0.context.visualLabels })
                )
            }
            .sorted { $0.assetID.uuidString < $1.assetID.uuidString }
    }

    /// Reads only existing Apple Vision label-cache entries. This never decodes
    /// frames or runs analysis, so the mentor can reuse prior evidence without
    /// adding work to a read-only question.
    public static func cachedVisualProfiles(
        for assets: [MediaAsset],
        maximumAssets: Int = 20,
        samplesPerAsset: Int = 3
    ) async -> [ProjectMediaVisualProfile] {
        let boundedAssets = Array(assets.filter { $0.width > 0 && $0.height > 0 }.prefix(max(0, min(32, maximumAssets))))
        let boundedSamples = min(3, max(1, samplesPerAsset))
        guard !boundedAssets.isEmpty else { return [] }
        return await Task.detached(priority: .utility) {
            var profiles: [ProjectMediaVisualProfile] = []
            for asset in boundedAssets {
                guard !Task.isCancelled, asset.duration.seconds.isFinite, asset.duration.seconds > 0 else { continue }
                let fractions: [Double] = switch boundedSamples {
                case 1: [0.5]
                case 2: [0.25, 0.75]
                default: [0.18, 0.5, 0.82]
                }
                let observations = fractions.compactMap { fraction -> [ProjectVisualLabel]? in
                    let seconds = min(max(0, asset.duration.seconds - 0.04), max(0, asset.duration.seconds * fraction))
                    return cachedObservation(asset: asset, seconds: seconds)
                }
                guard !observations.isEmpty else { continue }
                profiles.append(ProjectMediaVisualProfile(
                    assetID: asset.id,
                    sampledFrameCount: observations.count,
                    labels: aggregate(observations)
                ))
            }
            return profiles
        }.value
    }

    /// Kept pure so aggregation and evidence thresholds are covered without
    /// depending on the operating system's changing Vision label vocabulary.
    public static func aggregate(_ frameLabels: [[ProjectVisualLabel]], maximumLabels: Int = 8) -> [ProjectVisualLabel] {
        struct Evidence {
            var total: Double = 0
            var observations = 0
        }
        var evidence: [String: Evidence] = [:]
        for frame in frameLabels {
            var bestForFrame: [String: Double] = [:]
            for label in frame where label.confidence.isFinite && (0...1).contains(label.confidence) {
                let name = label.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                bestForFrame[name] = max(bestForFrame[name] ?? 0, label.confidence)
            }
            for (name, confidence) in bestForFrame {
                evidence[name, default: Evidence()].total += confidence
                evidence[name, default: Evidence()].observations += 1
            }
        }
        return evidence.compactMap { name, item -> ProjectVisualLabel? in
            let average = item.total / Double(max(1, item.observations))
            guard item.observations > 1 || average >= 0.18 else { return nil }
            return ProjectVisualLabel(name: name, confidence: average)
        }
        .sorted {
            if $0.confidence != $1.confidence { return $0.confidence > $1.confidence }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        .prefix(max(0, maximumLabels))
        .map { $0 }
    }

    private static func analyzeSynchronously(_ asset: MediaAsset, samplesPerAsset: Int) -> ProjectMediaVisualProfile? {
        guard asset.duration.seconds.isFinite, asset.duration.seconds > 0,
              FileManager.default.isReadableFile(atPath: asset.path) else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: asset.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 512, height: 512)
        let duration = asset.duration.seconds
        let frameFractions: [Double] = switch samplesPerAsset {
        case 1: [0.5]
        case 2: [0.25, 0.75]
        default: [0.18, 0.5, 0.82]
        }
        var observations: [[ProjectVisualLabel]] = []
        for fraction in frameFractions {
            let seconds = min(max(0, duration - 0.04), max(0, duration * fraction))
            if let labels = cachedObservation(asset: asset, seconds: seconds) {
                observations.append(labels)
                continue
            }
            do {
                let time = CMTime(seconds: seconds, preferredTimescale: 600)
                let image = try generator.copyCGImage(at: time, actualTime: nil)
                let request = VNClassifyImageRequest()
                try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                let labels = (request.results ?? []).prefix(6).map {
                    ProjectVisualLabel(name: $0.identifier, confidence: Double($0.confidence))
                }
                observations.append(labels)
                cacheObservation(labels, asset: asset, seconds: seconds)
            } catch {
                continue
            }
        }
        guard !observations.isEmpty else { return nil }
        return ProjectMediaVisualProfile(
            assetID: asset.id,
            sampledFrameCount: observations.count,
            labels: aggregate(observations)
        )
    }

    private static func classifyFrame(asset: MediaAsset, seconds: Double) -> [ProjectVisualLabel]? {
        guard asset.duration.seconds.isFinite, asset.duration.seconds > 0,
              FileManager.default.isReadableFile(atPath: asset.path) else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: asset.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 512, height: 512)
        let safeSeconds = min(max(0, asset.duration.seconds - 0.04), max(0, seconds))
        if let labels = cachedObservation(asset: asset, seconds: safeSeconds) { return labels }
        do {
            let image = try generator.copyCGImage(at: CMTime(seconds: safeSeconds, preferredTimescale: 600), actualTime: nil)
            let request = VNClassifyImageRequest()
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let labels = Array((request.results ?? []).prefix(8).map {
                ProjectVisualLabel(name: $0.identifier, confidence: Double($0.confidence))
            })
            cacheObservation(labels, asset: asset, seconds: safeSeconds)
            return labels
        } catch {
            return nil
        }
    }

    private static func cachedObservation(asset: MediaAsset, seconds: Double) -> [ProjectVisualLabel]? {
        guard let key = try? ProjectMediaVisionObservationCacheKey(
            mediaURL: asset.url,
            sampleTimeSeconds: seconds
        ) else { return nil }
        return observationCache.load(for: key)
    }

    private static func cacheObservation(_ labels: [ProjectVisualLabel], asset: MediaAsset, seconds: Double) {
        guard let key = try? ProjectMediaVisionObservationCacheKey(
            mediaURL: asset.url,
            sampleTimeSeconds: seconds
        ) else { return }
        try? observationCache.store(Array(labels.prefix(8)), for: key)
    }
}
