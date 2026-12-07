import CryptoKit
import Foundation

public struct ProjectVisualLabel: Codable, Hashable, Sendable {
    public var name: String
    public var confidence: Double
    public init(name: String, confidence: Double) { self.name = name; self.confidence = confidence }
}
public struct ProjectMediaVisualProfile: Codable, Hashable, Sendable {
    public var assetID: UUID
    public var sampledFrameCount: Int
    public var labels: [ProjectVisualLabel]
    public init(assetID: UUID, sampledFrameCount: Int, labels: [ProjectVisualLabel]) {
        self.assetID = assetID; self.sampledFrameCount = sampledFrameCount; self.labels = labels
    }
}

public struct ProjectEditorialAssetContext: Codable, Hashable, Sendable {
    public var assetID: UUID
    public var name: String
    public var durationSeconds: Double
    public var width: Int
    public var height: Int
    public var isVideo: Bool
    public var visualLabels: [ProjectVisualLabel]
}

public struct ProjectEditorialClipContext: Codable, Hashable, Sendable {
    public var clipID: UUID
    public var assetID: UUID
    public var trackName: String
    public var trackKind: String
    public var startSeconds: Double
    public var durationSeconds: Double
    public var sourceInSeconds: Double
    public var isEnabled: Bool
}

public struct ProjectEditorialBeatContext: Codable, Hashable, Sendable, Identifiable {
    /// The first included cue ID. The model may return only this stable project ID.
    public var id: UUID
    public var captionIDs: [UUID]
    public var startSeconds: Double
    public var endSeconds: Double
    public var cueCount: Int
    public var isImportant: Bool
    public var transcript: String
    /// Silence or pause between this beat and the previous one, measured from
    /// the imported transcript cues. `nil` means this is the first supplied beat.
    public var speechPauseBeforeSeconds: Double? = nil
    public var transcriptionConfidence: Double? = nil
    public var minimumWordTranscriptionConfidence: Double? = nil
    /// Exact source range retained for this editorial passage, including short
    /// gaps between caption cues. The compiler preserves that full range so
    /// uncaptioned words between cues are not removed from the dialogue.
    public var editorialDurationSeconds: Double? = nil
    public var isGreetingOrIntroduction: Bool = false
    public var isConclusionOrFarewell: Bool = false
    public var isRepeatedStatement: Bool = false
    public var availableDurationSeconds: Double {
        editorialDurationSeconds ?? max(0, endSeconds - startSeconds)
    }

    /// A conservative speech heuristic, not a claim that recognizer punctuation
    /// is perfect. It marks grammatical endings that commonly continue mid-thought.
    public var mayEndMidThought: Bool {
        ProjectEditorialContextBuilder.hasDanglingSpeechEnding(transcript)
    }

    /// A conservative warning for passages that begin with a connective and a
    /// dependent reference. Such a line can be fine in the middle of a sequence,
    /// but is usually a confusing documentary opening without its prior context.
    public var mayBeginMidThought: Bool {
        ProjectEditorialContextBuilder.hasContextDependentOpening(transcript)
    }

    /// A passage that begins with an unresolved connective or ends on a dangling
    /// grammatical unit is a poor first line, even when the passage is usable later.
    public var mayBeIncompleteOpening: Bool {
        mayBeginMidThought || mayEndMidThought
    }
}

/// A local vision model's tentative description of a sampled shot. This is
/// provenance-bearing editorial guidance, never authoritative factual evidence.
public struct ProjectVisualSuggestion: Codable, Hashable, Sendable {
    public var segmentID: String
    public var modelName: String
    public var confidence: Double
    /// Source-media times of the frames used to produce this suggestion.
    /// They come from AVFoundation, not from the vision model. `nil` is kept
    /// for older project and cache entries that predate timestamp provenance.
    public var sampledSourceTimes: [RationalTime]?
    public var summary: String
    public var subjects: [String]
    public var actions: [String]
    public var shotComposition: String
    public var cameraMovement: String
    public var lighting: String
    public var technicalQuality: String
    public var backgroundActivity: [String]

    public init(
        segmentID: String,
        modelName: String,
        confidence: Double,
        sampledSourceTimes: [RationalTime]? = nil,
        summary: String,
        subjects: [String] = [],
        actions: [String] = [],
        shotComposition: String = "",
        cameraMovement: String = "",
        lighting: String = "",
        technicalQuality: String = "",
        backgroundActivity: [String] = []
    ) {
        self.segmentID = segmentID
        self.modelName = modelName
        self.confidence = confidence
        self.sampledSourceTimes = sampledSourceTimes
        self.summary = summary
        self.subjects = subjects
        self.actions = actions
        self.shotComposition = shotComposition
        self.cameraMovement = cameraMovement
        self.lighting = lighting
        self.technicalQuality = technicalQuality
        self.backgroundActivity = backgroundActivity
    }
}

public struct ProjectEditorialDurationTarget: Codable, Hashable, Sendable {
    public var minimumSeconds: Double
    public var maximumSeconds: Double

    public init(minimumSeconds: Double, maximumSeconds: Double) {
        self.minimumSeconds = minimumSeconds
        self.maximumSeconds = maximumSeconds
    }

    public var label: String {
        "\(Int(minimumSeconds / 60))–\(Int(maximumSeconds / 60)) minutes"
    }

    public func contains(_ duration: Double) -> Bool {
        let floatingPointTolerance = 1e-9
        return duration.isFinite
            && duration >= minimumSeconds - floatingPointTolerance
            && duration <= maximumSeconds + floatingPointTolerance
    }
}

/// A safe, model-facing candidate. It describes an already bounded source window;
/// source timestamps and frame counts stay in the engine-side catalog below.
public struct ProjectEditorialSegmentContext: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var assetID: UUID
    public var sourceName: String
    public var semanticDescription: String
    public var availableDurationSeconds: Double
    public var visualLabels: [ProjectVisualLabel]
    /// Optional local-model output. It remains explicitly unverified and must not
    /// be treated as proof for narrative or business claims.
    public var visualSuggestion: ProjectVisualSuggestion? = nil
}

/// Exact source coordinates are never serialized into the model prompt. The model
/// selects `context.id`; deterministic code resolves it to this validated range.
public struct ProjectEditorialFootageSegment: Hashable, Sendable, Identifiable {
    public var id: String { context.id }
    public var context: ProjectEditorialSegmentContext
    public var sourceStartFrame: Int64
    public var durationFrames: Int64

    public init(context: ProjectEditorialSegmentContext, sourceStartFrame: Int64, durationFrames: Int64) {
        self.context = context
        self.sourceStartFrame = sourceStartFrame
        self.durationFrames = durationFrames
    }
}

public enum ProjectBrollRelevanceCategory: String, Codable, Hashable, Sendable {
    case direct
    case contextual
    case illustrative
}

/// Deterministic editorial relevance classification for cutaways. Direct shots
/// depict a topic named in dialogue; contextual shots establish its place,
/// industry, people, or workflow; illustrative shots support an abstract theme
/// without being evidence for a specific claim. A model rationale alone cannot
/// make an unrelated image authoritative.
public enum ProjectBrollGrounding {
    private static let stopWords: Set<String> = [
        "a", "an", "and", "are", "as", "at", "be", "been", "being", "but", "by", "for", "from",
        "had", "has", "have", "he", "her", "him", "his", "i", "in", "into", "is", "it", "its",
        "of", "on", "or", "our", "she", "that", "the", "their", "them", "there", "they", "this",
        "to", "was", "we", "were", "what", "when", "where", "which", "who", "with", "you", "your",
        "uh", "um", "yeah", "okay", "like", "just", "really", "thing", "things", "thought", "work"
    ]
    // Vision's broad person classifications are framing cues, not evidence that
    // a shot depicts the subject named in dialogue. They must not ground a cutaway.
    private static let genericHumanTerms: Set<String> = [
        "adult", "adults", "crowd", "crowds", "group", "groups", "human", "humans",
        "man", "men", "woman", "women", "person", "people", "individual", "individuals"
    ]

    /// A few high-confidence, language-neutral topic families cover common
    /// vocabulary differences in local Vision labels without treating generic
    /// framing words such as "indoor" or "person" as proof of relevance. Parts
    /// of a vehicle can support broad vehicle dialogue, while the more-specific
    /// topic gate below still prevents a wheel shot from standing in for a brake
    /// pad claim.
    private static let conceptFamilies: [[String]] = [
        ["vehicle", "automobile", "car", "truck", "van", "motorcycle", "sportscar", "policecar", "wheel", "tire", "tyre", "rim"],
        ["workshop", "garage", "mechanic", "technician"],
        ["computer", "laptop", "desktop", "phone", "tablet", "screen", "computermonitor", "consumerelectronics"],
        ["software", "website", "email", "message", "digital", "app", "platform"],
        ["document", "paper", "record", "invoice", "report", "history", "receipt", "ledger", "logbook"]
    ]
    private static let specificConceptFamilies: [[String]] = [
        ["brake", "pad"],
        ["engine"],
        ["wheel", "tire", "tyre", "rim"],
        // Keep concrete device types distinct. A computer shot is not evidence
        // for dialogue that specifically says a customer used a phone; the
        // broad electronics family below is suitable only for generic language.
        ["phone", "smartphone", "mobilephone"],
        ["computer", "laptop", "desktop", "monitor", "computermonitor", "workstation"],
        ["tablet", "ipad"]
    ]
    private struct ContextualAssociation {
        var domainTerms: Set<String>
        var workflowTerms: Set<String>
        var visualTerms: Set<String>
    }
    /// These pair broad story/workflow language with scenes that establish a
    /// related setting. They do not override the specific-claim guard above.
    private static let contextualAssociations: [ContextualAssociation] = [
        .init(
            domainTerms: Set(["automotive", "vehicle", "car", "repair", "service", "mechanic", "workshop", "garage"]),
            workflowTerms: Set(["customer", "job", "progress", "platform", "software", "message", "trust", "transparency", "recommendation", "record", "charge", "history", "management", "business"]),
            visualTerms: Set(["workshop", "garage", "mechanic", "technician", "automobile", "vehicle", "car", "truck", "machine", "tool", "wheel", "tire", "rim", "computer", "document", "sign", "building"])
        ),
        .init(
            domainTerms: Set(["business", "company", "shop", "store", "customer", "client"]),
            workflowTerms: Set(["management", "team", "sales", "operation", "service", "workflow", "software", "platform", "progress", "communication", "trust", "transparency", "document", "record", "invoice"]),
            visualTerms: Set(["office", "workplace", "retail", "storefront", "shop", "computer", "document", "paperwork", "meeting", "building", "product", "register", "table"])
        ),
        .init(
            domainTerms: Set(["health", "healthcare", "medical", "patient", "care", "clinic"]),
            workflowTerms: Set(["treatment", "appointment", "record", "software", "platform", "service"]),
            visualTerms: Set(["hospital", "clinic", "nurse", "doctor", "patient", "medical", "computer", "document", "bed", "room"])
        ),
        .init(
            domainTerms: Set(["education", "school", "class", "student", "teacher"]),
            workflowTerms: Set(["lesson", "learning", "training", "course", "software", "platform", "progress"]),
            visualTerms: Set(["school", "classroom", "student", "teacher", "book", "desk", "blackboard", "computer", "presentation"])
        ),
        .init(
            domainTerms: Set(["construction", "site", "contractor", "building"]),
            workflowTerms: Set(["project", "safety", "schedule", "software", "management", "progress"]),
            visualTerms: Set(["construction", "building", "site", "worker", "tool", "machine", "helmet", "scaffold", "crane"])
        ),
        .init(
            domainTerms: Set(["restaurant", "food", "kitchen", "cafe"]),
            workflowTerms: Set(["menu", "order", "customer", "service", "booking", "software", "platform", "management"]),
            visualTerms: Set(["restaurant", "kitchen", "chef", "food", "menu", "table", "cafe", "dining"])
        )
    ]
    private static let abstractThemeTerms: Set<String> = [
        "trust", "transparency", "future", "growth", "opportunity", "challenge", "community",
        "relationship", "care", "quality", "journey", "confidence", "hope", "resilience",
        "belonging", "change", "identity", "values", "ambition", "support"
    ]
    private static let illustrativeVisualTerms: Set<String> = [
        "landscape", "nature", "outdoor", "sky", "water", "forest", "road", "street", "building",
        "window", "light", "sunset", "sunrise", "hands", "book", "page", "city", "team", "collaboration", "meeting",
        "conversation", "smiling", "handshake", "journey"
    ]

