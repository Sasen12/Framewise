import Foundation
import NaturalLanguage

/// Small, bounded tool surface for the experimental iterative editor.
/// The tools express editorial intent; the existing project compiler owns time,
/// source ranges, track placement, validation, and project mutation.
public enum ProjectEditorialAgentTools {
    public static var definitions: [[String: Any]] {
        [
            tool("inspect_project", "Summarize the brief and provide a diverse, runtime-sufficient pool of complete transcript candidates. Choose narrative direction, order, opening and ending from this pool; never search repeatedly just to satisfy duration.", [:], []),
            tool("search_passages", "Find complete spoken passages by topic or wording. Returns stable B### IDs and measured duration.", [
                "query": string("Words or topic to find", max: 120), "limit": integer("Results, 1 to 8", min: 1, max: 8)
            ], ["query"]),
            tool("no_matching_dialogue", "Finish without a draft when the reviewed transcript does not contain enough dialogue to support the brief. Use only after inspecting and searching the project, never as an alternative to a supported cut.", [:], []),
            tool("search_footage", "Search cutaways for selected passage IDs. Results are grouped by passage and labeled direct, contextual, or illustrative. Specific factual claims still need matching visual evidence. IDs are stable S### values.", [
                "query": string("Desired scene, activity, or visual tone", max: 100),
                "passage_ids": arrayOfStrings("One to four selected B### passage IDs to search for", max: 4),
                "limit": integer("Candidates per passage, 1 to 3", min: 1, max: 3)
            ], ["query", "passage_ids"]),
            tool("make_rough_cut", "Provide whole passage IDs in story order. For a timed brief, mark only genuinely optional middle passages as optional_passage_ids. Framewise may omit those to fit; the opening, ending and every other passage stay protected. Never provide timestamps or durations.", [
                "passage_ids": arrayOfStrings("Complete passages in intended story order", max: 48),
                "optional_passage_ids": arrayOfStrings("Selected middle IDs safe to omit without losing facts, qualifications or context. Omit this field if none.", max: 46),
                "intent": string("One-sentence editorial direction", max: 300),
                "summary": string("Brief description grounded in selected dialogue", max: 700),
                "picture_asset_id": nullableString("A### video ID only when the project has no existing video timeline", max: 8)
            ], ["passage_ids", "intent", "summary"]),
            tool("revise_rough_cut", "Make one targeted add, remove, replace, or move in the existing draft, then recompile and report its state.", [
                "action": ["type": "string", "enum": ["add", "remove", "replace", "move"]],
                "passage_id": string("Current passage ID", max: 8),
                "other_id": nullableString("Replacement passage ID, or destination passage ID for move/add", max: 8)
            ], ["action", "passage_id"]),
            tool("add_cutaway", "Place a direct, contextual, or illustrative cutaway over a selected dialogue passage. Specific factual claims still need matching visual evidence.", [
                "segment_id": string("Stable footage ID such as S014", max: 8),
                "passage_id": string("Selected dialogue passage ID", max: 8),
                "rationale": string("Short editorial reason grounded in visible labels", max: 180)
            ], ["segment_id", "passage_id", "rationale"]),
            tool("inspect_draft", "Review the compiled draft order, runtime, beginning, ending, warnings, and cutaway placements.", [:], [])
            ,tool("review_decision", "Choose one correction or retain the draft. Framewise applies the decision and reinspects it.", [
                "action": ["type": "string", "enum": ["retain", "extend", "replace", "remove", "reorder"]],
                "passage_id": nullableString("Passage to change, or new passage to extend with", max: 8),
                "other_id": nullableString("Replacement or selected passage to insert before", max: 8)
            ], ["action"])
        ]
    }

    /// Exposes only tools that make sense for the current editing stage. Small
    /// local models cannot spend an unlimited loop re-searching the same catalog.
    public static func definitions(for draft: ProjectEditorialAgentDraft) -> [[String: Any]] {
        let available: Set<String> = {
            if !draft.hasDraft {
                return Set([
                    draft.hasInspectedProject ? nil : "inspect_project",
                    draft.canSearchPassages ? "search_passages" : nil,
                    draft.canCreateDraft ? "make_rough_cut" : nil,
                    draft.canReportNoMatchingDialogue ? "no_matching_dialogue" : nil
                ].compactMap { $0 })
            }
            if draft.hasReviewDecision { return draft.hasInspectedDraft ? [] : ["inspect_draft"] }
            if draft.hasInspectedDraft { return ["review_decision"] }
            return Set([
                draft.canInspectDraft ? "inspect_draft" : nil,
                draft.canSearchFootage ? "search_footage" : nil,
                draft.canReviseDraft ? "revise_rough_cut" : nil,
                "add_cutaway"
            ].compactMap { $0 })
        }()
        return definitions.filter { functionName($0).map(available.contains) == true }
    }

    private static func functionName(_ tool: [String: Any]) -> String? {
        (tool["function"] as? [String: Any])?["name"] as? String
    }

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any], _ required: [String]) -> [String: Any] {
        ["type": "function", "function": [
            "name": name, "description": description,
            "parameters": [
                "type": "object", "properties": properties, "required": required,
                "additionalProperties": false
            ]
        ]]
    }

    private static func string(_ description: String, max: Int) -> [String: Any] {
        ["type": "string", "description": description, "minLength": 1, "maxLength": max]
    }

    private static func nullableString(_ description: String, max: Int) -> [String: Any] {
        ["type": ["string", "null"], "description": description, "maxLength": max]
    }

    private static func integer(_ description: String, min: Int, max: Int) -> [String: Any] {
        ["type": "integer", "description": description, "minimum": min, "maximum": max]
    }

    private static func arrayOfStrings(_ description: String, max: Int) -> [String: Any] {
        ["type": "array", "description": description, "minItems": 1, "maxItems": max,
         "items": ["type": "string", "minLength": 4, "maxLength": 4]]
    }
}

public struct ProjectEditorialAgentLimits: Sendable, Equatable {
    public var maximumRequests: Int
    public var maximumToolCalls: Int
    public var contextTokens: Int
    public var outputTokens: Int
    public var unloadModelWhenFinished: Bool

    public init(maximumRequests: Int = 12, maximumToolCalls: Int = 20, contextTokens: Int = 12_288,
                outputTokens: Int = 1_024, unloadModelWhenFinished: Bool = true) {
        self.maximumRequests = min(24, max(1, maximumRequests))
        self.maximumToolCalls = min(40, max(1, maximumToolCalls))
        self.contextTokens = min(32_768, max(2_048, contextTokens))
        self.outputTokens = min(2_048, max(128, outputTokens))
        self.unloadModelWhenFinished = unloadModelWhenFinished
    }
}

