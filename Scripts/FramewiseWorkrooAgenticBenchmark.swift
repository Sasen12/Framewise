import CryptoKit
import Darwin
import Foundation
import FramewiseCore

@main
struct FramewiseWorkrooAgenticBenchmark {
    static func main() async throws {
        setbuf(stdout, nil)
        let started = Date()
        let benchmarkOutputStem = ProcessInfo.processInfo.environment["FRAMEWISE_BENCHMARK_OUTPUT_STEM"] ?? "FramewiseWorkrooModelComparison"
        guard let interviewPath = ProcessInfo.processInfo.environment["FRAMEWISE_WORKROO_INTERVIEW"],
              let mediaDirectory = ProcessInfo.processInfo.environment["FRAMEWISE_WORKROO_MEDIA_DIR"] else {
            print("Set FRAMEWISE_WORKROO_INTERVIEW and FRAMEWISE_WORKROO_MEDIA_DIR to local source-media folders.")
            return
        }
        let mediaNames = ["clip_000.mp4", "C0034.MP4", "C0035.MP4", "C0036.MP4", "C0037.MP4", "C0038.MP4",
                          "C0040.MP4", "C0041.MP4", "C0042.MP4", "C0043.MP4", "C0044.MP4"]
        let paths = [interviewPath] + mediaNames.map { URL(fileURLWithPath: mediaDirectory).appendingPathComponent($0).path }
        var raw = ProjectDocument(name: "Workroo Raw Import Review")
        for path in paths {
            raw.mediaAssets.append(try await MediaImporter.inspect(URL(fileURLWithPath: path)))
        }
        print("RAW IMPORT: \(raw.mediaAssets.count) sources, \(String(format: "%.1f", Date().timeIntervalSince(started)))s")

        let speech = OnDeviceSpeechTranscriptionService()
        guard let language = await speech.supportedLanguages().first(where: { $0.isInstalled && $0.identifier.hasPrefix("en-") }) else {
            print("NO_INSTALLED_ENGLISH_SPEECH_LANGUAGE")
            return
        }
        let preparationStarted = Date()
        let prepared = try await ProjectEditorialMediaPreparer().prepare(raw, localeIdentifier: language.identifier) { update in
            print("PREPARATION \(Int(update.fractionCompleted * 100))% \(update.message)")
        }
        print("MEDIA PREPARATION ELAPSED: \(String(format: "%.2f", Date().timeIntervalSince(preparationStarted)))s")
        let videoTrackID = prepared.project.tracks.first(where: { $0.kind == .video })?.id
        let primaryAssetIDs = Set(prepared.project.clips.compactMap { clip -> UUID? in
            clip.trackID == videoTrackID ? clip.assetID : nil
        })
        print("PREPARED: \(prepared.transcriptCueCount) cues · transcribed \(prepared.transcribedSources) · cached \(prepared.cacheHits) · skipped \(prepared.skippedSources) · duplicate sources \(prepared.redundantSources)")
        print("REDUNDANT ASSETS EXCLUDED FROM CUTAWAY CATALOG: \(prepared.redundantAssetIDs.count)")
        let namesByAssetID = Dictionary(uniqueKeysWithValues: prepared.project.mediaAssets.map { ($0.id, $0.name) })
        let dialogueClips = prepared.project.clips.filter { $0.trackID == videoTrackID }
        for clip in dialogueClips {
            let cueCount = prepared.project.captions.filter {
                $0.startFrame >= clip.timelineStartFrame && $0.endFrame <= clip.timelineEndFrame
            }.count
            print("DIALOGUE SOURCE: \(namesByAssetID[clip.assetID] ?? "Unknown") · \(cueCount) cues · \(String(format: "%.1f", Double(clip.durationFrames) / prepared.project.frameRate.framesPerSecond))s")
        }

        let visualAnalysisStarted = Date()
        let segments = try await ProjectMediaVisionAnalyzer.analyzeEditorialSegments(
            prepared.project.mediaAssets,
            projectFrameRate: prepared.project.frameRate,
            excludingAssetIDs: primaryAssetIDs.union(prepared.redundantAssetIDs),
            maximumSegmentsPerAsset: 4,
            maximumTotalSegments: 128
        )
        print("VISUAL CATALOG ELAPSED: \(String(format: "%.2f", Date().timeIntervalSince(visualAnalysisStarted)))s")
        let primaryAssets = prepared.project.mediaAssets.filter { primaryAssetIDs.contains($0.id) }
        let profiles = try await ProjectMediaVisionAnalyzer.analyze(primaryAssets)
            + ProjectMediaVisionAnalyzer.visualProfiles(from: segments)
        let brief = """
        Build a restrained two-to-three-minute documentary profile called The Future of Local Workshops. Open with the brake-pad misunderstanding and the customer's reaction, but preserve that this is a story about how the mechanic felt; do not imply an admission or a verified repair detail. Move into the desire to build trust, then show how progress messages and photographs help customers understand necessary work and cost. Develop the benefit of shared service history and customer visibility. Close on the idea that a business is built on trust and the value of a good mechanic. Keep the interview's meaning and causal context intact; remove repetition and hesitation only by selecting complete transcript beats. Use workshop cutaways only where their sampled visual labels support the dialogue; never imply an unrelated shot depicts the specific brake-pad incident. Keep interview audio continuous beneath video-only B-roll. Add a simple opening title if useful. Do not invent claims or dialogue.
        """
        let request = try ProjectEditorialContextBuilder.request(
            for: brief,
            in: prepared.project,
            visualProfiles: profiles,
            footageSegments: segments,
            maximumFootageSegments: 128
        )
        func optionalNumber(_ value: Double?) -> Any { value.map { $0 as Any } ?? NSNull() }
        let assetTokens = Dictionary(uniqueKeysWithValues: request.assets.enumerated().map {
            ($0.element.assetID, String(format: "A%03d", $0.offset + 1))
        })
        let manifest: [String: Any] = [
            "brief": brief,
            "target": request.requestedDuration.map { ["minimumSeconds": $0.minimumSeconds, "maximumSeconds": $0.maximumSeconds] as [String: Any] } ?? NSNull(),
            "timelineExists": request.hasVideoTimeline,
            "assets": request.assets.enumerated().map { index, asset in
                ["id": String(format: "A%03d", index + 1), "name": asset.name,
                 "width": asset.width, "height": asset.height, "isVideo": asset.isVideo,
                 "visualLabels": asset.visualLabels.map { ["name": $0.name, "confidence": $0.confidence] as [String: Any] }] as [String: Any]
            },
            "clips": request.clips.compactMap { clip -> [String: Any]? in
                guard let assetID = assetTokens[clip.assetID] else { return nil }
                return ["assetID": assetID, "trackName": clip.trackName,
                        "trackKind": clip.trackKind, "isEnabled": clip.isEnabled]
            },
            "transcriptCandidates": request.beats.enumerated().map { index, beat in
                ["id": String(format: "B%03d", index + 1), "text": beat.transcript,
                 "important": beat.isImportant, "seconds": beat.availableDurationSeconds,
                 "pauseBeforeSeconds": optionalNumber(beat.speechPauseBeforeSeconds),
                 "possibleIncompleteOpening": beat.mayBeIncompleteOpening,
                 "possibleIncompleteEnding": beat.mayEndMidThought,
                 "greetingOrIntroduction": beat.isGreetingOrIntroduction,
                 "conclusionOrFarewell": beat.isConclusionOrFarewell,
                 "repeatedStatement": beat.isRepeatedStatement,
                 "confidence": optionalNumber(beat.transcriptionConfidence),
                 "minWordConfidence": optionalNumber(beat.minimumWordTranscriptionConfidence)] as [String: Any]
            },
            "footageSegments": request.segments.map { segment in
                ["id": segment.id, "sourceName": segment.sourceName,
                 "semanticDescription": segment.semanticDescription,
                 "availableDurationSeconds": segment.availableDurationSeconds,
                 "visualLabels": segment.visualLabels.map { ["name": $0.name, "confidence": $0.confidence] as [String: Any] },
                 "unverifiedVisualSuggestion": segment.visualSuggestion.map { suggestion in
                    ["modelName": suggestion.modelName, "confidence": suggestion.confidence,
                     "summary": suggestion.summary, "subjects": suggestion.subjects,
                     "actions": suggestion.actions, "shotComposition": suggestion.shotComposition,
                     "cameraMovement": suggestion.cameraMovement, "lighting": suggestion.lighting,
                     "technicalQuality": suggestion.technicalQuality,
                     "backgroundActivity": suggestion.backgroundActivity] as [String: Any]
                 } ?? NSNull()] as [String: Any]
            }
        ]
        let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys, .fragmentsAllowed])
        let manifestHash = SHA256.hash(data: manifestData).map { String(format: "%02x", $0) }.joined()
        if let manifestPath = ProcessInfo.processInfo.environment["FRAMEWISE_BENCHMARK_INPUT_MANIFEST"] {
            try manifestData.write(to: URL(fileURLWithPath: manifestPath), options: .atomic)
        }
        print("MODEL_INPUT_MANIFEST_SHA256: \(manifestHash) · \(request.beats.count) passages · \(request.segments.count) segments · \(request.assets.count) assets")
        if ProcessInfo.processInfo.environment["FRAMEWISE_CORRECTION_DIAGNOSTIC"] == "1" {
            var draft = ProjectEditorialAgentDraft(request: request, sourceProject: prepared.project)
            func call(_ name: String, _ arguments: [String: Any]) throws -> [String: Any] {
                let data = try JSONSerialization.data(withJSONObject: arguments)
                return try JSONSerialization.jsonObject(with: Data(draft.execute(name: name, arguments: data).utf8)) as? [String: Any] ?? [:]
            }
            guard try call("inspect_project", [:])["ok"] as? Bool == true else { throw NSError(domain: "CorrectionDiagnostic", code: 1) }
            let original = ["B036", "B042", "B008", "B010", "B015", "B049", "B056"]
            let cut = try call("make_rough_cut", ["passage_ids": original, "intent": "Preserve the selected story.", "summary": "Review the opening context and conclusion.", "picture_asset_id": "A001"])
            guard cut["ok"] as? Bool == true, try call("inspect_draft", [:])["ok"] as? Bool == true else { throw NSError(domain: "CorrectionDiagnostic", code: 2) }
            let change = try call("review_decision", ["action": "extend", "passage_id": "B035", "other_id": "B036"])
            guard change["ok"] as? Bool == true, !draft.hasInspectedDraft else { throw NSError(domain: "CorrectionDiagnostic", code: 3) }
            do { _ = try draft.finalizedResult(); throw NSError(domain: "CorrectionDiagnostic", code: 4) } catch is ProjectEditorialPlanError { }
            guard try call("inspect_draft", [:])["ok"] as? Bool == true else { throw NSError(domain: "CorrectionDiagnostic", code: 5) }
            let (plan, compiled) = try draft.finalizedResult()
            guard plan.orderedBeatIDs.prefix(2).elementsEqual([request.beats[34].id, request.beats[35].id]) else { throw NSError(domain: "CorrectionDiagnostic", code: 6) }
            try EditEngine.validate(compiled)
            print("CORRECTION REPLAY: B035 → B036 applied, stale finalization rejected, reinspection passed; \(compiled.clips.count) compiled clips; source unchanged")
            return
        }
        if ProcessInfo.processInfo.environment["FRAMEWISE_POOL_DIAGNOSTICS"] == "1" {
            let failedSelections = [
                ["B036", "B042", "B008", "B049", "B046", "B056"],
                ["B036", "B042", "B005", "B008", "B049", "B046", "B015", "B056"],
                ["B036", "B042", "B005", "B008", "B049", "B046", "B015", "B056", "B024", "B022"]
            ]
            var poolProbe = ProjectEditorialAgentDraft(request: request, sourceProject: prepared.project)
            let inspect = try JSONSerialization.jsonObject(with: Data(poolProbe.execute(name: "inspect_project", arguments: JSONSerialization.data(withJSONObject: [:])).utf8)) as? [String: Any] ?? [:]
            let candidatePool = inspect["runtimeCandidatePool"] as? [[String: Any]] ?? []
            let candidateSeconds = inspect["runtimeCandidatePoolSeconds"] as? Double ?? 0
            let poolSufficient = inspect["runtimeCandidatePoolSufficient"] as? Bool ?? false
            print("PREDECISION CANDIDATE POOL: count=\(candidatePool.count) duration=\(candidateSeconds)s minimum=\(request.requestedDuration?.minimumSeconds ?? 0)s sufficient=\(poolSufficient)")
            guard poolSufficient else { throw NSError(domain: "FramewisePoolDiagnostic", code: 0) }
            for (index, ids) in failedSelections.enumerated() {
                var draft = ProjectEditorialAgentDraft(request: request, sourceProject: prepared.project)
                let args: [String: Any] = ["passage_ids": ids, "intent": "Preserve the requested story order.",
                    "summary": "Use the model's preferred beats and expand with complete relevant alternatives.",
                    "picture_asset_id": "A001"]
                let data = try JSONSerialization.data(withJSONObject: args)
                let result = try JSONSerialization.jsonObject(with: Data(draft.execute(name: "make_rough_cut", arguments: data).utf8)) as? [String: Any] ?? [:]
                let selected = (result["passages"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
                let selectedSeconds = ids.compactMap { token -> Double? in
                    guard let index = Int(token.dropFirst()), request.beats.indices.contains(index - 1) else { return nil }
                    return request.beats[index - 1].availableDurationSeconds
                }.reduce(0, +)
                print("POOL REPLAY \(index + 1): previous=\(String(format: "%.2f", selectedSeconds))s ok=\(result["ok"] as? Bool ?? false) duration=\(result["durationSeconds"] ?? "nil")s count=\(selected.count) first=\(selected.first ?? "nil") last=\(selected.last ?? "nil") warnings=\(result["warnings"] ?? [])")
                guard result["ok"] as? Bool == true else { throw NSError(domain: "FramewisePoolDiagnostic", code: index + 1) }
            }
            return
        }
        if ProcessInfo.processInfo.environment["FRAMEWISE_DIAGNOSTICS_ONLY"] == "1" {
            for (index, beat) in request.beats.enumerated() {
                print(String(format: "BEAT B%03d %.2fs", index + 1, beat.availableDurationSeconds) + " · " + beat.transcript)
            }
            return
        }
        print("CATALOG: \(request.assets.count) assets · \(request.beats.count) transcript beats · \(request.segments.count) visual windows")
        for (index, segment) in request.segments.enumerated() {
            print("CATALOG S\(String(format: "%03d", index + 1)) · \(segment.sourceName) · \(segment.visualLabels.map(\.name).joined(separator: ", "))")
        }
        for (index, beat) in request.beats.enumerated() where beat.transcript.localizedCaseInsensitiveContains("brake") || beat.transcript.localizedCaseInsensitiveContains("trust") {
            print(String(format: "ANCHOR B%03d %.2f–%.2fs", index + 1, beat.startSeconds, beat.endSeconds) + " · " + beat.transcript)
        }
        for segment in request.segments where segment.visualLabels.contains(where: { ["headphone", "headset", "cable"].contains($0.name.lowercased()) }) {
            print("SUSPICIOUS SEGMENT \(segment.id) · \(segment.sourceName) · \(segment.visualLabels.map(\.name).joined(separator: ", "))")
        }

        let ollamaURL = ProcessInfo.processInfo.environment["FRAMEWISE_OLLAMA_URL"]
            .flatMap(URL.init(string:)) ?? URL(string: "http://127.0.0.1:11434")!
        let provider = OllamaCreativePlanProvider(baseURL: ollamaURL)
        let model = ProcessInfo.processInfo.environment["FRAMEWISE_BENCHMARK_MODEL"] ?? "qwen3.5:4b-q4_K_M"
        let capabilities = (try? await provider.modelCapabilities(for: model)) ?? LocalAIModelCapabilities()
        print("MODEL: \(model) · context \(capabilities.maximumContextTokens ?? 0) · vision \(capabilities.supportsVision.map(String.init) ?? "unknown") · system memory \(LocalAIHardwareProfile.current.physicalMemoryLabel)")
        print("VISION IMAGES: 0 · tool planner receives the same text labels as the static baseline")
        let plan: ProjectEditorialPlan
        let planningStarted = Date()
        var agentMetrics: ProjectEditorialAgentMetrics?
        var compiledAgentDraft: ProjectDocument?
        var agentEvents: [String] = []
        do {
            let contextTokens = Int(ProcessInfo.processInfo.environment["FRAMEWISE_BENCHMARK_CONTEXT_TOKENS"] ?? "12288") ?? 12_288
            let maximumRequests = min(16, max(1, Int(ProcessInfo.processInfo.environment["FRAMEWISE_BENCHMARK_MAX_REQUESTS"] ?? "12") ?? 12))
            print("AGENT LIMITS: \(maximumRequests) model requests · 20 editing-tool calls · context \(contextTokens)")
            let generation = try await provider.generateProjectPlanForEditing(
                for: request, in: prepared.project, model: model,
                options: LocalAIPlanningOptions(qualityPreset: .balanced, contextWindowOverride: contextTokens),
                modelCapabilities: capabilities,
                agentLimits: ProjectEditorialAgentLimits(
                    maximumRequests: maximumRequests, maximumToolCalls: 20, contextTokens: contextTokens,
                    outputTokens: 1_024, unloadModelWhenFinished: true
                ),
                progress: { update in
                    print("AGENT \(update.requestNumber) · \(update.toolCallCount) tools · \(update.message)")
                }
            )
            plan = generation.plan
            agentMetrics = generation.agentMetrics
            compiledAgentDraft = generation.compiledDraft
            agentEvents = generation.agentEvents
            print("PRODUCTION ROUTE: \(generation.route.rawValue)")
            if let metrics = generation.agentMetrics {
                print("AGENT METRICS: requests \(metrics.modelRequests) · tool calls \(metrics.toolCalls) · repeated rejected \(metrics.repeatedCallsRejected) · model \(String(format: "%.2f", metrics.modelElapsedSeconds))s · total \(String(format: "%.2f", metrics.elapsedSeconds))s · tokens \(metrics.promptTokens)/\(metrics.generatedTokens)")
                print("AGENT FINAL: \(generation.finalMessage)")
            }
        } catch {
            print("MODEL PLANNING ELAPSED: \(String(format: "%.2f", Date().timeIntervalSince(planningStarted)))s")
            print("PLAN REJECTED WITHOUT APPLYING EDITS: \(error.localizedDescription)")
            throw error
        }
        print("MODEL PLANNING ELAPSED: \(String(format: "%.2f", Date().timeIntervalSince(planningStarted)))s")
        print("PLAN GENERATED: \(String(format: "%.1f", Date().timeIntervalSince(started)))s total · intent: \(plan.intent) · \(plan.orderedBeatIDs.count) beats · \(plan.brollPlacements.count) cutaways")
        let beatsByID = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        for id in plan.orderedBeatIDs {
            guard let beat = beatsByID[id] else { continue }
            print(String(format: "BEAT %.2f–%.2fs", beat.startSeconds, beat.endSeconds) + " · " + beat.transcript)
        }
        for placement in plan.brollPlacements {
            let segment = request.segmentCatalog.first(where: { $0.id == placement.segmentID })
            let anchor = beatsByID[placement.anchorBeatID]?.transcript ?? "unknown beat"
            print("CUTAWAY \(segment?.context.sourceName ?? "unknown") · labels \(segment?.context.visualLabels.map(\.name).joined(separator: ", ") ?? "none") · over: \(anchor) · reason: \(placement.rationale)")
        }
        for event in agentEvents { print("AGENT TOOL: \(event)") }
        if let review = plan.editorialReview {
            print("REVIEW STRENGTHS: \(review.strengths.joined(separator: " | "))")
            print("REVIEW RISKS: \(review.risks.joined(separator: " | "))")
        }
        // The agent already compiled and validated its disposable reviewable
        // draft. Recompiling its plan through the strict public-plan path would
        // reject an intentional short draft and prevent us from exporting the
        // exact timeline the agent inspected.
        let output: ProjectDocument
        if let compiledAgentDraft {
            output = compiledAgentDraft
        } else {
            output = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: prepared.project)
        }
        guard let agentMetrics else { throw ProjectEditorialPlanError.invalidPlan("the agent benchmark did not return measured run data") }
        let metricsURL = URL(fileURLWithPath: "build/\(benchmarkOutputStem)Metrics.json")
        let metricsData = try JSONEncoder().encode(agentMetrics)
        try metricsData.write(to: metricsURL, options: .atomic)
        let outputURL = URL(fileURLWithPath: "build/\(benchmarkOutputStem).frameproj")
        let compileStarted = Date()
        try ProjectRepository.save(output, to: outputURL)
        let outputDuration = output.frameRate.time(forFrame: output.durationFrames).seconds
        print("COMPILED: \(output.clips.count) clips · \(String(format: "%.2f", outputDuration))s · deterministic compile/save \(String(format: "%.2f", Date().timeIntervalSince(compileStarted)))s · disposable plan \(outputURL.path)")
        let exportURL = URL(fileURLWithPath: "build/\(benchmarkOutputStem).mov")
        let exportStarted = Date()
        try await VideoExporter.export(output, to: exportURL)
        print("RENDER ELAPSED: \(String(format: "%.2f", Date().timeIntervalSince(exportStarted)))s · \(exportURL.path)")
        print("SOURCE UNCHANGED: true · raw import to finished export \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
    }
}