    public static func isRelevant(visualLabels: [ProjectVisualLabel], to transcript: String, brief: String? = nil) -> Bool {
        relevance(visualLabels: visualLabels, to: transcript, brief: brief) != nil
    }

    public static func relevance(
        visualLabels: [ProjectVisualLabel],
        to transcript: String,
        brief: String? = nil
    ) -> ProjectBrollRelevanceCategory? {
        let transcriptTerms = informativeTerms(in: transcript).subtracting(genericHumanTerms)
        let contextTerms = transcriptTerms.union(informativeTerms(in: brief ?? "").subtracting(genericHumanTerms))
        guard !transcriptTerms.isEmpty else { return nil }
        let visualTerms = informativeTerms(in: visualLabels.filter { $0.confidence >= 0.20 }.map(\.name).joined(separator: " "))
            .subtracting(genericHumanTerms)
        guard !visualTerms.isEmpty else { return nil }
        let specificTranscriptFamilies = Set(specificConceptFamilies.enumerated().compactMap { index, family in
            transcriptTerms.isDisjoint(with: Set(family)) ? nil : index
        })
        if !specificTranscriptFamilies.isEmpty {
            let specificVisualFamilies = Set(specificConceptFamilies.enumerated().compactMap { index, family in
                visualTerms.isDisjoint(with: Set(family)) ? nil : index
            })
            return !specificTranscriptFamilies.isDisjoint(with: specificVisualFamilies) ? .direct : nil
        }
        if !transcriptTerms.isDisjoint(with: visualTerms) { return .direct }
        let transcriptFamilies = Set(conceptFamilies.enumerated().compactMap { index, family in
            transcriptTerms.isDisjoint(with: Set(family)) ? nil : index
        })
        let visualFamilies = Set(conceptFamilies.enumerated().compactMap { index, family in
            visualTerms.isDisjoint(with: Set(family)) ? nil : index
        })
        if !transcriptFamilies.isDisjoint(with: visualFamilies) { return .contextual }
        if contextualAssociations.contains(where: { association in
            !contextTerms.isDisjoint(with: association.domainTerms)
                && !contextTerms.isDisjoint(with: association.workflowTerms)
                && !visualTerms.isDisjoint(with: association.visualTerms)
        }) { return .contextual }
        if !transcriptTerms.isDisjoint(with: abstractThemeTerms),
           !visualTerms.isDisjoint(with: illustrativeVisualTerms) { return .illustrative }
        return nil
    }

    public static func hasStrongLabelEvidence(segment: ProjectEditorialSegmentContext, to transcript: String, brief: String? = nil) -> Bool {
        isRelevant(visualLabels: segment.visualLabels, to: transcript, brief: brief)
    }

    /// Returns a small, stable shortlist for one dialogue passage. This only
    /// ranks segments that already pass the same conservative evidence check
    /// used by validation; ranking never makes an otherwise unsupported shot
    /// eligible. Exact subject words rank ahead of broad concept-family matches.
    public static func rankedCandidates(
        _ segments: [ProjectEditorialFootageSegment],
        for transcript: String,
        limit: Int,
        brief: String? = nil
    ) -> [ProjectEditorialFootageSegment] {
        guard limit > 0 else { return [] }
        let transcriptTerms = informativeTerms(in: transcript).subtracting(genericHumanTerms)
        guard !transcriptTerms.isEmpty else { return [] }

        let ranked = segments.compactMap { segment -> (segment: ProjectEditorialFootageSegment, exact: Int, family: Int, confidence: Double)? in
            guard segment.context.availableDurationSeconds >= 0.4,
                  isRelevant(segment: segment.context, to: transcript, brief: brief) else { return nil }
            let labels = segment.context.visualLabels.filter { $0.confidence >= 0.20 }
            var visualTerms = informativeTerms(in: labels.map(\.name).joined(separator: " "))
                .subtracting(genericHumanTerms)
            var confidence = labels.map(\.confidence).filter { $0.isFinite && (0...1).contains($0) }.max() ?? 0
            if let suggestion = segment.context.visualSuggestion,
               suggestion.segmentID == segment.id,
               suggestion.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
               suggestion.confidence.isFinite,
               suggestion.confidence >= minimumVisionObservationConfidence,
               suggestion.subjects.count <= 4, suggestion.actions.count <= 4,
               (suggestion.subjects + suggestion.actions).allSatisfy({
                   let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                   return !value.isEmpty && value.count <= 64
               }) {
                visualTerms.formUnion(informativeTerms(in: (suggestion.subjects + suggestion.actions).joined(separator: " ")))
                confidence = max(confidence, suggestion.confidence)
            }
            let exactMatches = transcriptTerms.intersection(visualTerms).count
            let transcriptFamilies = Set(conceptFamilies.enumerated().compactMap { index, family in
                transcriptTerms.isDisjoint(with: Set(family)) ? nil : index
            })
            let visualFamilies = Set(conceptFamilies.enumerated().compactMap { index, family in
                visualTerms.isDisjoint(with: Set(family)) ? nil : index
            })
            let familyMatches = transcriptFamilies.intersection(visualFamilies).count
            return (segment, exactMatches, familyMatches, confidence)
        }
        return ranked.sorted { left, right in
            if left.exact != right.exact { return left.exact > right.exact }
            if left.family != right.family { return left.family > right.family }
            if left.confidence != right.confidence { return left.confidence > right.confidence }
            if left.segment.context.sourceName != right.segment.context.sourceName {
                return left.segment.context.sourceName.localizedStandardCompare(right.segment.context.sourceName) == .orderedAscending
            }
            if left.segment.sourceStartFrame != right.segment.sourceStartFrame {
                return left.segment.sourceStartFrame < right.segment.sourceStartFrame
            }
            return left.segment.id < right.segment.id
        }.prefix(limit).map(\.segment)
    }

    /// Prefer deterministic Apple Vision labels. When those labels are too broad,
    /// a high-confidence local vision description may provide a second route to
    /// relevance, but only through concrete observed subjects or actions. Framing,
    /// lighting, quality, summaries, and the language model's editorial rationale
    /// never count as topical evidence.
    public static func isRelevant(segment: ProjectEditorialSegmentContext, to transcript: String, brief: String? = nil) -> Bool {
        relevance(segment: segment, to: transcript, brief: brief) != nil
    }

    public static func relevance(
        segment: ProjectEditorialSegmentContext,
        to transcript: String,
        brief: String? = nil
    ) -> ProjectBrollRelevanceCategory? {
        if let category = relevance(visualLabels: segment.visualLabels, to: transcript, brief: brief) { return category }
        guard let suggestion = segment.visualSuggestion,
              suggestion.segmentID == segment.id,
              !suggestion.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              suggestion.modelName.count <= 120,
              suggestion.confidence.isFinite,
              suggestion.confidence >= minimumVisionObservationConfidence,
              suggestion.subjects.count <= 4, suggestion.actions.count <= 4,
              (suggestion.subjects + suggestion.actions).allSatisfy({
                  let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                  return !value.isEmpty && value.count <= 64
              }) else { return nil }
        let observedDetails = (suggestion.subjects + suggestion.actions)
            .joined(separator: " ")
            .prefix(800)
        guard !observedDetails.isEmpty else { return nil }
        return relevance(
            visualLabels: [ProjectVisualLabel(name: String(observedDetails), confidence: 1)],
            to: transcript,
            brief: brief
        )
    }

    public static func reliesOnUnverifiedVision(
        segment: ProjectEditorialSegmentContext,
        to transcript: String,
        brief: String? = nil
    ) -> Bool {
        !hasStrongLabelEvidence(segment: segment, to: transcript, brief: brief)
            && isRelevant(segment: segment, to: transcript, brief: brief)
    }

    /// The producer's confidence is explicitly uncalibrated. This conservative
    /// threshold is an eligibility gate, not a probability that a description is true.
    public static let minimumVisionObservationConfidence = 0.78

    private static func informativeTerms(in text: String) -> Set<String> {
        Set(text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).compactMap { raw in
            guard !raw.isEmpty else { return nil }
            var word = raw
            if word.count > 5, word.hasSuffix("ies") {
                word = String(word.dropLast(3)) + "y"
            } else if word.count > 5, word.hasSuffix("s") {
                word = String(word.dropLast())
            }
            guard word.count >= 3, !stopWords.contains(word) else { return nil }
            return word
        })
    }
}

public struct ProjectEditorialRequest: Hashable, Sendable {
    public var projectID: UUID
    /// Used to reject a plan if the project changes while local inference is running.
    public var projectSnapshotToken: String
    public var creativeBrief: String
    public var requestedDuration: ProjectEditorialDurationTarget?
    public var frameRate: FrameRate
    public var projectDurationSeconds: Double
    public var hasVideoTimeline: Bool
    public var assets: [ProjectEditorialAssetContext]
    public var clips: [ProjectEditorialClipContext]
    public var beats: [ProjectEditorialBeatContext]
    /// Number of transcript cues excluded only because the context builder's
    /// complete-passage budget was reached. Those cues remain in the project.
    public var omittedTranscriptCueCount: Int = 0
    /// Number of complete passages omitted later to fit the selected model budget.
    /// The original captions and source project remain unchanged.
    public var omittedTranscriptPassageCount: Int = 0
    public var segments: [ProjectEditorialSegmentContext]
    public var segmentCatalog: [ProjectEditorialFootageSegment]
    public var primaryVideoAssetIDs: Set<UUID>
}

/// Deterministically chooses a runtime-valid subsequence from the model's
/// narrative order. The model supplies editorial priority and order; Framewise
/// owns exact durations and retains all protected opening and closing passages.
public enum ProjectEditorialRuntimeOptimizer {
    public struct Selection: Sendable {
        public var beatIDs: [UUID]
        public var warning: String?
    }

    public static func selectBestEffort(
        orderedBeatIDs: [UUID], requiredBeatIDs: Set<UUID> = [], request: ProjectEditorialRequest
    ) throws -> Selection {
        do {
            return Selection(beatIDs: try select(orderedBeatIDs: orderedBeatIDs, requiredBeatIDs: requiredBeatIDs, request: request), warning: nil)
        } catch let error as ProjectEditorialPlanError {
            guard case let .invalidPlan(reason) = error,
                  reason.contains("maximum available duration") || reason.contains("could not reach")
                    || reason.contains("protected narrative passages exceed the requested runtime") else { throw error }
            guard let target = request.requestedDuration else { throw error }
            let ids = Array(Set(orderedBeatIDs)).filter { id in request.beats.contains(where: { $0.id == id }) }
            guard !ids.isEmpty else { throw error }
            let ordered = orderedBeatIDs.filter { ids.contains($0) }
            let anchors = Set([ordered.first, ordered.last].compactMap { $0 })
            let anchorDuration = anchors.compactMap { id in request.beats.first(where: { $0.id == id })?.availableDurationSeconds }.reduce(0, +)
            let chosen: [UUID]
            if anchorDuration > target.maximumSeconds {
                // Keep the model's intended opening and ending even when those
                // two complete thoughts alone exceed a duration preference.
                chosen = ordered.filter(anchors.contains)
            } else {
                chosen = try selectBestBelowMinimum(orderedBeatIDs: ordered, requiredBeatIDs: anchors, maximumSeconds: target.maximumSeconds, request: request)
            }
            let duration = chosen.compactMap { id in request.beats.first(where: { $0.id == id })?.availableDurationSeconds }.reduce(0, +)
            let warning = "Requested runtime was not achievable from the available relevant complete passages. This reviewable draft is \(Int(duration.rounded())) seconds for a \(Int(target.minimumSeconds))–\(Int(target.maximumSeconds))-second request; inspect the duration before approval."
            return Selection(beatIDs: chosen, warning: warning)
        }
    }