public struct ProjectEditorialAgentProgress: Sendable, Equatable {
    public var requestNumber: Int
    public var toolCallCount: Int
    public var message: String
    public init(requestNumber: Int, toolCallCount: Int, message: String) {
        self.requestNumber = requestNumber; self.toolCallCount = toolCallCount; self.message = message
    }
}

public struct ProjectEditorialAgentMetrics: Sendable, Codable, Equatable {
    public var modelRequests: Int
    public var toolCalls: Int
    public var repeatedCallsRejected: Int
    public var invalidToolCalls: Int
    public var modelElapsedSeconds: Double
    public var promptTokens: Int
    public var generatedTokens: Int
    public var elapsedSeconds: Double
}

public struct ProjectEditorialAgentResult: Sendable {
    public var plan: ProjectEditorialPlan
    /// An isolated, compiled value copy. The source project is never mutated;
    /// discarding this value cancels the entire experimental draft.
    public var compiledDraft: ProjectDocument
    public var metrics: ProjectEditorialAgentMetrics
    public var events: [String]
    public var finalMessage: String
}

public enum ProjectEditorialGenerationRoute: String, Sendable {
    case toolAgent
    case structuredPlanner
}

public struct ProjectEditorialGenerationResult: Sendable {
    public var plan: ProjectEditorialPlan
    public var compiledDraft: ProjectDocument
    public var route: ProjectEditorialGenerationRoute
    public var agentMetrics: ProjectEditorialAgentMetrics?
    public var agentEvents: [String]
    public var finalMessage: String
}

public enum ProjectEditorialNoDraft: Error, LocalizedError, Equatable, Sendable {
    case noMatchingDialogue

    public var errorDescription: String? {
        "I couldn't find enough matching dialogue in the passages I reviewed. No draft was created and your timeline is unchanged. Add the relevant interview or try a different brief."
    }
}

/// Deterministic local executor for the experimental agent's small tool set.
/// It owns a draft copy and never commits changes to the caller's project.
public struct ProjectEditorialAgentDraft: Sendable {
    private struct Arguments: Decodable {
        var query: String?
        var limit: Int?
        var passage_id: String?
        var segment_id: String?
        var passage_ids: [String]?
        var optional_passage_ids: [String]?
        var intent: String?
        var summary: String?
        var picture_asset_id: String??
        var action: String?
        var other_id: String??
        var rationale: String?
    }

    private let request: ProjectEditorialRequest
    private let source: ProjectDocument
    private let beatByToken: [String: ProjectEditorialBeatContext]
    private let tokenByBeatID: [UUID: String]
    private let segmentByToken: [String: ProjectEditorialFootageSegment]
    private let tokenBySegmentID: [String: String]
    private let assetByToken: [String: ProjectEditorialAssetContext]
    private let tokenByAssetID: [UUID: String]
    private var selectedBeatIDs: [UUID] = []
    private var cutaways: [ProjectBrollPlacement] = []
    private var intent = ""
    private var summary = ""
    private var primaryAssetID: UUID?
    private var compiledDraft: ProjectDocument?
    private var draftWarnings: [String] = []
    private var revealedPassageTokens = Set<String>()
    private var passageSearchCount = 0
    private var footageSearchCount = 0
    private var revisionCount = 0
    private var roughCutAttemptCount = 0
    private var projectInspected = false
    private var draftInspected = false
    private var reviewDecisionMade = false
    private var runtimeSearchRecoveryUnlocked = false

    public init(request: ProjectEditorialRequest, sourceProject: ProjectDocument) {
        self.request = request
        self.source = sourceProject
        var beats: [String: ProjectEditorialBeatContext] = [:]
        var beatTokens: [UUID: String] = [:]
        for (index, beat) in request.beats.enumerated() {
            let token = String(format: "B%03d", index + 1)
            beats[token] = beat; beatTokens[beat.id] = token
        }
        beatByToken = beats; tokenByBeatID = beatTokens
        var segments: [String: ProjectEditorialFootageSegment] = [:]
        var segmentTokens: [String: String] = [:]
        for (index, segment) in request.segmentCatalog.enumerated() {
            let token = String(format: "S%03d", index + 1)
            segments[token] = segment; segmentTokens[segment.id] = token
        }
        segmentByToken = segments; tokenBySegmentID = segmentTokens
        var assets: [String: ProjectEditorialAssetContext] = [:]
        var assetTokens: [UUID: String] = [:]
        for (index, asset) in request.assets.enumerated() {
            let token = String(format: "A%03d", index + 1)
            assets[token] = asset; assetTokens[asset.assetID] = token
        }
        assetByToken = assets; tokenByAssetID = assetTokens
    }

    public var hasDraft: Bool { compiledDraft != nil }
    public var hasInspectedProject: Bool { projectInspected }
    public var hasInspectedDraft: Bool { draftInspected }
    public var hasReviewDecision: Bool { reviewDecisionMade }
    public var canSearchPassages: Bool {
        !hasDraft && passageSearchCount < (runtimeSearchRecoveryUnlocked ? 5 : 3)
    }
    public var canCreateDraft: Bool { projectInspected && !hasDraft && roughCutAttemptCount < 3 }
    var canReportNoMatchingDialogue: Bool {
        projectInspected && passageSearchCount > 0 && roughCutAttemptCount == 0 && !hasDraft
    }
    public var canSearchFootage: Bool { hasDraft && footageSearchCount < 1 }
    public var canReviseDraft: Bool { hasDraft && revisionCount < 1 }
    public var canInspectDraft: Bool { hasDraft && !draftInspected }

    /// A compact, isolated review payload for a flagged spoken opening. Keeping
    /// this out of the full agent transcript prevents unrelated edit history
    /// from competing with an objectively incomplete first sentence.
    public func focusedOpeningReviewContext() -> [String: Any]? {
        guard draftInspected,
              let firstID = selectedBeatIDs.first,
              let first = request.beats.first(where: { $0.id == firstID }),
              ProjectEditorialReviewEvidence.requiresOpeningContext(first),
              let opening = draftSummary(note: "")["openingReview"] as? [String: Any] else {
            return nil
        }
        return ["brief": request.creativeBrief, "openingReview": opening]
    }