    private static func selectBestBelowMinimum(orderedBeatIDs: [UUID], requiredBeatIDs: Set<UUID>, maximumSeconds: Double, request: ProjectEditorialRequest) throws -> [UUID] {
        let beats = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        guard requiredBeatIDs.isSubset(of: Set(orderedBeatIDs)), requiredBeatIDs.allSatisfy({ beats[$0] != nil }) else {
            throw ProjectEditorialPlanError.invalidPlan("the reviewable draft has an unavailable narrative anchor")
        }
        let rate = request.frameRate.framesPerSecond
        let maximum = Int((maximumSeconds * rate).rounded(.down))
        let required = requiredBeatIDs.reduce(0) { $0 + Int((beats[$1]!.availableDurationSeconds * rate).rounded()) }
        guard required <= maximum else { throw ProjectEditorialPlanError.invalidPlan("protected narrative anchors exceed the requested maximum duration") }
        var nonOverlapping: [UUID] = []
        for id in orderedBeatIDs where !requiredBeatIDs.contains(id) {
            guard let beat = beats[id] else { continue }
            let conflicts = (Array(requiredBeatIDs) + nonOverlapping).contains { acceptedID in
                guard let accepted = beats[acceptedID] else { return false }
                return max(accepted.startSeconds, beat.startSeconds) < min(accepted.endSeconds, beat.endSeconds) - 0.05
            }
            if !conflicts { nonOverlapping.append(id) }
        }
        let middle = nonOverlapping.compactMap { id -> (UUID, Int)? in
            guard let beat = beats[id] else { return nil }
            return (id, Int((beat.availableDurationSeconds * rate).rounded()))
        }
        var dp: [[UUID]?] = Array(repeating: nil, count: max(0, maximum - required) + 1)
        dp[0] = []
        for (id, frames) in middle where frames > 0 && frames < dp.count {
            for total in stride(from: dp.count - 1 - frames, through: 0, by: -1) {
                if let prior = dp[total], dp[total + frames] == nil { dp[total + frames] = prior + [id] }
            }
        }
        guard let bestIndex = dp.indices.last(where: { dp[$0] != nil }), let best = dp[bestIndex] else {
            return orderedBeatIDs.filter(requiredBeatIDs.contains)
        }
        let included = Set(best).union(requiredBeatIDs)
        return orderedBeatIDs.filter(included.contains)
    }

    public static func select(
        orderedBeatIDs: [UUID],
        requiredBeatIDs: Set<UUID> = [],
        request: ProjectEditorialRequest
    ) throws -> [UUID] {
        guard let target = request.requestedDuration else { return orderedBeatIDs }
        guard Set(orderedBeatIDs).count == orderedBeatIDs.count else {
            throw ProjectEditorialPlanError.invalidPlan("the runtime selector received repeated transcript IDs")
        }
        let beatsByID = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        guard orderedBeatIDs.allSatisfy({ beatsByID[$0] != nil }), requiredBeatIDs.isSubset(of: Set(orderedBeatIDs)) else {
            throw ProjectEditorialPlanError.invalidPlan("the runtime selector received an unavailable protected passage")
        }
        let rate = request.frameRate.framesPerSecond
        let requiredBeats = requiredBeatIDs.compactMap { beatsByID[$0] }
        guard requiredBeats.count == requiredBeatIDs.count else {
            throw ProjectEditorialPlanError.invalidPlan("the runtime selector could not measure a protected passage")
        }
        let requiredFrames = requiredBeats.reduce(Int64(0)) {
            $0 + frameDuration(for: $1, framesPerSecond: rate)
        }
        let minimumFrames = Int64(ceil(target.minimumSeconds * rate - 1e-9))
        let maximumFrames = Int64(floor(target.maximumSeconds * rate + 1e-9))
        guard requiredFrames <= maximumFrames else {
            throw ProjectEditorialPlanError.invalidPlan("the protected narrative passages exceed the requested runtime")
        }
        let remainingMinimum = max(0, minimumFrames - requiredFrames)
        let remainingMaximum = maximumFrames - requiredFrames
        guard remainingMaximum <= Int64(Int.max - 1) else {
            throw ProjectEditorialPlanError.invalidPlan("the requested runtime exceeds the deterministic selector limit")
        }
        var nonOverlappingCandidateIDs: [UUID] = []
        for id in orderedBeatIDs where !requiredBeatIDs.contains(id) {
            guard let beat = beatsByID[id] else { continue }
            let conflicts = (Array(requiredBeatIDs) + nonOverlappingCandidateIDs).contains { acceptedID in
                guard let accepted = beatsByID[acceptedID] else { return false }
                return max(accepted.startSeconds, beat.startSeconds) < min(accepted.endSeconds, beat.endSeconds) - 0.05
            }
            if !conflicts { nonOverlappingCandidateIDs.append(id) }
        }
        let candidateDurations = nonOverlappingCandidateIDs.compactMap { id -> (UUID, Int)? in
            guard let beat = beatsByID[id] else { return nil }
            let frames = frameDuration(for: beat, framesPerSecond: rate)
            guard frames > 0, frames <= remainingMaximum else { return nil }
            return (id, Int(frames))
        }
        let availableCandidateFrames = candidateDurations.reduce(0) { $0 + $1.1 }
        let stateLimit = min(Int(remainingMaximum), availableCandidateFrames)
        guard remainingMinimum <= stateLimit else {
            let availableSeconds = Double(requiredFrames + Int64(availableCandidateFrames)) / rate
            throw ProjectEditorialPlanError.invalidPlan(
                "the selected narrative pool cannot reach the requested runtime without cutting a passage; its maximum available duration is \(String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), availableSeconds)) seconds"
            )
        }
        let stateCount = stateLimit + 1
        let decisionCellCount = candidateDurations.count.multipliedReportingOverflow(by: stateCount)
        guard !decisionCellCount.overflow,
              decisionCellCount.partialValue <= 512_000_000 else {
            throw ProjectEditorialPlanError.invalidPlan("the candidate pool is too large for bounded deterministic runtime selection")
        }
        let decisionByteCount = (decisionCellCount.partialValue + 7) / 8
        var decisions = [UInt8](repeating: 0, count: decisionByteCount)
        var bestScores = Array(repeating: -Double.infinity, count: stateCount)
        bestScores[0] = 0
        let midpointFrames = (minimumFrames + maximumFrames) / 2
        let candidateCount = candidateDurations.count

        for (rank, candidate) in candidateDurations.enumerated() {
            let duration = candidate.1
            guard let beat = beatsByID[candidate.0], duration <= stateLimit else { continue }
            let quality = editorialScore(beat, rank: rank, candidateCount: candidateCount)
            if stateLimit >= duration {
                for priorDuration in stride(from: stateLimit - duration, through: 0, by: -1) {
                    let priorScore = bestScores[priorDuration]
                    guard priorScore.isFinite else { continue }
                    let combinedDuration = priorDuration + duration
                    let score = priorScore + quality
                    if score > bestScores[combinedDuration] {
                        bestScores[combinedDuration] = score
                        let cell = rank * stateCount + combinedDuration
                        decisions[cell >> 3] |= UInt8(1 << (cell & 7))
                    }
                }
            }
        }

        let validDurations = (Int(remainingMinimum)...stateLimit).filter { bestScores[$0].isFinite }
        guard let chosenDuration = validDurations.min(by: { lhs, rhs in
            let leftDistance = abs(Int64(lhs) + requiredFrames - midpointFrames)
            let rightDistance = abs(Int64(rhs) + requiredFrames - midpointFrames)
            if leftDistance != rightDistance { return leftDistance < rightDistance }
            return bestScores[lhs] > bestScores[rhs]
        }) else {
            let availableSeconds = Double(requiredFrames + Int64(availableCandidateFrames)) / rate
            throw ProjectEditorialPlanError.invalidPlan(
                "the selected narrative pool cannot reach the requested runtime without cutting a passage; its maximum available duration is \(String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), availableSeconds)) seconds"
            )
        }

        var chosenMiddle = Set<UUID>()
        var remainingFrames = chosenDuration
        for rank in candidateDurations.indices.reversed() {
            let cell = rank * stateCount + remainingFrames
            let selected = decisions[cell >> 3] & UInt8(1 << (cell & 7)) != 0
            guard selected else { continue }
            chosenMiddle.insert(candidateDurations[rank].0)
            remainingFrames -= candidateDurations[rank].1
        }
        let result = orderedBeatIDs.filter { requiredBeatIDs.contains($0) || chosenMiddle.contains($0) }
        try ProjectEditorialPlanCompiler.validateRequestedDuration(beatIDs: result, request: request)
        return result
    }

    /// Only offer whole, non-overlapping passages whose exact frame count
    /// already meets the target. The editor (not this search) chooses whether
    /// a same-topic replacement is a good narrative fit.
    static func repairOptions(orderedBeatIDs: [UUID], request: ProjectEditorialRequest) -> [[UUID]] {
        guard let target = request.requestedDuration,
              !orderedBeatIDs.isEmpty, orderedBeatIDs.count <= 48,
              Set(orderedBeatIDs).count == orderedBeatIDs.count,
              (try? ProjectEditorialPlanCompiler.validateRequestedDuration(beatIDs: orderedBeatIDs, request: request)) == nil
        else { return [] }
        let byID = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        let selected = orderedBeatIDs.compactMap { byID[$0] }
        guard selected.count == orderedBeatIDs.count else { return [] }
        let rate = request.frameRate.framesPerSecond
        guard rate.isFinite, rate > 0, target.minimumSeconds.isFinite, target.maximumSeconds.isFinite,
              target.minimumSeconds >= 0, target.maximumSeconds >= target.minimumSeconds,
              target.maximumSeconds * rate < Double(Int32.max),
              selected.allSatisfy({ $0.availableDurationSeconds.isFinite &&
                  $0.availableDurationSeconds >= 0 && $0.availableDurationSeconds * rate < Double(Int32.max) })
        else { return [] }
        let lo = Int64(ceil(target.minimumSeconds * rate - 1e-9))
        let hi = Int64(floor(target.maximumSeconds * rate + 1e-9))
        guard lo <= hi else { return [] }
        let durations = selected.map { frameDuration(for: $0, framesPerSecond: rate) }
        let original = durations.reduce(0, +)
        let available = request.beats.filter {
            !orderedBeatIDs.contains($0.id) && !$0.isRepeatedStatement &&
            !$0.mayBeIncompleteOpening && !$0.mayEndMidThought &&
            $0.availableDurationSeconds.isFinite && $0.availableDurationSeconds > 0 &&
            $0.availableDurationSeconds * rate < Double(Int32.max)
        }
        let ignored: Set<String> = ["about", "after", "also", "because", "been", "before", "could", "from", "have",
            "just", "like", "more", "only", "really", "said", "some", "that", "their", "them", "then", "there",
            "these", "they", "this", "those", "very", "want", "what", "when", "where", "which", "will", "with", "would", "your"]
        func words(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 4 }.map(String.init)).subtracting(ignored)
        }
        let selectedTerms = selected.map { words($0.transcript) }
        let storyTerms = selectedTerms.reduce(words(request.creativeBrief)) { $0.union($1) }
        let candidateTerms = Dictionary(uniqueKeysWithValues: available.map { ($0.id, words($0.transcript)) })
        let positionOrder = selected.indices.sorted { a, b in
            let aAnchor = a == 0 || a == selected.count - 1
            let bAnchor = b == 0 || b == selected.count - 1
            return aAnchor != bAnchor ? !aAnchor : a < b
        }
        var options: [[[UUID]]] = []
        func overlap(_ a: ProjectEditorialBeatContext, _ b: ProjectEditorialBeatContext) -> Bool {
            max(a.startSeconds, b.startSeconds) < min(a.endSeconds, b.endSeconds) - 0.05
        }
        for position in positionOrder {
            let viable = available.compactMap { candidate -> (ProjectEditorialBeatContext, Double)? in
                let frames = original - durations[position] + frameDuration(for: candidate, framesPerSecond: rate)
                guard (lo...hi).contains(frames),
                      !selected.enumerated().contains(where: { $0.offset != position && overlap($0.element, candidate) })
                else { return nil }
                let terms = candidateTerms[candidate.id] ?? []
                let nearby = max(0, 1 - abs(candidate.startSeconds - selected[position].startSeconds) / 90)
                let score = Double(terms.intersection(selectedTerms[position]).count) * 4
                    + Double(terms.intersection(storyTerms).count) + nearby
                return (candidate, score)
            }.sorted { a, b in
                if a.1 != b.1 { return a.1 > b.1 }
                if a.0.startSeconds != b.0.startSeconds { return a.0.startSeconds < b.0.startSeconds }
                return a.0.id.uuidString < b.0.id.uuidString
            }
            options.append(viable.prefix(2).map { candidate, _ in
                var revised = orderedBeatIDs; revised[position] = candidate.id; return revised
            })
        }
        if original < lo, orderedBeatIDs.count < 48 {
            let insertions = available.filter { candidate in
                let frames = original + frameDuration(for: candidate, framesPerSecond: rate)
                return (lo...hi).contains(frames) && !selected.contains { overlap($0, candidate) }
            }.sorted { a, b in
                let aScore = (candidateTerms[a.id] ?? []).intersection(storyTerms).count
                let bScore = (candidateTerms[b.id] ?? []).intersection(storyTerms).count
                if aScore != bScore { return aScore > bScore }
                if a.startSeconds != b.startSeconds { return a.startSeconds < b.startSeconds }
                return a.id.uuidString < b.id.uuidString
            }
            options.insert(insertions.prefix(2).map { candidate in
                var revised = orderedBeatIDs
                revised.insert(candidate.id, at: max(1, revised.count - 1))
                return revised
            }, at: 0)
        }
        // Give different roles one option each before a second choice per role.
        var suggestions: [[UUID]] = []
        let anchors = Set([orderedBeatIDs.first, orderedBeatIDs.last].compactMap { $0 })
        if let subset = try? select(orderedBeatIDs: orderedBeatIDs, requiredBeatIDs: anchors, request: request),
           subset != orderedBeatIDs {
            suggestions.append(subset)
        }
        for rank in 0..<2 {
            for slot in options where slot.indices.contains(rank) {
                if suggestions.count == 6 { return suggestions }
                let option = slot[rank]
                guard let first = option.first.flatMap({ byID[$0] }),
                      ProjectEditorialReviewEvidence.requiresOpeningContext(selected[0])
                        || !ProjectEditorialReviewEvidence.requiresOpeningContext(first)
                else { continue }
                if (try? ProjectEditorialPlanCompiler.validateRequestedDuration(beatIDs: option, request: request)) != nil {
                    suggestions.append(option)
                }
            }
        }
        return suggestions
    }

    private static func frameDuration(for beat: ProjectEditorialBeatContext, framesPerSecond: Double) -> Int64 {
        Int64((max(0, beat.availableDurationSeconds) * framesPerSecond).rounded(.toNearestOrAwayFromZero))
    }

    private static func editorialScore(
        _ beat: ProjectEditorialBeatContext,
        rank: Int,
        candidateCount: Int
    ) -> Double {
        let rankValue = Double(max(0, candidateCount - rank)) / Double(max(1, candidateCount))
        let confidence = beat.transcriptionConfidence.map { min(1, max(0, $0)) } ?? 0.5
        // A per-passage reward made the runtime selector prefer dozens of short
        // caption fragments: each added another positive score even when a longer
        // complete passage conveyed the same amount of story. Give usable passages
        // a bounded duration reward and charge for each edit point. Five-to-six
        // second beats now win when they tell the same story in the same runtime;
        // brief answers can still survive when explicitly important or required.
        let duration = max(0, beat.availableDurationSeconds)
        let pacingReward = min(1, duration / 6)
        let confidenceAdjustment = (confidence - 0.5) * 0.2
        return (beat.isImportant ? 2.0 : 0)
            + (beat.mayEndMidThought ? -1.0 : 0)
            + (beat.isRepeatedStatement ? -3.0 : 0)
            + pacingReward
            - 0.45
            + confidenceAdjustment
            + rankValue * 0.05
    }
}

/// Creative selection only. Timing, trimming and track choice are engine-owned.
public struct ProjectBrollPlacement: Codable, Hashable, Sendable, Identifiable {
    public var segmentID: String
    public var id: String { segmentID }
    public var anchorBeatID: UUID
    public var rationale: String

    public init(segmentID: String, anchorBeatID: UUID, rationale: String) {
        self.segmentID = segmentID
        self.anchorBeatID = anchorBeatID
        self.rationale = rationale
    }
}

public struct ProjectEditorialOutline: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var intent: String
    public var summary: String
    public var primaryAssetID: UUID?
    public var orderedBeatIDs: [UUID]
}

public struct ProjectEditorialFinishing: Codable, Hashable, Sendable {
    public var brollPlacements: [ProjectBrollPlacement]
    public var openingTitleText: String?
    public var dialogueGainDB: Double?
    public init(brollPlacements: [ProjectBrollPlacement] = [], openingTitleText: String? = nil, dialogueGainDB: Double? = nil) {
        self.brollPlacements = brollPlacements
        self.openingTitleText = openingTitleText
        self.dialogueGainDB = dialogueGainDB
    }
}

/// Read-only critique from Maximum Quality planning. These notes never mutate
/// the compiled edit; they help the editor review the story before applying it.
public struct ProjectEditorialReview: Codable, Hashable, Sendable {
    public var strengths: [String]
    public var risks: [String]
    public init(strengths: [String] = [], risks: [String] = []) {
        self.strengths = strengths
        self.risks = risks
    }
}

public struct ProjectEditorialPlan: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var intent: String
    public var summary: String
    public var primaryAssetID: UUID?
    public var orderedBeatIDs: [UUID]
    public var brollPlacements: [ProjectBrollPlacement]
    public var openingTitleText: String?
    public var dialogueGainDB: Double?
    public var editorialReview: ProjectEditorialReview?
    /// Deterministic preparation/validation caveats shown before the user applies a proposal.
    public var planningWarnings: [String]?

    public init(
        schemaVersion: Int = 1, intent: String, summary: String, primaryAssetID: UUID?,
        orderedBeatIDs: [UUID], brollPlacements: [ProjectBrollPlacement] = [],
        openingTitleText: String? = nil, dialogueGainDB: Double? = nil,
        editorialReview: ProjectEditorialReview? = nil, planningWarnings: [String]? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.intent = intent
        self.summary = summary
        self.primaryAssetID = primaryAssetID
        self.orderedBeatIDs = orderedBeatIDs
        self.brollPlacements = brollPlacements
        self.openingTitleText = openingTitleText
        self.dialogueGainDB = dialogueGainDB
        self.editorialReview = editorialReview
        self.planningWarnings = planningWarnings
    }

    public init(
        outline: ProjectEditorialOutline,
        finishing: ProjectEditorialFinishing,
        editorialReview: ProjectEditorialReview? = nil,
        planningWarnings: [String]? = nil
    ) {
        self.init(
            schemaVersion: outline.schemaVersion, intent: outline.intent, summary: outline.summary,
            primaryAssetID: outline.primaryAssetID, orderedBeatIDs: outline.orderedBeatIDs,
            brollPlacements: finishing.brollPlacements, openingTitleText: finishing.openingTitleText,
            dialogueGainDB: finishing.dialogueGainDB, editorialReview: editorialReview,
            planningWarnings: planningWarnings
        )
    }
}

/// Unverified cutaways are optional. Preview and Apply must use this same
/// selection, and Apply cannot include a changed selection without approval.
public struct ProjectEditorialCutawayReview: Equatable, Sendable {
    public private(set) var selected: Set<String> = []
    private var approved: Set<String> = []

    public init() {}

    public var canApply: Bool { selected.isEmpty || selected == approved }

    public mutating func setIncluded(_ id: String, _ included: Bool, in plan: ProjectEditorialPlan) {
        guard plan.brollPlacements.contains(where: { $0.id == id }),
              selected.contains(id) != included else { return }
        if included { selected.insert(id) } else { selected.remove(id) }
        approved = []
    }

    @discardableResult
    public mutating func approvePreview(selection: Set<String>) -> Bool {
        guard !selection.isEmpty, selected == selection else { return false }
        approved = selection
        return true
    }

    public func previewPlan(from original: ProjectEditorialPlan) -> ProjectEditorialPlan {
        var plan = original
        plan.brollPlacements.removeAll { !selected.contains($0.id) }
        if plan.brollPlacements != original.brollPlacements {
            // Those advisory notes referred to a different cutaway set.
            plan.editorialReview = nil
        }
        return plan
    }

    public func applyPlan(from original: ProjectEditorialPlan) -> ProjectEditorialPlan? {
        canApply ? previewPlan(from: original) : nil
    }
}

/// A review display sourced from selected transcript IDs, never the model's
/// narrative summary. Flags distinguish source evidence from verified facts.
public struct ProjectEditorialReviewEvidence: Sendable {
    public struct Passage: Identifiable, Sendable {
        public let id: UUID
        public let transcript: String
        public let seconds: Double
        public let mayContainQuantities: Bool
        public let hasUncertainSpeech: Bool
        public let mayContainQualification: Bool
        public let nearbyUnselectedQualification: String?
    }

    public let passages: [Passage]
    public let needsOpeningContextCheck: Bool
    public var needsQuantityCheck: Bool { passages.contains(where: \.mayContainQuantities) }
    public var needsSpeechCheck: Bool { passages.contains(where: \.hasUncertainSpeech) }
    public var needsQualificationCheck: Bool {
        passages.contains { $0.mayContainQualification || $0.nearbyUnselectedQualification != nil }
    }