    /// Apply an editorial decision to a disposable copy first. A rejected or
    /// invalid choice leaves the original draft and its inspection state intact.
    public mutating func applyReviewCorrection(action: String, passageID: String? = nil, otherID: String? = nil) throws -> Bool {
        guard draftInspected else {
            throw ProjectEditorialPlanError.invalidPlan("inspect the current draft before deciding on a correction")
        }
        if action == "retain" { return false }
        guard ["extend", "remove", "replace", "reorder"].contains(action), let passageID else {
            throw ProjectEditorialPlanError.invalidPlan("choose retain, extend, remove, replace, or reorder with a valid passage ID")
        }
        var trial = self
        var args = Arguments()
        args.action = action == "extend" ? "add" : action == "reorder" ? "move" : action
        args.passage_id = passageID
        args.other_id = otherID
        let before = trial.selectedBeatIDs
        _ = try trial.reviseRoughCut(args)
        guard trial.selectedBeatIDs != before else {
            throw ProjectEditorialPlanError.invalidPlan("the requested correction did not change the passage order")
        }
        self = trial
        return true
    }

    /// Discover supporting footage once the editor has selected a narrative.
    /// The shortlist is evidence for the model, never an automatic placement.
    public mutating func discoverSupportingFootage() -> String? {
        guard canSearchFootage, !request.segmentCatalog.isEmpty else { return nil }
        let tokens = selectedBeatIDs.prefix(4).compactMap { tokenByBeatID[$0] }
        guard !tokens.isEmpty else { return nil }
        let brief = request.creativeBrief.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = [intent, summary, brief].filter { !$0.isEmpty }.joined(separator: " ")
        guard !query.isEmpty else { return nil }
        let result = searchFootage(query: query, passageIDs: tokens, limit: 3)
        guard result["ok"] as? Bool != false else { return nil }
        footageSearchCount += 1
        return encode(result)
    }

    /// Executes one named local editing tool. Arguments are a JSON object from
    /// Ollama; malformed or unsafe edits return an error without changing state.
    public mutating func execute(name: String, arguments data: Data) -> String {
        do {
            let normalizedArguments = try Self.normalizeSearchLimit(in: data, for: name)
            let args = try JSONDecoder().decode(Arguments.self, from: normalizedArguments)
            let result: [String: Any]
            switch name {
            case "inspect_project":
                guard !projectInspected else { return encode(["ok": false, "error": "Project overview already supplied. Search a transcript topic or build the rough cut."]) }
                projectInspected = true
                result = inspectProject()
            case "search_passages":
                guard canSearchPassages else {
                    return encode(["ok": false, "error": "Transcript exploration is complete. Search results contain full passages; build the rough cut now."])
                }
                let search = searchPassages(query: args.query ?? "", limit: args.limit ?? 8)
                if search["ok"] as? Bool != false { passageSearchCount += 1 }
                result = search
            case "no_matching_dialogue":
                guard canReportNoMatchingDialogue,
                      let fields = try JSONSerialization.jsonObject(with: normalizedArguments) as? [String: Any],
                      fields.isEmpty else {
                    return encode(["ok": false, "error": "Report no match only after inspecting and searching, before attempting a cut, and without arguments."])
                }
                result = ["ok": true, "outcome": "no_matching_dialogue", "draftChanged": false]
            case "search_footage":
                guard canSearchFootage else {
                    return encode(["ok": false, "error": "Search is available once, after a rough cut. Reuse the existing shortlist and review the draft."])
                }
                let search = searchFootage(query: args.query ?? "", passageIDs: args.passage_ids ?? [], limit: args.limit ?? 3)
                if search["ok"] as? Bool != false { footageSearchCount += 1 }
                result = search
            case "make_rough_cut":
                guard canCreateDraft else {
                    let reason = projectInspected
                        ? "The rough-cut retry limit is complete. Use the remaining offered transcript search to add eligible passages, then finish only if a valid draft can be compiled."
                        : "Inspect the project and its candidate pool before creating a rough cut. No draft was changed."
                    return encode(["ok": false, "error": reason, "draftChanged": false])
                }
                roughCutAttemptCount += 1
                do {
                    result = try makeRoughCut(args)
                } catch let error as ProjectEditorialPlanError {
                    if case let .invalidPlan(reason) = error,
                       reason.contains("maximum available duration") || reason.contains("unavailable") || reason.contains("not available") {
                        runtimeSearchRecoveryUnlocked = true
                        let targetMessage = request.requestedDuration.map {
                            "The requested range starts at \(rounded($0.minimumSeconds)) seconds."
                        } ?? ""
                        return encode([
                            "ok": false,
                            "error": "\(reason). \(targetMessage) Search for new complete passages and retry; previously returned IDs are omitted from later search results. No draft was changed.",
                            "draftChanged": false
                        ])
                    }
                    throw error
                }
            case "revise_rough_cut":
                guard canReviseDraft else {
                    return encode(["ok": false, "error": "The targeted revision allowance has been used. Inspect the current draft and finish."])
                }
                result = try reviseRoughCut(args)
            case "add_cutaway": result = try addCutaway(args)
            case "inspect_draft": result = inspectDraft()
            case "review_decision":
                guard draftInspected, !reviewDecisionMade, let action = args.action else {
                    throw ProjectEditorialPlanError.invalidPlan("inspect the current draft before making one review decision")
                }
                let changed = try applyReviewCorrection(action: action, passageID: args.passage_id, otherID: args.other_id ?? nil)
                reviewDecisionMade = true
                result = draftSummary(note: changed ? "Correction applied. Inspect the changed timeline before finishing." : "Draft retained; editorial warnings remain for review.")
            default: return encode(["ok": false, "error": "Unknown editing tool. No edit was made."])
            }
            return encode(result)
        } catch {
            return encode(["ok": false, "error": String(Self.argumentError(error).prefix(280)), "draftChanged": false])
        }
    }