    public init(plan: ProjectEditorialPlan, request: ProjectEditorialRequest) {
        let byID = Dictionary(request.beats.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let chosen = plan.orderedBeatIDs.compactMap { byID[$0] }
        let selectedIDs = Set(plan.orderedBeatIDs)
        let indexByID = Dictionary(request.beats.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let videoClips = request.clips.filter { $0.isEnabled && $0.trackKind == TimelineTrack.Kind.video.rawValue }
        passages = chosen.map { beat in
            let text = beat.transcript
            let quantified = text.range(
                of: #"[\p{N}$€£%]|\b(?:dollars?|cents?|percent(?:age)?|thousand|million|billion)\b"#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil
            let confidence = beat.minimumWordTranscriptionConfidence ?? beat.transcriptionConfidence
            let uncertain = confidence.map { $0.isFinite && $0 >= 0 && $0 < 0.25 } ?? false
            let qualified = Self.containsQualification(text)
            var omitted: String?
            if let index = indexByID[beat.id] {
                for neighborIndex in [index + 1, index - 1] where request.beats.indices.contains(neighborIndex) {
                    let neighbor = request.beats[neighborIndex]
                    guard !selectedIDs.contains(neighbor.id),
                          Self.containsQualification(neighbor.transcript) else { continue }
                    let first = min(beat.startSeconds, neighbor.startSeconds)
                    let last = max(beat.endSeconds, neighbor.endSeconds)
                    let gap = max(beat.startSeconds, neighbor.startSeconds) - min(beat.endSeconds, neighbor.endSeconds)
                    guard gap >= 0, gap <= 3, videoClips.contains(where: {
                        $0.startSeconds <= first + 0.001 && $0.startSeconds + $0.durationSeconds >= last - 0.001
                    }) else { continue }
                    omitted = String(neighbor.transcript.prefix(320))
                    break
                }
            }
            return Passage(id: beat.id, transcript: text, seconds: beat.availableDurationSeconds,
                           mayContainQuantities: quantified, hasUncertainSpeech: uncertain, mayContainQualification: qualified,
                           nearbyUnselectedQualification: omitted)
        }
        needsOpeningContextCheck = chosen.first.map(Self.requiresOpeningContext) ?? false
    }

    private static func containsQualification(_ text: String) -> Bool {
        text.range(
            of: #"\b(?:only if|only when|unless|provided that|not guaranteed|no guarantee|scratch that|i meant|let me correct|that was incorrect|to clarify)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    static func requiresOpeningContext(_ beat: ProjectEditorialBeatContext) -> Bool {
        let opening = beat.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        return beat.mayBeIncompleteOpening || opening.range(
            of: #"^[“"']?(?:(?:this|that) is (?:what|why|where)\b|(?:but|and|so)[, ]+it(?:['’](?:s|d|ll)\b|\s)|(?:but|and|so)[, ]+they\s)"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }
}

public enum ProjectEditorialContextBuilder {
    public static func requestedDuration(in creativeBrief: String) -> ProjectEditorialDurationTarget? {
        let number = #"(?:\d+(?:\.\d+)?|a|an|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|ninety)"#
        let unit = #"(?:minutes?|mins?|seconds?|secs?|hours?|hrs?)"#

        if let range = durationMatch(
            in: creativeBrief,
            pattern: #"\b(?:between\s+)?("# + number + #")\s*(?:-\s*to\s*-|\s+to\s+|\s+and\s+|[-–])\s*("# + number + #")\s*-?\s*("# + unit + #")\b"#
        ), let first = durationNumber(range[1]), let second = durationNumber(range[2]),
           let multiplier = durationMultiplier(range[3]) {
            let minimum = min(first, second) * multiplier
            let maximum = max(first, second) * multiplier
            if let target = durationTarget(minimum: minimum, maximum: maximum) { return target }
        }

        if let parts = durationMatch(in: creativeBrief, pattern: #"\b(\d{1,2}):([0-5]\d)\b"#),
           let minutes = Double(parts[1]), let seconds = Double(parts[2]),
           let target = naturalDurationTarget(seconds: minutes * 60 + seconds, qualifier: "") {
            return target
        }

        // Common spoken-form briefs often combine minutes and seconds, e.g.
        // “make a 1 minute 30 second reel”. Parse this before the single-unit
        // form so the latter cannot mistake it for a 60-second request.
        if let parts = durationMatch(
            in: creativeBrief,
            pattern: #"\b("# + number + #")\s*(?:minutes?|mins?)(?:\s*,?\s+|\s+and\s+)("# + number + #")\s*(?:seconds?|secs?)\b"#
        ), let minutes = durationNumber(parts[1]), let seconds = durationNumber(parts[2]),
           let target = naturalDurationTarget(seconds: minutes * 60 + seconds, qualifier: "") {
            return target
        }

        let singlePattern = #"\b(about|around|roughly|approximately|approx\.?|under|less\s+than|no\s+more\s+than|at\s+most|up\s+to|at\s+least|more\s+than|over|exactly)?\s*("# + number + #")(?:\s+and\s+a\s+half)?\s*(?:-\s*|\s+)("# + unit + #")\b"#
        guard let parts = durationMatch(in: creativeBrief, pattern: singlePattern),
              var value = durationNumber(parts[2]),
              let multiplier = durationMultiplier(parts[3]) else { return nil }
        if parts[0].lowercased().contains("and a half") { value += 0.5 }
        return naturalDurationTarget(seconds: value * multiplier, qualifier: parts[1].lowercased())
    }

    private static func durationNumber(_ text: String) -> Double? {
        if let value = Double(text) { return value }
        return [
            "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4,
            "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
            "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
            "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18,
            "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40,
            "fifty": 50, "sixty": 60, "ninety": 90
        ][text.lowercased()]
    }

    private static func durationMatch(in text: String, pattern: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            guard let range = Range(match.range(at: index), in: text) else { return "" }
            return String(text[range])
        }
    }

    private static func durationMultiplier(_ unit: String) -> Double? {
        let unit = unit.lowercased()
        if unit.hasPrefix("min") { return 60 }
        if unit.hasPrefix("hour") || unit.hasPrefix("hr") { return 3_600 }
        if unit.hasPrefix("sec") { return 1 }
        return nil
    }

    private static func naturalDurationTarget(seconds: Double, qualifier: String) -> ProjectEditorialDurationTarget? {
        guard seconds.isFinite, seconds > 0, seconds <= 3_600 else { return nil }
        let qualifier = qualifier.lowercased()
        let minimum: Double
        let maximum: Double
        if ["under", "less than", "no more than", "at most", "up to"].contains(qualifier) {
            // An upper bound should not invent a minimum runtime: a 35-second
            // cut still satisfies “under two minutes”.
            minimum = min(1, seconds * 0.05)
            maximum = seconds
        } else if ["at least", "more than", "over"].contains(qualifier) {
            minimum = seconds
            maximum = 3_600
        } else if ["about", "around", "roughly", "approximately", "approx", "approx."].contains(qualifier) {
            minimum = max(1, seconds * 0.9)
            maximum = min(3_600, seconds * 1.1)
        } else if qualifier == "exactly" {
            // Video is frame based; a small range makes ordinary human wording
            // achievable without pretending that a model can promise one frame.
            minimum = seconds * 0.95
            maximum = min(3_600, seconds * 1.05)
        } else {
            minimum = max(1, seconds * 0.9)
            maximum = seconds
        }
        return durationTarget(minimum: minimum, maximum: maximum)
    }

    private static func durationTarget(minimum: Double, maximum: Double) -> ProjectEditorialDurationTarget? {
        guard minimum.isFinite, maximum.isFinite, minimum > 0, maximum > minimum, maximum <= 3_600 else { return nil }
        return ProjectEditorialDurationTarget(minimumSeconds: minimum, maximumSeconds: maximum)
    }

    public static func request(
        for brief: String,
        in project: ProjectDocument,
        visualProfiles: [ProjectMediaVisualProfile] = [],
        maximumAssets: Int = 100,
        maximumClips: Int = 160,
        maximumCaptionCues: Int = 1_024,
        footageSegments: [ProjectEditorialFootageSegment] = [],
        maximumFootageSegments: Int = 128,
        beatGapSeconds: Double = 0.5
    ) throws -> ProjectEditorialRequest {
        let cleanedBrief = brief.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedBrief.isEmpty else { throw ProjectEditorialPlanError.emptyBrief }
        let rate = project.frameRate.framesPerSecond
        let profilesByID = Dictionary(uniqueKeysWithValues: visualProfiles.map { ($0.assetID, $0) })
        let assets = project.mediaAssets
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .prefix(max(0, maximumAssets))
            .map { asset in
                ProjectEditorialAssetContext(
                    assetID: asset.id, name: String(asset.name.prefix(120)), durationSeconds: max(0, asset.duration.seconds),
                    width: asset.width, height: asset.height, isVideo: asset.width > 0 && asset.height > 0,
                    visualLabels: Array((profilesByID[asset.id]?.labels ?? []).prefix(8))
                )
            }
        let trackByID = Dictionary(uniqueKeysWithValues: project.tracks.map { ($0.id, $0) })
        let clips = project.clips
            .sorted {
                if $0.timelineStartFrame != $1.timelineStartFrame { return $0.timelineStartFrame < $1.timelineStartFrame }
                return (trackByID[$0.trackID]?.name ?? "") < (trackByID[$1.trackID]?.name ?? "")
            }
            .prefix(max(0, maximumClips))
            .compactMap { clip -> ProjectEditorialClipContext? in
                guard let track = trackByID[clip.trackID] else { return nil }
                return ProjectEditorialClipContext(
                    clipID: clip.id, assetID: clip.assetID, trackName: track.name, trackKind: track.kind.rawValue,
                    startSeconds: Double(clip.timelineStartFrame) / rate, durationSeconds: Double(clip.durationFrames) / rate,
                    sourceInSeconds: clip.sourceIn.seconds, isEnabled: clip.enabled
                )
            }

        let captionTrackID = project.captionTrack?.id
        let captions = project.captions
            .filter { captionTrackID == nil || $0.trackID == captionTrackID }
            .sorted {
                if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                if $0.endFrame != $1.endFrame { return $0.endFrame < $1.endFrame }
                return $0.id.uuidString < $1.id.uuidString
            }

        let maxGapFrames = Int64((max(0, beatGapSeconds) * rate).rounded(.down))
        let continuationGapFrames = Int64((2.25 * rate).rounded(.down))
        let maximumUnitFrames = Int64((8 * rate).rounded(.down))
        let maximumUnfinishedThoughtFrames = Int64((30 * rate).rounded(.down))
        var groups: [[Caption]] = []
        for caption in captions {
            let cueDuration = caption.endFrame - caption.startFrame
            if !caption.isImportant,
               cueDuration <= Int64((0.8 * rate).rounded(.up)),
               Self.isMicroAcknowledgement(caption.text) {
                // Keep the cue as a whole candidate unit until passage grouping
                // finishes, then omit that unit. Dropping it here would make the
                // context cap count a different set of cues from the compiler.
                groups.append([caption])
                continue
            }
            guard let last = groups.indices.last else {
                groups.append([caption])
                continue
            }
            let previousEnd = groups[last].map(\.endFrame).max() ?? caption.startFrame
            let gap = caption.startFrame - previousEnd
            let previousText = groups[last].map(\.text).joined(separator: " ")
            let standaloneCueLimit = Int64((0.45 * rate).rounded(.up))
            let startsShortStandaloneCue = caption.endFrame - caption.startFrame <= standaloneCueLimit
            let followsShortStandaloneCue = groups[last].count == 1
                && groups[last][0].endFrame - groups[last][0].startFrame <= standaloneCueLimit
            let groupStart = groups[last].map(\.startFrame).min() ?? caption.startFrame
            let groupSpan = max(0, caption.endFrame - groupStart)
            let sharesSourceBoundary = gap <= 0
            // A lowercase, punctuated fragment followed immediately by a clearly
            // capitalized sentence is often an ASR false start or a clipped opening.
            // Keep it independently selectable instead of binding it to the stronger
            // thought that follows. The transcript assembler still enforces source
            // order if both touching units are selected.
            let separatesUnreliableLeadIn = Self.endsCompleteSentence(previousText)
                && Self.beginsWithLowercaseLetter(previousText)
                && Self.beginsWithUppercaseLetter(caption.text)
            let continuesThought = gap <= continuationGapFrames
                && groupSpan < maximumUnfinishedThoughtFrames
                && !Self.endsCompleteSentence(previousText)
            let continuesCompactPassage = gap <= maxGapFrames && groupSpan < maximumUnitFrames
            if !separatesUnreliableLeadIn && (sharesSourceBoundary || (
                !startsShortStandaloneCue && !followsShortStandaloneCue
                    && (continuesThought || continuesCompactPassage)
            )) {
                groups[last].append(caption)
            } else {
                groups.append([caption])
            }
        }
        groups.removeAll { group in
            guard !group.contains(where: \.isImportant),
                  let first = group.first, let last = group.last else { return false }
            let duration = last.endFrame - first.startFrame
            let maximumAcknowledgementFrames = Int64((0.8 * rate).rounded(.up))
            let text = group.map(\.text).joined(separator: " ")
            return duration <= maximumAcknowledgementFrames && Self.isMicroAcknowledgement(text)
        }
        let availableGroupedCueCount = groups.reduce(0) { $0 + $1.count }
        groups = Self.boundedCaptionGroups(groups, maximumCueCount: max(0, maximumCaptionCues))
        let retainedGroupedCueCount = groups.reduce(0) { $0 + $1.count }
        let omittedTranscriptCueCount = max(0, availableGroupedCueCount - retainedGroupedCueCount)
        var previousBeatEndFrame: Int64?
        var beats = groups.compactMap { group -> ProjectEditorialBeatContext? in
            guard let first = group.first, let start = group.map(\.startFrame).min(), let end = group.map(\.endFrame).max() else { return nil }
            let transcript = String(group.map { String($0.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240)) }.joined(separator: " ").prefix(1_800))
            let confidenceValues = group.compactMap(\.transcriptionConfidence).filter { $0.isFinite && (0...1).contains($0) }
            let transcriptionConfidence = confidenceValues.isEmpty
                ? nil
                : confidenceValues.reduce(0, +) / Double(confidenceValues.count)
            let minimumWordTranscriptionConfidence = group.compactMap(\.minimumTranscriptionConfidence)
                .filter { $0.isFinite && (0...1).contains($0) }
                .min()
            let pauseBefore = previousBeatEndFrame.map { max(0, Double(start - $0) / rate) }
            previousBeatEndFrame = max(previousBeatEndFrame ?? end, end)
            let editorialDuration = Double(end - start) / rate
            return ProjectEditorialBeatContext(
                id: first.id, captionIDs: group.map(\.id), startSeconds: Double(start) / rate,
                endSeconds: Double(end) / rate, cueCount: group.count,
                isImportant: group.contains(where: \.isImportant), transcript: transcript,
                speechPauseBeforeSeconds: pauseBefore,
                transcriptionConfidence: transcriptionConfidence,
                minimumWordTranscriptionConfidence: minimumWordTranscriptionConfidence,
                editorialDurationSeconds: editorialDuration,
                isGreetingOrIntroduction: Self.isGreetingOrIntroduction(transcript),
                isConclusionOrFarewell: Self.isConclusionOrFarewell(transcript)
            )
        }.filter { beat in
            // Omit only unmistakable micro-acknowledgements. Short substantive lines
            // remain eligible, and editor-marked acknowledgements are always retained.
            return beat.isImportant
                || beat.availableDurationSeconds >= 0.8
                || !Self.isMicroAcknowledgement(beat.transcript)
        }
        Self.markRepeatedStatements(in: &beats)
        let durationFrames = max(project.durationFrames, project.captions.map(\.endFrame).max() ?? 0)
        let segmentLimit = min(256, max(0, maximumFootageSegments))
        let segmentCatalog = Array(footageSegments.prefix(segmentLimit))
        let assetsByID = Dictionary(uniqueKeysWithValues: project.mediaAssets.map { ($0.id, $0) })
        var seenSegmentIDs = Set<String>()
        for segment in segmentCatalog {
            let context = segment.context
            let visualSuggestionIsValid = context.visualSuggestion.map { suggestion in
                suggestion.segmentID == context.id
                    && !suggestion.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && suggestion.modelName.count <= 120
                    && suggestion.confidence.isFinite && (0...1).contains(suggestion.confidence)
                    && !suggestion.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && suggestion.summary.count <= 180
                    && suggestion.subjects.count <= 4 && suggestion.actions.count <= 4
                    && suggestion.backgroundActivity.count <= 4
                    && (suggestion.subjects + suggestion.actions + suggestion.backgroundActivity)
                        .allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 64 }
                    && suggestion.shotComposition.count <= 100
                    && (suggestion.cameraMovement.isEmpty
                        || ["static", "pan", "tilt", "handheld", "moving", "uncertain"].contains(suggestion.cameraMovement))
                    && suggestion.lighting.count <= 100
                    && suggestion.technicalQuality.count <= 100
            } ?? true
            guard !context.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  context.id.count <= 80, seenSegmentIDs.insert(context.id).inserted,
                  context.sourceName.count <= 120,
                  !context.semanticDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  context.semanticDescription.count <= 600,
                  context.availableDurationSeconds.isFinite, context.availableDurationSeconds > 0,
                  context.visualLabels.count <= 8,
                  visualSuggestionIsValid,
                  context.visualLabels.allSatisfy({
                      !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          && $0.name.count <= 100 && $0.confidence.isFinite && (0...1).contains($0.confidence)
                  }),
                  let asset = assetsByID[context.assetID], asset.width > 0, asset.height > 0,
                  asset.duration.seconds.isFinite, asset.duration.seconds > 0,
                  segment.sourceStartFrame >= 0, segment.durationFrames > 0 else {
                throw ProjectEditorialPlanError.invalidPlan("the footage catalogue contains an invalid or duplicate segment")
            }
            let sourceFrameCount = Int64((asset.duration.seconds * rate).rounded(.down))
            let sourceEnd = segment.sourceStartFrame.addingReportingOverflow(segment.durationFrames)
            let exactDuration = Double(segment.durationFrames) / rate
            guard !sourceEnd.overflow, sourceEnd.partialValue <= sourceFrameCount,
                  abs(context.availableDurationSeconds - exactDuration) <= (1 / rate) else {
                throw ProjectEditorialPlanError.invalidPlan("a footage segment range or advertised duration does not match its source")
            }
        }
        let primaryVideoTrackID = project.tracks.first(where: { $0.kind == .video })?.id
        let primaryVideoAssetIDs = Set(project.clips.compactMap { clip -> UUID? in
            clip.trackID == primaryVideoTrackID ? clip.assetID : nil
        })
        return ProjectEditorialRequest(
            projectID: project.id, projectSnapshotToken: try snapshotToken(for: project),
            creativeBrief: String(cleanedBrief.prefix(2_000)),
            requestedDuration: requestedDuration(in: cleanedBrief), frameRate: project.frameRate,
            projectDurationSeconds: Double(durationFrames) / rate,
            hasVideoTimeline: project.clips.contains { clip in
                project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
            },
            assets: assets, clips: clips, beats: beats,
            omittedTranscriptCueCount: omittedTranscriptCueCount,
            segments: segmentCatalog.map(\.context), segmentCatalog: segmentCatalog,
            primaryVideoAssetIDs: primaryVideoAssetIDs
        )
    }

    /// Applies the context-size guard only after sentence/passage grouping.
    /// Evenly samples complete groups across source order; it never removes a
    /// subtitle cue from inside a passage the model is allowed to select.
    private static func boundedCaptionGroups(
        _ groups: [[Caption]],
        maximumCueCount: Int
    ) -> [[Caption]] {
        guard maximumCueCount >= 0 else { return [] }
        let totalCueCount = groups.reduce(0) { $0 + $1.count }
        guard totalCueCount > maximumCueCount else { return groups }
        guard maximumCueCount > 0 else { return [] }

        let importantIndices = groups.indices.filter { groups[$0].contains(where: \.isImportant) }
        let ordinaryIndices = groups.indices.filter { !groups[$0].contains(where: \.isImportant) }
        let importantCueCount = importantIndices.reduce(0) { $0 + groups[$1].count }
        let selectedImportant = importantCueCount <= maximumCueCount
            ? importantIndices
            : balancedCaptionGroupIndices(importantIndices, groups: groups, cueBudget: maximumCueCount)
        let selectedImportantCueCount = selectedImportant.reduce(0) { $0 + groups[$1].count }
        let remainingCueBudget = max(0, maximumCueCount - selectedImportantCueCount)
        let selectedOrdinary = balancedCaptionGroupIndices(
            ordinaryIndices, groups: groups, cueBudget: remainingCueBudget
        )
        let selectedIndices = Set(selectedImportant + selectedOrdinary)
        return groups.enumerated().compactMap { selectedIndices.contains($0.offset) ? $0.element : nil }
    }

    private static func balancedCaptionGroupIndices(
        _ candidateIndices: [Int],
        groups: [[Caption]],
        cueBudget: Int
    ) -> [Int] {
        guard cueBudget > 0, !candidateIndices.isEmpty else { return [] }
        let total = candidateIndices.reduce(0) { $0 + groups[$1].count }
        guard total > cueBudget else { return candidateIndices }
        var targetCount = min(candidateIndices.count, max(1, Int(
            ceil(Double(candidateIndices.count) * Double(cueBudget) / Double(total))
        )))

        while targetCount > 0 {
            var sampled = [Int]()
            for slot in 0..<targetCount {
                let position = targetCount == 1
                    ? (candidateIndices.count - 1) / 2
                    : Int((Double(slot) * Double(candidateIndices.count - 1) / Double(targetCount - 1)).rounded())
                let index = candidateIndices[position]
                if sampled.last != index { sampled.append(index) }
            }
            let sampledCueCount = sampled.reduce(0) { $0 + groups[$1].count }
            if sampledCueCount <= cueBudget { return sampled }
            targetCount -= 1
        }

        let positions = Dictionary(uniqueKeysWithValues: candidateIndices.enumerated().map { ($0.element, $0.offset) })
        let center = Double(candidateIndices.count - 1) / 2
        guard let nearestFitting = candidateIndices
            .filter({ groups[$0].count <= cueBudget })
            .min(by: {
                abs(Double(positions[$0] ?? 0) - center) < abs(Double(positions[$1] ?? 0) - center)
            }) else {
            return []
        }
        return [nearestFitting]
    }

    private static func isSentenceBoundary(_ text: String) -> Bool {
        let ending = text.reversed().first { !$0.isWhitespace }
        return ending == "." || ending == "?" || ending == "!"
    }

    private static func beginsWithLowercaseLetter(_ text: String) -> Bool {
        text.unicodeScalars.first(where: CharacterSet.letters.contains)
            .map(CharacterSet.lowercaseLetters.contains) ?? false
    }

    private static func beginsWithUppercaseLetter(_ text: String) -> Bool {
        text.unicodeScalars.first(where: CharacterSet.letters.contains)
            .map(CharacterSet.uppercaseLetters.contains) ?? false
    }

    private static func endsCompleteSentence(_ text: String) -> Bool { isSentenceBoundary(text) }

    private static func isGreetingOrIntroduction(_ text: String) -> Bool {
        let normalized = text
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9' ]", with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let wordCount = normalized.split(separator: " ").count
        if ["hi ", "hello ", "hey ", "welcome ", "good morning", "good afternoon", "good evening"]
            .contains(where: normalized.hasPrefix) {
            return wordCount <= 18
        }
        if normalized.hasPrefix("my name is ") { return wordCount <= 18 }
        if normalized.hasPrefix("i am ") || normalized.hasPrefix("i'm ") { return wordCount <= 6 }
        return false
    }

    private static func isConclusionOrFarewell(_ text: String) -> Bool {
        let normalized = text.lowercased()
            .replacingOccurrences(of: "[^a-z0-9' ]", with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let phrases = [
            "thanks for watching", "thank you for watching", "thanks for listening", "thank you for listening",
            "to sum up", "in conclusion", "to conclude", "that's all", "that is all", "see you next time",
            "we'll see you", "we will see you", "see you guys", "see you in the future"
        ]
        return phrases.contains(where: normalized.contains)
    }

    private static func markRepeatedStatements(in beats: inout [ProjectEditorialBeatContext]) {
        guard beats.count > 1 else { return }
        for index in beats.indices {
            guard !beats[index].isImportant else { continue }
            let current = normalizedStatementTerms(beats[index].transcript)
            guard current.count >= 6 else { continue }
            for earlierIndex in beats[..<index].indices {
                let earlier = normalizedStatementTerms(beats[earlierIndex].transcript)
                guard earlier.count >= 6 else { continue }
                let intersection = current.intersection(earlier).count
                let similarity = Double(intersection) / Double(current.union(earlier).count)
                let shorter = min(current.count, earlier.count)
                let coverage = Double(intersection) / Double(max(1, shorter))
                if similarity >= 0.78 || (coverage >= 0.92 && shorter >= 8) {
                    beats[index].isRepeatedStatement = true
                    break
                }
            }
        }
    }

    private static func normalizedStatementTerms(_ text: String) -> Set<String> {
        let stopWords: Set<String> = [
            "a", "an", "and", "are", "as", "at", "be", "been", "but", "by", "for", "from", "had", "has",
            "have", "he", "her", "him", "his", "i", "in", "is", "it", "its", "of", "on", "or", "our",
            "she", "that", "the", "their", "them", "there", "they", "this", "to", "was", "we", "were", "what",
            "when", "where", "which", "who", "with", "you", "your"
        ]
        return Set(text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) })
    }

    private static func isMicroAcknowledgement(_ text: String) -> Bool {
        let normalized = text
            .lowercased()
            .components(separatedBy: CharacterSet.punctuationCharacters.union(.symbols))
            .joined(separator: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return ["yeah", "yep", "yup", "uh huh", "mm hmm", "mm hm", "mmhm", "uh huh yeah"]
            .contains(normalized)
    }

    /// Captioners occasionally split a sentence at a short breath or chunk edge.
    /// Join only obvious grammatical continuations, and only across a bounded gap.
    public static func hasDanglingSpeechEnding(_ text: String) -> Bool {
        guard !endsCompleteSentence(text) else { return false }
        let danglingWords: Set<String> = [
            "a", "an", "the", "this", "that", "these", "those", "to", "of", "for", "with", "up", "and", "or", "but",
            "because", "if", "when", "while", "as", "than", "then", "who", "which", "what", "where", "we", "i",
            "you", "it", "they", "he", "she", "my", "our", "your", "their", "his", "her", "is", "are", "was",
            "were", "be", "been", "being", "have", "has", "had", "do", "does", "did", "will", "would", "could",
            "should", "can", "may", "might", "must", "don't", "doesn't", "didn't", "can't", "won't", "isn't", "aren't",
            "wasn't", "weren't"
        ]
        guard let rawLastWord = text.split(whereSeparator: \.isWhitespace).last else { return false }
        let punctuationAndSymbols = CharacterSet.punctuationCharacters.union(.symbols)
        let lastWord = rawLastWord.trimmingCharacters(in: punctuationAndSymbols).lowercased()
        if danglingWords.contains(lastWord) { return true }

        // Sentence-first transcription often capitalizes every caption cue, so a
        // capital letter alone cannot tell us whether a new thought began. These
        // discourse connectors are a useful warning when an unpunctuated cue starts
        // with one; they keep a short lead-in attached to the statement that follows.
        let firstWord = text
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .first(where: { !$0.isEmpty })?
            .lowercased()
        let continuationOpeners: Set<String> = [
            "and", "but", "because", "so", "which", "that", "when", "while", "although", "if"
        ]
        return firstWord.map(continuationOpeners.contains) ?? false
    }

    /// Flags openings that begin with a connective and a dependent relation
    /// (for example, “So for that…” or “And then…”). A connective followed by a
    /// gerund is also a likely continuation (“So replacing…”). It intentionally
    /// leaves ordinary “So I…” and direct question hooks eligible.
    public static func hasContextDependentOpening(_ text: String) -> Bool {
        let words = text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard words.count >= 2 else { return false }
        if words.count >= 2, ["so", "and"].contains(words[0]),
           ["what", "who", "where", "when", "why", "how"].contains(words[1]),
           text.contains("?") {
            return false
        }
        let connectives: Set<String> = ["and", "but", "so", "then", "because", "which", "that"]
        let dependentFollowups: Set<String> = [
            "for", "of", "to", "with", "if", "when", "while", "because", "then", "which", "that"
        ]
        return connectives.contains(words[0])
            && (dependentFollowups.contains(words[1]) || words[1].hasSuffix("ing"))
    }

    /// An explicit quoted transcript prefix is the only brief-level override for
    /// the conservative first-passage completeness gate. Topic instructions such
    /// as “open with the customer reaction” do not request a specific fragment.
    public static func explicitlyRequestsOpeningLine(_ brief: String, transcript: String) -> Bool {
        let pattern = #"“([^”]{8,})”|‘([^’]{8,})’|"([^"]{8,})"|(?<![A-Za-z])'([^']{8,})'(?![A-Za-z])"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return false }
        let briefRange = NSRange(brief.startIndex..., in: brief)
        let transcriptWords = briefTokens(transcript)
        guard !transcriptWords.isEmpty else { return false }
        return expression.matches(in: brief, range: briefRange).contains { match in
            for capture in 1..<match.numberOfRanges {
                guard match.range(at: capture).location != NSNotFound,
                      let range = Range(match.range(at: capture), in: brief) else { continue }
                let quotedWords = briefTokens(String(brief[range]))
                guard quotedWords.count >= 3, quotedWords.count <= transcriptWords.count else { continue }
                if Array(transcriptWords.prefix(quotedWords.count)) == quotedWords { return true }
            }
            return false
        }
    }

    private static func briefTokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    public static func snapshotToken(for project: ProjectDocument) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return SHA256.hash(data: try encoder.encode(project)).map { String(format: "%02x", $0) }.joined()
    }
}

public enum ProjectEditorialPlanError: Error, LocalizedError, Equatable {
    case emptyBrief
    case staleProject
    case unsupportedSchema(Int)
    case invalidPlan(String)
    case missingTranscript
    case missingPrimaryAsset
    case invalidPrimaryAsset(UUID)
    case tooManyBrollPlacements
    case invalidBroll(String, String)
    case noDialogueAudio
    case lowConfidenceTranscriptBeats([String], threshold: Double)
    case incompleteOpening(String)
    case reviewerRequestedBeatRevisions([String])
    case repeatedOutlineBeatTokens([String])
    case unavailableOutlineBeatTokens([String])

    public var errorDescription: String? {
        switch self {
        case .emptyBrief: "Write a creative brief before planning the project."
        case .staleProject: "The project changed while the AI plan was being prepared. Create a fresh plan for the current edit."
        case let .unsupportedSchema(version): "Project edit plan schema v\(version) is not supported."
        case let .invalidPlan(reason): "The project edit plan is invalid: \(reason)"
        case .missingTranscript: "Add or transcribe captions before asking Framewise to build a transcript-led cut."
        case .missingPrimaryAsset: "Choose a primary interview video from the imported project footage."
        case let .invalidPrimaryAsset(id): "The proposed primary asset is not an available video source (\(id.uuidString))."
        case .tooManyBrollPlacements: "A project plan can place at most 8 B-roll clips."
        case let .invalidBroll(id, reason): "The proposed B-roll segment \(id) is invalid: \(reason)"
        case .noDialogueAudio: "The project has no linked interview audio to adjust."
        case let .lowConfidenceTranscriptBeats(beatIDs, threshold):
            "The outline selected transcript beats with words below the \(String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), threshold)) confidence threshold: \(beatIDs.joined(separator: ", ")). Replace those passages with clearer supplied transcript beats; do not rewrite or guess the speech."
        case let .incompleteOpening(beatID):
            "The selected first passage (\(beatID)) starts or ends mid-thought. Choose a supplied passage that stands on its own, unless the brief explicitly requests this exact line."
        case let .reviewerRequestedBeatRevisions(beatIDs):
            "The independent narrative review requested replacements for selected beat IDs: \(beatIDs.joined(separator: ", ")). Choose clearer complete transcript evidence while preserving the brief and runtime."
        case let .repeatedOutlineBeatTokens(beatIDs):
            "The narrative outline repeated transcript beat IDs: \(beatIDs.joined(separator: ", ")). Replace those IDs with distinct supplied passages."
        case let .unavailableOutlineBeatTokens(beatIDs):
            "The narrative outline selected transcript beat IDs that were not offered as eligible candidates: \(beatIDs.joined(separator: ", ")). Choose only listed passages."
        }
    }
}

public enum ProjectEditorialPlanCompiler {
    private struct BeatRange {
        var id: UUID
        var captions: [Caption]
    }

    /// Compiles the whole-project plan into a copy. The returned edit is deterministic;
    /// callers commit it as one undoable edit only after reviewing the plan.
    public static func compile(
        _ plan: ProjectEditorialPlan,
        for request: ProjectEditorialRequest,
        in sourceProject: ProjectDocument
    ) throws -> ProjectDocument {
        try compile(plan, for: request, in: sourceProject, allowingReviewableDurationMismatch: false)
    }

    /// Explicitly compiles a technically valid short/long draft for review when
    /// the requested duration cannot be met without violating passage integrity
    /// or protected narrative anchors. Ordinary plans cannot use warnings to
    /// bypass the duration validator.
    public static func compileReviewableDraft(
        _ plan: ProjectEditorialPlan,
        for request: ProjectEditorialRequest,
        in sourceProject: ProjectDocument,
        warning: String
    ) throws -> ProjectDocument {
        guard warning.hasPrefix("Requested runtime was not achievable"),
              (plan.planningWarnings ?? []).contains(warning),
              let target = request.requestedDuration else {
            throw ProjectEditorialPlanError.invalidPlan("a reviewable duration warning must come from the deterministic runtime selector")
        }
        let beats = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        let seconds = plan.orderedBeatIDs.compactMap { beats[$0]?.availableDurationSeconds }.reduce(0, +)
        guard seconds.isFinite, seconds > 0, !target.contains(seconds) else {
            throw ProjectEditorialPlanError.invalidPlan("the reviewable duration warning does not match an out-of-range draft")
        }
        return try compile(plan, for: request, in: sourceProject, allowingReviewableDurationMismatch: true)
    }

    /// Revalidate a draft after the user has been shown its duration warning.
    public static func compileForReview(
        _ plan: ProjectEditorialPlan, for request: ProjectEditorialRequest, in sourceProject: ProjectDocument
    ) throws -> ProjectDocument {
        if let warning = plan.planningWarnings?.first(where: { $0.hasPrefix("Requested runtime was not achievable") }) {
            return try compileReviewableDraft(plan, for: request, in: sourceProject, warning: warning)
        }
        return try compile(plan, for: request, in: sourceProject)
    }

    private static func compile(
        _ plan: ProjectEditorialPlan,
        for request: ProjectEditorialRequest,
        in sourceProject: ProjectDocument,
        allowingReviewableDurationMismatch: Bool
    ) throws -> ProjectDocument {
        guard plan.schemaVersion == 1 else { throw ProjectEditorialPlanError.unsupportedSchema(plan.schemaVersion) }
        guard sourceProject.id == request.projectID,
              try ProjectEditorialContextBuilder.snapshotToken(for: sourceProject) == request.projectSnapshotToken else {
            throw ProjectEditorialPlanError.staleProject
        }
        guard !plan.intent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, plan.intent.count <= 300,
              !plan.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, plan.summary.count <= 700 else {
            throw ProjectEditorialPlanError.invalidPlan("intent and summary must be concise and non-empty")
        }
        guard !request.beats.isEmpty else { throw ProjectEditorialPlanError.missingTranscript }
        guard !plan.orderedBeatIDs.isEmpty, plan.orderedBeatIDs.count <= 180 else {
            throw ProjectEditorialPlanError.invalidPlan("select between 1 and 180 transcript beats")
        }
        guard Set(plan.orderedBeatIDs).count == plan.orderedBeatIDs.count else {
            throw ProjectEditorialPlanError.invalidPlan("a transcript beat cannot appear twice")
        }
        let beatsByID = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        guard plan.orderedBeatIDs.allSatisfy({ beatsByID[$0] != nil }) else {
            throw ProjectEditorialPlanError.invalidPlan("the plan selected a beat outside the supplied transcript")
        }
        if !allowingReviewableDurationMismatch {
            try validateRequestedDuration(beatIDs: plan.orderedBeatIDs, request: request)
        }

        var working = sourceProject
        let existingVideoClips = working.clips.filter { clip in
            working.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
        }
        let dialogueVideoTrackID: UUID
        let primaryAssetIDs: Set<UUID>
        if existingVideoClips.isEmpty {
            guard let primaryID = plan.primaryAssetID else { throw ProjectEditorialPlanError.missingPrimaryAsset }
            guard let asset = working.mediaAssets.first(where: { $0.id == primaryID }),
                  asset.width > 0, asset.height > 0, asset.duration.seconds.isFinite, asset.duration.seconds > 0 else {
                throw ProjectEditorialPlanError.invalidPrimaryAsset(primaryID)
            }
            let videoTrack: TimelineTrack
            if let existing = working.videoTrack {
                videoTrack = existing
            } else {
                videoTrack = TimelineTrack(name: "V1", kind: .video)
                working.tracks.insert(videoTrack, at: working.tracks.firstIndex(where: { $0.kind != .video }) ?? working.tracks.endIndex)
            }
            let audioTrack: TimelineTrack
            if let existing = working.audioTrack {
                audioTrack = existing
            } else {
                audioTrack = TimelineTrack(name: "A1", kind: .audio)
                working.tracks.insert(audioTrack, at: working.tracks.firstIndex(where: { $0.kind == .captions }) ?? working.tracks.endIndex)
            }
            let sourceFrames = Int64((asset.duration.seconds * working.frameRate.framesPerSecond).rounded(.down))
            guard sourceFrames > 0 else { throw ProjectEditorialPlanError.invalidPrimaryAsset(primaryID) }
            let linkedGroupID = UUID()
            working.clips.append(TimelineClip(assetID: asset.id, trackID: videoTrack.id, timelineStartFrame: 0, durationFrames: sourceFrames, linkedGroupID: linkedGroupID))
            working.clips.append(TimelineClip(assetID: asset.id, trackID: audioTrack.id, timelineStartFrame: 0, durationFrames: sourceFrames, linkedGroupID: linkedGroupID))
            dialogueVideoTrackID = videoTrack.id
            primaryAssetIDs = [asset.id]
        } else {
            guard plan.primaryAssetID == nil else {
                throw ProjectEditorialPlanError.invalidPlan("primaryAssetID must be null when the timeline already has video")
            }
            guard let baseTrack = working.tracks.first(where: { $0.kind == .video }) else {
                throw ProjectEditorialPlanError.missingPrimaryAsset
            }
            dialogueVideoTrackID = baseTrack.id
            primaryAssetIDs = Set(existingVideoClips.filter { $0.trackID == baseTrack.id }.map(\.assetID))
        }
        try EditEngine.validate(working)

        let selectedBeats = plan.orderedBeatIDs.compactMap { beatsByID[$0] }
        let flattenedCaptionIDs = selectedBeats.flatMap(\.captionIDs)
        let selectedCaptionIDs = Set(flattenedCaptionIDs)
        let sourceCaptionMap = Dictionary(uniqueKeysWithValues: working.captions.map { ($0.id, $0) })
        guard !selectedCaptionIDs.isEmpty,
              selectedCaptionIDs.count == flattenedCaptionIDs.count,
              selectedCaptionIDs.allSatisfy({ sourceCaptionMap[$0] != nil }) else {
            throw ProjectEditorialPlanError.invalidPlan("a transcript cue is missing or duplicated")
        }
        let safePassages = try EditEngine.transcriptAssemblyPassageIDs(in: working, captionIDs: selectedCaptionIDs)
        guard safePassages.flatMap({ $0 }).count == selectedCaptionIDs.count else {
            throw ProjectEditorialPlanError.invalidPlan("the selected transcript could not be assembled safely")
        }
        var edited = try EditEngine.assembleTranscriptSelection(
            working,
            orderedCaptionPassages: selectedBeats.map(\.captionIDs)
        )
        // Keep this document open in the same window. The store clears its old save
        // URL when applying this new cut so Save opens a new file location.
        edited.id = sourceProject.id
        edited.name = sourceProject.name.hasSuffix(" AI Edit") ? sourceProject.name : "\(sourceProject.name) AI Edit"
        edited.createdAt = sourceProject.createdAt

        let destinationRanges = destinationBeatRanges(selectedBeats, captionsByID: sourceCaptionMap)
        guard plan.brollPlacements.count <= 8 else { throw ProjectEditorialPlanError.tooManyBrollPlacements }
        let repeatedSegments = Dictionary(grouping: plan.brollPlacements, by: \.segmentID)
            .filter { $0.value.count > 1 }
        if let repeated = repeatedSegments.first {
            throw ProjectEditorialPlanError.invalidBroll(
                repeated.key,
                "the same segment ID was selected more than once; use each segment at most once"
            )
        }
        var overlayTracks = Array(edited.tracks.filter { $0.kind == .video }.dropFirst())
        var occupied: [UUID: [Range<Int64>]] = [:]
        var occupiedAnchorBeatIDs = Set<UUID>()
        for clip in edited.clips where edited.tracks.first(where: { $0.id == clip.trackID })?.kind == .video {
            occupied[clip.trackID, default: []].append(clip.timelineStartFrame..<clip.timelineEndFrame)
        }
        let orderedPlacements = plan.brollPlacements.sorted {
            let left = plan.orderedBeatIDs.firstIndex(of: $0.anchorBeatID) ?? .max
            let right = plan.orderedBeatIDs.firstIndex(of: $1.anchorBeatID) ?? .max
            if left != right { return left < right }
            return $0.segmentID < $1.segmentID
        }
        for placement in orderedPlacements {
            guard let segment = request.segmentCatalog.first(where: { $0.id == placement.segmentID }),
                  let asset = edited.mediaAssets.first(where: { $0.id == segment.context.assetID }),
                  asset.width > 0, asset.height > 0 else {
                throw ProjectEditorialPlanError.invalidBroll(placement.segmentID, "segment is not in the validated footage catalog")
            }
            guard !primaryAssetIDs.contains(segment.context.assetID) else {
                throw ProjectEditorialPlanError.invalidBroll(placement.segmentID, "the dialogue source cannot be used as its own B-roll")
            }
            guard let beatRange = destinationRanges[placement.anchorBeatID],
                  segment.sourceStartFrame >= 0, segment.durationFrames > 0,
                  !placement.rationale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  placement.rationale.count <= 180 else {
                throw ProjectEditorialPlanError.invalidBroll(placement.segmentID, "anchor, segment range, or editorial intent is invalid")
            }
            guard let anchorBeat = beatsByID[placement.anchorBeatID],
                  ProjectBrollGrounding.isRelevant(segment: segment.context, to: anchorBeat.transcript, brief: request.creativeBrief) else {
                throw ProjectEditorialPlanError.invalidBroll(
                    placement.segmentID,
                    "the sampled visual evidence does not support the anchored dialogue; keep the interview or choose a more relevant cutaway"
                )
            }
            guard occupiedAnchorBeatIDs.insert(placement.anchorBeatID).inserted else {
                throw ProjectEditorialPlanError.invalidBroll(
                    placement.segmentID,
                    "the selected passage already has a cutaway; use one cutaway per passage"
                )
            }
            let rate = edited.frameRate.framesPerSecond
            let sourceFrames = Int64((asset.duration.seconds * rate).rounded(.down))
            let beatDurationFrames = beatRange.upperBound - beatRange.lowerBound
            let maximumShotFrames = max(1, Int64((3.2 * rate).rounded(.down)))
            let durationFrames = min(maximumShotFrames, segment.durationFrames, beatDurationFrames)
            let segmentEnd = segment.sourceStartFrame.addingReportingOverflow(segment.durationFrames)
            guard !segmentEnd.overflow, segmentEnd.partialValue <= sourceFrames else {
                throw ProjectEditorialPlanError.invalidBroll(placement.segmentID, "catalog range is outside its source")
            }
            // The vision label comes from the window midpoint. When a selected
            // transcript beat is shorter than that window, take a centered trim
            // so the rendered excerpt still contains the classified frame.
            let sourceInFrames = segment.sourceStartFrame + max(0, (segment.durationFrames - durationFrames) / 2)
            let selectedSourceEnd = sourceInFrames.addingReportingOverflow(durationFrames)
            guard durationFrames >= max(1, Int64((0.4 * rate).rounded(.up))),
                  !selectedSourceEnd.overflow,
                  selectedSourceEnd.partialValue <= sourceFrames,
                  beatRange.lowerBound >= 0, beatRange.upperBound <= edited.durationFrames else {
                throw ProjectEditorialPlanError.invalidBroll(placement.segmentID, "catalog range is outside its source or anchor beat")
            }
            let startFrame = beatRange.lowerBound + max(0, (beatDurationFrames - durationFrames) / 2)
            if overlayTracks.isEmpty {
                let track = makeVideoTrack(index: edited.tracks.filter { $0.kind == .video }.count + 1)
                insertVideoTrack(track, into: &edited)
                overlayTracks.append(track)
                occupied[track.id] = []
            }
            var track = overlayTracks.first { candidate in
                !(occupied[candidate.id] ?? []).contains {
                    $0.lowerBound < startFrame + durationFrames && startFrame < $0.upperBound
                }
            }
            if track == nil {
                let created = makeVideoTrack(index: edited.tracks.filter { $0.kind == .video }.count + 1)
                insertVideoTrack(created, into: &edited)
                overlayTracks.append(created)
                occupied[created.id] = []
                track = created
            }
            guard let track else { throw ProjectEditorialPlanError.invalidBroll(placement.segmentID, "no overlay track is available") }
            let fadeFrames = min(durationFrames, max(1, Int64((0.25 * rate).rounded())))
            edited.clips.append(TimelineClip(
                assetID: asset.id, trackID: track.id, timelineStartFrame: startFrame, durationFrames: durationFrames,
                sourceIn: edited.frameRate.time(forFrame: sourceInFrames),
                videoFadeInFrames: fadeFrames, videoFadeOutFrames: fadeFrames
            ))
            occupied[track.id, default: []].append(startFrame..<(startFrame + durationFrames))
        }

        if let titleText = plan.openingTitleText?.trimmingCharacters(in: .whitespacesAndNewlines), !titleText.isEmpty {
            guard titleText.count <= 120 else {
                throw ProjectEditorialPlanError.invalidPlan("opening title must contain at most 120 characters")
            }
            let timelineSeconds = Double(edited.durationFrames) / edited.frameRate.framesPerSecond
            let maximumSeconds = min(8, timelineSeconds)
            guard maximumSeconds >= 1 else {
                throw ProjectEditorialPlanError.invalidPlan("the assembled cut is too short for an opening title")
            }
            let effectiveSeconds = min(maximumSeconds, 3)
            let durationFrames = Int64((effectiveSeconds * edited.frameRate.framesPerSecond).rounded(.toNearestOrAwayFromZero))
            guard durationFrames > 0, durationFrames <= edited.durationFrames else {
                throw ProjectEditorialPlanError.invalidPlan("opening title exceeds the assembled cut")
            }
            _ = edited.insertTitle(startFrame: 0, endFrame: durationFrames, text: titleText)
        }

        if let dialogueGainDB = plan.dialogueGainDB {
            guard dialogueGainDB.isFinite, (-9...9).contains(dialogueGainDB) else {
                throw ProjectEditorialPlanError.invalidPlan("dialogue gain must be between −9 and +9 dB")
            }
            let videoGroupIDs = Set(edited.clips.compactMap { clip -> UUID? in
                guard clip.trackID == dialogueVideoTrackID else { return nil }
                return clip.linkedGroupID
            })
            let audioIndices = edited.clips.indices.filter { index in
                let clip = edited.clips[index]
                return clip.linkedGroupID.map(videoGroupIDs.contains) == true
                    && edited.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio
            }
            guard !audioIndices.isEmpty else { throw ProjectEditorialPlanError.noDialogueAudio }
            let multiplier = pow(10, dialogueGainDB / 20)
            for index in audioIndices {
                edited.clips[index].audioGain = min(4, max(0, (edited.clips[index].audioGain ?? 1) * multiplier))
            }
        }

        try EditEngine.validate(edited)
        return edited
    }

    /// Uses editor-known caption extents to check the assembled runtime. The model
    /// never supplies or calculates clip lengths or timecodes.
    static func validateRequestedDuration(beatIDs: [UUID], request: ProjectEditorialRequest) throws {
        guard let target = request.requestedDuration else { return }
        let beatsByID = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        let duration = beatIDs.compactMap { beatsByID[$0]?.availableDurationSeconds }.reduce(0, +)
        guard target.contains(duration) else {
            let actual = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), duration)
            let detail: String
            if duration < target.minimumSeconds {
                let shortfall = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), target.minimumSeconds - duration)
                detail = "The selected interview passages assemble to \(actual) seconds, \(shortfall) seconds below the \(Int(target.minimumSeconds))-second minimum; add one or more complete transcript beats."
            } else {
                let excess = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), duration - target.maximumSeconds)
                detail = "The selected interview passages assemble to \(actual) seconds, \(excess) seconds above the \(Int(target.maximumSeconds))-second maximum; choose fewer complete transcript beats."
            }
            throw ProjectEditorialPlanError.invalidPlan(
                "\(detail) The brief requests \(Int(target.minimumSeconds))–\(Int(target.maximumSeconds)) seconds; Framewise calculates the exact timeline timing."
            )
        }
    }

    private static func destinationBeatRanges(_ beats: [ProjectEditorialBeatContext], captionsByID: [UUID: Caption]) -> [UUID: ClosedRange<Int64>] {
        var ranges: [UUID: ClosedRange<Int64>] = [:]
        var destination: Int64 = 0
        for beat in beats {
            let captions = beat.captionIDs.compactMap { captionsByID[$0] }.sorted {
                if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
                return $0.endFrame < $1.endFrame
            }
            guard let first = captions.first else { continue }
            let beatStart = destination
            let rangeStart = captions.map(\.startFrame).min() ?? first.startFrame
            let rangeEnd = captions.map(\.endFrame).max() ?? first.endFrame
            destination += rangeEnd - rangeStart
            ranges[beat.id] = beatStart...destination
        }
        return ranges
    }

    private static func makeVideoTrack(index: Int) -> TimelineTrack {
        TimelineTrack(name: "V\(index)", kind: .video)
    }

    private static func insertVideoTrack(_ track: TimelineTrack, into project: inout ProjectDocument) {
        let insertionIndex = project.tracks.lastIndex(where: { $0.kind == .video }).map { $0 + 1 }
            ?? project.tracks.firstIndex(where: { $0.kind != .video })
            ?? project.tracks.endIndex
        project.tracks.insert(track, at: insertionIndex)
    }
}