    private static func argumentError(_ error: Error) -> String {
        guard let decoding = error as? DecodingError else { return error.localizedDescription }
        let context: DecodingError.Context
        let expected: String
        switch decoding {
        case let .typeMismatch(type, value): context = value; expected = "expected \(type)"
        case let .valueNotFound(type, value): context = value; expected = "expected a value of type \(type)"
        case let .keyNotFound(key, value): context = value; expected = "missing required field \(key.stringValue)"
        case let .dataCorrupted(value): context = value; expected = "value is invalid"
        @unknown default: return error.localizedDescription
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return "Tool arguments at \(path.isEmpty ? "request" : path): \(expected). \(context.debugDescription)"
    }

    public func finalizedResult() throws -> (ProjectEditorialPlan, ProjectDocument) {
        guard !selectedBeatIDs.isEmpty, let compiledDraft else {
            throw ProjectEditorialPlanError.invalidPlan("the agent did not create a valid rough cut")
        }
        guard draftInspected else {
            throw ProjectEditorialPlanError.invalidPlan("inspect the compiled draft after its latest change before finishing")
        }
        guard reviewDecisionMade else {
            throw ProjectEditorialPlanError.invalidPlan("make an explicit review decision before finishing")
        }
        let reviewWarnings = (draftSummary(note: "")["warnings"] as? [String]) ?? []
        let plan = ProjectEditorialPlan(
            intent: intent, summary: summary, primaryAssetID: primaryAssetID,
            orderedBeatIDs: selectedBeatIDs, brollPlacements: cutaways,
            planningWarnings: reviewWarnings.isEmpty ? nil : reviewWarnings
        )
        return (plan, compiledDraft)
    }

    /// Some local models quote a search result count despite the integer tool
    /// schema. Normalize just the canonical, in-range representation; leave
    /// malformed values to the decoder and all other tool arguments untouched.
    private static func normalizeSearchLimit(in data: Data, for tool: String) throws -> Data {
        let maximum: Int
        switch tool {
        case "search_passages": maximum = 8
        case "search_footage": maximum = 3
        default: return data
        }
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["limit"] as? String, text.utf8.count == 1,
              let count = Int(text), (1...maximum).contains(count) else { return data }
        object["limit"] = count
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func inspectProject() -> [String: Any] {
        let target: Any = request.requestedDuration.map {
            ["minimum": $0.minimumSeconds, "maximum": $0.maximumSeconds] as [String: Any]
        } ?? NSNull()
        let candidatePool = runtimeCandidatePool()
        let candidatePoolSeconds = candidatePool.reduce(0) { $0 + $1.availableDurationSeconds }
        var result: [String: Any] = [
            "ok": true, "project": String(source.name.prefix(100)), "brief": String(request.creativeBrief.prefix(900)),
            "runtimeTargetSeconds": target, "frameRate": request.frameRate.framesPerSecond,
            "timelineExists": request.hasVideoTimeline, "assets": request.assets.prefix(16).map { asset in
                ["id": tokenByAssetID[asset.assetID] ?? "", "name": asset.name, "video": asset.isVideo,
                 "duration": rounded(asset.durationSeconds)] as [String: Any]
            },
            "completePassageCount": request.beats.count, "visualSegmentCount": request.segmentCatalog.count,
            "runtimeCandidatePool": candidatePool.map(runtimePoolPassage),
            "runtimeCandidatePoolSeconds": rounded(candidatePoolSeconds),
            "runtimeCandidatePoolSufficient": request.requestedDuration.map { candidatePoolSeconds >= $0.minimumSeconds } ?? true,
            "currentTimelineClipCount": request.clips.count
        ]
        let timingChoices = runtimeTimingChoices(from: candidatePool)
        if !timingChoices.isEmpty { result["verifiedTimingOnlyOptions"] = timingChoices }
        return result
    }

    /// A few premeasured options to keep the model from guessing passage sums.
    /// These are timing evidence, not story recommendations or applied cuts.
    private func runtimeTimingChoices(from pool: [ProjectEditorialBeatContext]) -> [[String: Any]] {
        guard let target = request.requestedDuration, target.maximumSeconds <= 75 else { return [] }
        var ranked: [(beat: ProjectEditorialBeatContext, rank: Int)] =
            pool.prefix(14).enumerated().map { entry in (entry.element, entry.offset) }
        ranked.sort { left, right in
            if left.beat.startSeconds == right.beat.startSeconds { return left.rank < right.rank }
            return left.beat.startSeconds < right.beat.startSeconds
        }
        let fps = request.frameRate.framesPerSecond
        let lower = Int64(ceil(target.minimumSeconds * fps - 1e-9))
        let upper = Int64(floor(target.maximumSeconds * fps + 1e-9))
        guard lower <= upper else { return [] }
        var viable: [(indices: [Int], frames: Int64, score: Int)] = []
        func enumerate(_ start: Int, _ chosen: [Int], _ frames: Int64, _ score: Int) {
            if !chosen.isEmpty, frames >= lower {
                viable.append((chosen, frames, score))
            }
            guard chosen.count < 4 else { return }
            for index in start..<ranked.count {
                let item = ranked[index]
                if chosen.isEmpty && ProjectEditorialReviewEvidence.requiresOpeningContext(item.beat) { continue }
                if let last = chosen.last, Self.transcriptRangesOverlap(ranked[last].beat, item.beat) { continue }
                let length = Int64((item.beat.availableDurationSeconds * fps).rounded())
                guard length > 0, frames + length <= upper else { continue }
                enumerate(index + 1, chosen + [index], frames + length, score + item.rank)
            }
        }
        enumerate(0, [], 0, 0)
        let center = (lower + upper) / 2
        let sorted = viable.sorted { a, b in
            let aAverage = a.score * b.indices.count
            let bAverage = b.score * a.indices.count
            if aAverage != bAverage { return aAverage < bAverage }
            let aDistance = abs(a.frames - center)
            let bDistance = abs(b.frames - center)
            if aDistance != bDistance { return aDistance < bDistance }
            return a.indices.lexicographicallyPrecedes(b.indices)
        }
        var openings = Set<Int>()
        var choices: [[String: Any]] = []
        for option in sorted {
            guard let head = option.indices.first, openings.insert(head).inserted else { continue }
            let beats: [ProjectEditorialBeatContext] = option.indices.map { ranked[$0].beat }
            let ids = beats.map { $0.id }
            guard (try? ProjectEditorialPlanCompiler.validateRequestedDuration(beatIDs: ids, request: request)) != nil else { continue }
            choices.append(["passageIDs": beats.compactMap { tokenByBeatID[$0.id] },
                            "seconds": rounded(Double(option.frames) / fps)])
            if choices.count == 4 { break }
        }
        return choices
    }

    /// Selects a bounded, diverse pool before the model is asked to make a cut.
    /// The model still owns narrative order and choices; this pool removes the
    /// need for it to discover enough duration through repeated searches.
    private func runtimeCandidatePool(
        excluding excluded: Set<UUID> = [], matching relevanceQuery: String? = nil
    ) -> [ProjectEditorialBeatContext] {
        let query = relevanceQuery
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { $0.isEmpty ? nil : $0 } ?? request.creativeBrief
        let briefTerms = words(query)
        let embedding = NLEmbedding.sentenceEmbedding(for: .english)
        let ranked = request.beats.compactMap { beat -> (ProjectEditorialBeatContext, Double)? in
            guard !excluded.contains(beat.id), !beat.isRepeatedStatement,
                  !beat.mayBeIncompleteOpening, !beat.mayEndMidThought,
                  beat.availableDurationSeconds >= 0.8 else { return nil }
            let terms = words(beat.transcript)
            let lexical = Double(terms.intersection(briefTerms).count) / Double(max(1, terms.count))
            let semanticDistance = embedding?.distance(between: query, and: beat.transcript) ?? 1
            let semantic = semanticDistance.isFinite ? 1 - semanticDistance : 0
            let confidence = beat.transcriptionConfidence ?? 0.5
            let score = lexical * 4 + semantic + (confidence - 0.5) * 0.1
            return (beat, score)
        }.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            if lhs.0.startSeconds != rhs.0.startSeconds { return lhs.0.startSeconds < rhs.0.startSeconds }
            return lhs.0.id.uuidString < rhs.0.id.uuidString
        }
        let targetSeconds = (request.requestedDuration?.minimumSeconds ?? 120) * 1.2
        let maximumPoolCount = min(180, request.beats.count)
        var pool: [ProjectEditorialBeatContext] = []
        var seconds = 0.0
        for (beat, _) in ranked {
            let overlap = pool.contains { existing in
                max(existing.startSeconds, beat.startSeconds) < min(existing.endSeconds, beat.endSeconds) - 0.05
            }
            guard !overlap else { continue }
            // Keep relevance as a ranking signal, never a hard gate: a same-topic
            // passage can still be needed to make the requested runtime feasible.
            guard pool.count < maximumPoolCount else { break }
            pool.append(beat); seconds += beat.availableDurationSeconds
            if seconds >= targetSeconds { break }
        }
        return pool
    }

    private func runtimePoolPassage(_ beat: ProjectEditorialBeatContext) -> [String: Any] {
        return ["id": tokenByBeatID[beat.id] ?? "", "text": beat.transcript,
                "seconds": rounded(beat.availableDurationSeconds), "important": beat.isImportant,
                "incompleteOpening": beat.mayBeIncompleteOpening, "incompleteEnding": beat.mayEndMidThought,
                "repeated": beat.isRepeatedStatement]
    }

    private mutating func searchPassages(query: String, limit: Int) -> [String: Any] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ["ok": false, "error": "Enter one or more topic words.", "results": []]
        }
        let terms = words(query)
        let embedding = NLEmbedding.sentenceEmbedding(for: .english)
        let indexed = request.beats.enumerated().compactMap { index, beat -> (Double, Int, ProjectEditorialBeatContext)? in
            let text = words(beat.transcript)
            let overlap = terms.intersection(text).count
            let phraseBoost = beat.transcript.localizedCaseInsensitiveContains(query) ? 4 : 0
            let distance = embedding?.distance(between: query, and: beat.transcript)
            let semantic = distance.flatMap { $0.isFinite ? 1 - $0 : nil }
            let score = Double(overlap * 3 + phraseBoost) + (semantic ?? 0)
            let token = tokenByBeatID[beat.id] ?? ""
            return (overlap > 0 || phraseBoost > 0 || (semantic ?? -1) > 0) && !revealedPassageTokens.contains(token) ? (score, index, beat) : nil
        }.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 > $1.0 }
        let selected = indexed.prefix(min(8, max(1, limit))).map { $0.2 }
        for beat in selected {
            if let token = tokenByBeatID[beat.id] { revealedPassageTokens.insert(token) }
        }
        let results = selected.map(passage)
        let revealedSeconds = revealedPassageTokens.compactMap { beatByToken[$0]?.availableDurationSeconds }.reduce(0, +)
        return ["ok": true, "query": String(query.prefix(120)), "count": results.count, "results": results,
                "revealedPoolSeconds": rounded(revealedSeconds),
                "targetMinimumSeconds": request.requestedDuration.map { rounded($0.minimumSeconds) as Any } ?? NSNull(),
                "poolNote": "The revealed duration is an upper bound, not a guarantee of a coherent or feasible cut. Select a sufficiently large, relevant ordered pool; Framewise calculates the final subset.",
                "note": results.isEmpty ? "No new passages matched. Search a different story topic." : "Full passages are shown; later searches will omit these IDs."]
    }

    private func searchFootage(query: String, passageIDs: [String], limit: Int) -> [String: Any] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            return ["ok": false, "error": "Describe the scene, activity, or visual tone to find.", "groups": []]
        }
        guard (1...4).contains(passageIDs.count), Set(passageIDs).count == passageIDs.count,
              passageIDs.allSatisfy({ token in
                  guard let beat = beatByToken[token] else { return false }
                  return selectedBeatIDs.contains(beat.id)
              }) else {
            return ["ok": false, "error": "Use one to four unique selected B### passages from the current draft.", "groups": []]
        }

        let embedding = NLEmbedding.sentenceEmbedding(for: .english)
        let normalizedLimit = min(3, max(1, limit))
        let queryTerms = footageSearchTerms(normalizedQuery)
        let primaryIDs = request.hasVideoTimeline ? request.primaryVideoAssetIDs : Set([primaryAssetID].compactMap { $0 })
        var groups = [[String: Any]]()
        var resultCount = 0
        for passageToken in passageIDs {
            guard let beat = beatByToken[passageToken] else { continue }
            let passageTerms = footageSearchTerms(beat.transcript)
            let hits = request.segmentCatalog.compactMap { segment -> (ProjectEditorialFootageSegment, ProjectBrollRelevanceCategory, Double?, Int)? in
                guard segment.context.availableDurationSeconds >= 0.4,
                      !primaryIDs.contains(segment.context.assetID),
                      let relevance = ProjectBrollGrounding.relevance(segment: segment.context, to: beat.transcript, brief: request.creativeBrief) else { return nil }
                let evidence = footageEvidence(segment)
                let similarity: Double?
                if let embedding {
                    let queryDistance = embedding.distance(between: normalizedQuery, and: evidence)
                    let passageDistance = embedding.distance(between: beat.transcript, and: evidence)
                    let querySimilarity = queryDistance.isFinite ? 1 - queryDistance : nil
                    let passageSimilarity = passageDistance.isFinite ? 1 - passageDistance : nil
                    switch (querySimilarity, passageSimilarity) {
                    case let (query?, passage?): similarity = query * 0.4 + passage * 0.6
                    case let (query?, nil): similarity = query
                    case let (nil, passage?): similarity = passage
                    case (nil, nil): similarity = nil
                    }
                } else {
                    similarity = nil
                }
                let evidenceTerms = footageSearchTerms(evidence)
                let lexicalMatches = queryTerms.intersection(evidenceTerms).count * 2
                    + passageTerms.intersection(evidenceTerms).count * 3
                return (segment, relevance, similarity, lexicalMatches)
            }.sorted { left, right in
                if let leftSimilarity = left.2, let rightSimilarity = right.2,
                   leftSimilarity != rightSimilarity { return leftSimilarity > rightSimilarity }
                if left.3 != right.3 { return left.3 > right.3 }
                if left.0.context.sourceName != right.0.context.sourceName {
                    return left.0.context.sourceName.localizedStandardCompare(right.0.context.sourceName) == .orderedAscending
                }
                if left.0.sourceStartFrame != right.0.sourceStartFrame { return left.0.sourceStartFrame < right.0.sourceStartFrame }
                return left.0.id < right.0.id
            }
            let candidates = hits.prefix(normalizedLimit).map { segment, category, _, _ -> [String: Any] in
                ["id": tokenBySegmentID[segment.id] ?? "", "relevance": category.rawValue,
                 "source": segment.context.sourceName,
                 "description": String(segment.context.semanticDescription.prefix(220)),
                 "labels": segment.context.visualLabels.prefix(6).map(\.name),
                 "availableSeconds": rounded(segment.context.availableDurationSeconds)]
            }
            resultCount += candidates.count
            groups.append([
                "passageID": passageToken,
                "text": String(beat.transcript.prefix(220)),
                "candidates": candidates,
                "note": candidates.isEmpty ? "No safe cutaway candidate for this passage; keep the interview visible." : "Choose imagery for its direct, contextual, or illustrative role; labels describe sampled frames only."
            ])
        }
        return ["ok": true, "count": resultCount, "groups": groups,
                "retrieval": embedding == nil ? "local_keyword_fallback" : "apple_sentence_embedding",
                "note": "Semantic similarity ranks footage locally; it is not factual proof. Concrete claims still require matching visual evidence."]
    }

    private func footageEvidence(_ segment: ProjectEditorialFootageSegment) -> String {
        let labels = segment.context.visualLabels
            .filter { $0.confidence >= 0.20 }
            .prefix(8)
            .map { label in label.name }
            .joined(separator: ", ")
        return [segment.context.semanticDescription, labels].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private mutating func makeRoughCut(_ args: Arguments) throws -> [String: Any] {
        guard let tokens = args.passage_ids, (1...48).contains(tokens.count),
              Set(tokens).count == tokens.count,
              let proposedIntent = args.intent?.trimmingCharacters(in: .whitespacesAndNewlines), !proposedIntent.isEmpty,
              proposedIntent.count <= 300,
              let proposedSummary = args.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !proposedSummary.isEmpty,
              proposedSummary.count <= 700 else {
            throw ProjectEditorialPlanError.invalidPlan("provide unique available passage IDs, concise intent, and summary")
        }
        guard tokens.allSatisfy({ beatByToken[$0] != nil }) else {
            throw ProjectEditorialPlanError.invalidPlan("one or more passage IDs are not available; search the transcript and retry")
        }
        let proposedPrimary: UUID?
        if request.hasVideoTimeline {
            proposedPrimary = nil
        } else {
            let token = args.picture_asset_id ?? nil
            guard let token, let asset = assetByToken[token], asset.isVideo else {
                throw ProjectEditorialPlanError.invalidPlan("choose one available A### video as the picture source")
            }
            proposedPrimary = asset.assetID
        }
        let beats = tokens.compactMap { beatByToken[$0] }
        // The model's ordered IDs are the selected story. Never add transcript
        // candidates behind its back to satisfy a runtime preference.
        for index in beats.indices {
            for later in beats.indices where later > index {
                guard !Self.transcriptRangesOverlap(beats[index], beats[later]) else {
                    throw ProjectEditorialPlanError.invalidPlan("selected passages overlap in source time; choose non-overlapping passage IDs")
                }
            }
        }
        let optional = args.optional_passage_ids ?? []
        let middle = Set(tokens.dropFirst().dropLast())
        guard Set(optional).count == optional.count, Set(optional).isSubset(of: middle) else {
            throw ProjectEditorialPlanError.invalidPlan("optional passages must be unique IDs already selected in the middle of this draft")
        }
        let nominated = beats.map(\.id)
        let initial = try reviewableSelection(preserving: nominated)
        let optionalIDs = Set(optional.compactMap { beatByToken[$0]?.id })
        let selection: ProjectEditorialRuntimeOptimizer.Selection
        if initial.warning != nil, !optionalIDs.isEmpty,
           let fitted = try? ProjectEditorialRuntimeOptimizer.select(
                orderedBeatIDs: nominated, requiredBeatIDs: Set(nominated).subtracting(optionalIDs), request: request
           ) {
            selection = .init(beatIDs: fitted, warning: nil)
        } else {
            selection = initial
        }
        let optimized = selection.beatIDs
        let old = (selectedBeatIDs, intent, summary, primaryAssetID, compiledDraft, draftWarnings)
        selectedBeatIDs = optimized; intent = proposedIntent; summary = proposedSummary
        primaryAssetID = proposedPrimary; cutaways = []; draftInspected = false; draftWarnings = selection.warning.map { [$0] } ?? []
        do { compiledDraft = try compileCurrentDraft() }
        catch {
            selectedBeatIDs = old.0; intent = old.1; summary = old.2
            primaryAssetID = old.3; compiledDraft = old.4; draftWarnings = old.5
            throw error
        }
        var response = draftSummary(note: "Rough cut compiled. Exact timing, source ranges, linked dialogue audio, captions, and track placement were calculated by Framewise.")
        if optimized != nominated {
            let included = Set(optimized)
            response["omittedOptionalPassageIDs"] = nominated.filter { !included.contains($0) }.compactMap { tokenByBeatID[$0] }
        }
        return response
    }

    private mutating func reviseRoughCut(_ args: Arguments) throws -> [String: Any] {
        guard compiledDraft != nil, let action = args.action, let token = args.passage_id,
              let beat = beatByToken[token] else {
            throw ProjectEditorialPlanError.invalidPlan("create a draft and use an available passage ID before revising")
        }
        var revised = selectedBeatIDs
        let existingIndex = revised.firstIndex(of: beat.id)
        switch action {
        case "remove":
            guard let index = existingIndex else { throw ProjectEditorialPlanError.invalidPlan("that passage is not in the draft") }
            revised.remove(at: index)
        case "replace":
            guard let index = existingIndex, let replacementToken = args.other_id ?? nil,
                  let replacement = beatByToken[replacementToken], !revised.contains(replacement.id) else {
                throw ProjectEditorialPlanError.invalidPlan("provide a current passage and one unused replacement passage")
            }
            revised[index] = replacement.id
        case "move":
            guard let index = existingIndex, let beforeToken = args.other_id ?? nil,
                  let before = beatByToken[beforeToken], let target = revised.firstIndex(of: before.id) else {
                throw ProjectEditorialPlanError.invalidPlan("move a selected passage before another selected passage")
            }
            revised.remove(at: index)
            let insertAt = target > index ? target - 1 : target
            revised.insert(beat.id, at: insertAt)
        case "add":
            guard existingIndex == nil else { throw ProjectEditorialPlanError.invalidPlan("that passage is already in the draft") }
            let insertion: Int
            if let beforeToken = args.other_id ?? nil {
                guard let before = beatByToken[beforeToken], let target = revised.firstIndex(of: before.id) else {
                    throw ProjectEditorialPlanError.invalidPlan("the insertion destination must be a selected passage")
                }
                insertion = target
            } else { insertion = revised.endIndex }
            revised.insert(beat.id, at: insertion)
        default: throw ProjectEditorialPlanError.invalidPlan("supported changes are add, remove, replace, or move")
        }
        guard !revised.isEmpty else { throw ProjectEditorialPlanError.invalidPlan("a documentary draft must contain at least one passage") }
        let revisedBeats = revised.compactMap { id in request.beats.first(where: { $0.id == id }) }
        for index in revisedBeats.indices {
            for later in revisedBeats.indices where later > index {
                guard !Self.transcriptRangesOverlap(revisedBeats[index], revisedBeats[later]) else {
                    throw ProjectEditorialPlanError.invalidPlan("revised passages overlap in source time; choose non-overlapping passage IDs")
                }
            }
        }
        let selection = try reviewableSelection(preserving: revised)
        let oldIDs = selectedBeatIDs
        let oldInspection = draftInspected
        let oldWarnings = draftWarnings
        selectedBeatIDs = selection.beatIDs
        draftWarnings = selection.warning.map { [$0] } ?? []
        draftInspected = false
        reviewDecisionMade = false
        do { compiledDraft = try compileCurrentDraft(); revisionCount += 1 }
        catch { selectedBeatIDs = oldIDs; draftWarnings = oldWarnings; draftInspected = oldInspection; throw error }
        return draftSummary(note: "Applied one targeted (action) change and recompiled the disposable draft.")
    }

    private mutating func addCutaway(_ args: Arguments) throws -> [String: Any] {
        guard compiledDraft != nil, let segmentToken = args.segment_id, let segment = segmentByToken[segmentToken],
              let beatToken = args.passage_id, let beat = beatByToken[beatToken], selectedBeatIDs.contains(beat.id),
              let rationale = args.rationale?.trimmingCharacters(in: .whitespacesAndNewlines), !rationale.isEmpty,
              rationale.count <= 180 else {
            throw ProjectEditorialPlanError.invalidPlan("choose a selected dialogue passage and an available segment, with a short rationale")
        }
        guard cutaways.count < 8 else { throw ProjectEditorialPlanError.tooManyBrollPlacements }
        guard !cutaways.contains(where: { $0.segmentID == segment.id || $0.anchorBeatID == beat.id }) else {
            throw ProjectEditorialPlanError.invalidPlan("that passage already has a cutaway or this segment is already used")
        }
        let primaryIDs = request.hasVideoTimeline ? request.primaryVideoAssetIDs : Set([primaryAssetID].compactMap { $0 })
        guard !primaryIDs.contains(segment.context.assetID),
              let relevance = ProjectBrollGrounding.relevance(segment: segment.context, to: beat.transcript, brief: request.creativeBrief) else {
            throw ProjectEditorialPlanError.invalidBroll(segment.id, "sampled visual labels do not support this dialogue")
        }
        cutaways.append(ProjectBrollPlacement(segmentID: segment.id, anchorBeatID: beat.id, rationale: rationale))
        let oldInspection = draftInspected
        draftInspected = false
        reviewDecisionMade = false
        do { compiledDraft = try compileCurrentDraft() }
        catch { cutaways.removeLast(); draftInspected = oldInspection; throw error }
        var response = draftSummary(note: "Cutaway added as \(relevance.rawValue) footage; the interview audio remains on its dialogue track.")
        response["relevanceCategory"] = relevance.rawValue
        return response
    }

    private func reviewableSelection(preserving beatIDs: [UUID]) throws -> ProjectEditorialRuntimeOptimizer.Selection {
        guard !beatIDs.isEmpty,
              beatIDs.allSatisfy({ id in request.beats.contains(where: { $0.id == id }) }) else {
            throw ProjectEditorialPlanError.invalidPlan("the draft contains an unavailable passage")
        }
        let duration = beatIDs.compactMap { id in request.beats.first(where: { $0.id == id })?.availableDurationSeconds }.reduce(0, +)
        let warning: String?
        if let target = request.requestedDuration, !target.contains(duration) {
            warning = "Requested runtime was not achievable from the model-selected passages. This reviewable draft is \(Int(duration.rounded())) seconds for a \(Int(target.minimumSeconds))–\(Int(target.maximumSeconds))-second request; inspect the duration before approval."
        } else { warning = nil }
        return .init(beatIDs: beatIDs, warning: warning)
    }

    private func compileCurrentDraft() throws -> ProjectDocument {
        let plan = ProjectEditorialPlan(
            intent: intent, summary: summary, primaryAssetID: primaryAssetID,
            orderedBeatIDs: selectedBeatIDs, brollPlacements: cutaways, planningWarnings: draftWarnings.isEmpty ? nil : draftWarnings
        )
        if let warning = draftWarnings.first(where: { $0.hasPrefix("Requested runtime was not achievable") }) {
            return try ProjectEditorialPlanCompiler.compileReviewableDraft(plan, for: request, in: source, warning: warning)
        }
        return try ProjectEditorialPlanCompiler.compile(plan, for: request, in: source)
    }

    private mutating func inspectDraft() -> [String: Any] {
        guard compiledDraft != nil else { return ["ok": false, "error": "No rough cut exists yet."] }
        draftInspected = true
        return draftSummary(note: "This is the compiled disposable draft. No source project has been changed.")
    }

    private func draftSummary(note: String) -> [String: Any] {
        let beats = selectedBeatIDs.compactMap { id -> [String: Any]? in
            guard let beat = request.beats.first(where: { $0.id == id }), let token = tokenByBeatID[id] else { return nil }
            return ["id": token, "text": String(beat.transcript.prefix(220)),
                    "seconds": rounded(beat.availableDurationSeconds)]
        }
        let total = selectedBeatIDs.compactMap { id in request.beats.first(where: { $0.id == id })?.availableDurationSeconds }.reduce(0, +)
        let first = selectedBeatIDs.first.flatMap { id in request.beats.first(where: { $0.id == id }) }
        let last = selectedBeatIDs.last.flatMap { id in request.beats.first(where: { $0.id == id }) }
        var warnings: [String] = []
        if let first, first.mayBeIncompleteOpening { warnings.append("The first passage may begin or end mid-thought.") }
        if let last, last.mayEndMidThought { warnings.append("The last passage may end mid-thought.") }
        if let target = request.requestedDuration, !target.contains(total) { warnings.append("Compiled passage duration is outside the requested range.") }
        let alternatives = runtimeCandidatePool(excluding: Set(selectedBeatIDs)).prefix(6).map(runtimePoolPassage)
        var openingReview: [String: Any] = [:]
        if let first, ProjectEditorialReviewEvidence.requiresOpeningContext(first) {
            openingReview = passage(first)
            openingReview["needsReferentCheck"] = true
            openingReview["alternatives"] = alternatives
            openingReview["actions"] = ["retain", "replace", "add preceding passage before opening"]
        }
        var closingReview: [String: Any] = [:]
        if let last, last.mayEndMidThought {
            closingReview = passage(last)
            closingReview["alternatives"] = alternatives
            closingReview["actions"] = ["retain", "replace ending", "add a continuation after ending"]
        }
        return ["ok": true, "note": note, "openingReview": openingReview, "durationSeconds": rounded(total),
                "closingReview": closingReview,
                "continuityReview": ["orderedPassageIDs": selectedBeatIDs.compactMap { tokenByBeatID[$0] },
                                     "alternatives": alternatives,
                                     "actions": ["retain", "move", "replace", "add", "remove"]],
                "target": request.requestedDuration.map { ["min": $0.minimumSeconds, "max": $0.maximumSeconds] as Any } ?? NSNull(),
                "passageCount": beats.count, "passages": beats,
                "cutaways": cutaways.compactMap { placement -> [String: String]? in
                    guard let segmentToken = tokenBySegmentID[placement.segmentID],
                          let beatToken = tokenByBeatID[placement.anchorBeatID],
                          let segment = segmentByToken[segmentToken],
                          let beat = beatByToken[beatToken] else { return nil }
                    let category = ProjectBrollGrounding.relevance(segment: segment.context, to: beat.transcript, brief: request.creativeBrief)?.rawValue ?? "unknown"
                    return ["segment": segmentToken, "over": beatToken, "relevance": category, "reason": placement.rationale]
                },
                "warnings": warnings + draftWarnings, "compiledClipCount": compiledDraft?.clips.count ?? 0,
                "compiledCaptionCount": compiledDraft?.captions.count ?? 0]
    }

    private func passage(_ beat: ProjectEditorialBeatContext) -> [String: Any] {
        var result: [String: Any] = [
            "id": tokenByBeatID[beat.id] ?? "", "text": String(beat.transcript.prefix(1_000)),
            "seconds": rounded(beat.availableDurationSeconds), "important": beat.isImportant,
            "incompleteOpening": beat.mayBeIncompleteOpening, "incompleteEnding": beat.mayEndMidThought,
            "repeated": beat.isRepeatedStatement,
            "confidence": beat.transcriptionConfidence.map { rounded($0) as Any } ?? NSNull()
        ]
        if let index = request.beats.firstIndex(where: { $0.id == beat.id }) {
            if ProjectEditorialReviewEvidence.requiresOpeningContext(beat), index > request.beats.startIndex {
                let previous = request.beats[index - 1]
                let sameDialogueClip = source.videoTrack.map { track in
                    let start = Int64((previous.startSeconds * request.frameRate.framesPerSecond).rounded())
                    let end = Int64((beat.endSeconds * request.frameRate.framesPerSecond).rounded())
                    return source.clips.contains { clip in
                        clip.trackID == track.id && clip.enabled &&
                            clip.timelineStartFrame <= start && clip.timelineEndFrame >= end
                    }
                } ?? false
                if let pause = beat.speechPauseBeforeSeconds, pause <= 2.25,
                   beat.mayBeIncompleteOpening || sameDialogueClip,
                   let previousToken = tokenByBeatID[previous.id] {
                    result["adjacentContext"] = [
                        "relation": "immediately follows",
                        "passageID": previousToken,
                        "text": String(previous.transcript.prefix(300)),
                        "pauseSeconds": rounded(pause)
                    ] as [String: Any]
                }
            } else if beat.mayEndMidThought, request.beats.index(after: index) < request.beats.endIndex {
                let next = request.beats[index + 1]
                if let pause = next.speechPauseBeforeSeconds, pause <= 2.25,
                   let nextToken = tokenByBeatID[next.id] {
                    result["adjacentContext"] = [
                        "relation": "immediately continues into",
                        "passageID": nextToken,
                        "text": String(next.transcript.prefix(300)),
                        "pauseSeconds": rounded(pause)
                    ] as [String: Any]
                }
            }
        }
        return result
    }

    private func words(_ value: String) -> Set<String> {
        Set(value.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 })
    }

    private func footageSearchTerms(_ value: String) -> Set<String> {
        Set(words(value).map { term in
            if term.count > 5, term.hasSuffix("ies") { return String(term.dropLast(3)) + "y" }
            if term.count > 4, term.hasSuffix("s") { return String(term.dropLast()) }
            return term
        })
    }

    private static func transcriptRangesOverlap(_ lhs: ProjectEditorialBeatContext, _ rhs: ProjectEditorialBeatContext) -> Bool {
        max(lhs.startSeconds, rhs.startSeconds) < min(lhs.endSeconds, rhs.endSeconds) - 0.05
    }

    private func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    private func encode(_ value: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
              let string = String(data: data, encoding: .utf8) else {
            return #"{"ok":false,"error":"Tool result could not be encoded; no edit was made."}"#
        }
        return string
    }
}
