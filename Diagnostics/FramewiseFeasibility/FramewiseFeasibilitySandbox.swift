import Foundation
import Darwin
import AVFoundation
import FramewiseCore

@main
struct FramewiseFeasibilitySandbox {
    static let brief = """
    Create a concise documentary profile about the future of local workshops. Open with the brake-pad misunderstanding and the customer's reaction, preserving that this is the mechanic's account of how he felt; do not imply a verified repair detail. Explain the motivation to build trust, show how progress messages and photographs help customers understand work, and close on trust and the value of a good mechanic. Preserve complete spoken thoughts, avoid invented dialogue, and prioritize coherent storytelling over runtime. Use contextual or illustrative workshop footage only where it supports the edit without implying it depicts the specific brake-pad incident.
    """

    static let selectedBeatTokens: Set<String> = ["B008", "B010", "B015", "B035", "B036", "B042", "B045", "B056"]
    static let selectedSegmentTokens: Set<String> = ["S008", "S021"]

    static func main() async throws {
        setbuf(stdout, nil)
        let arguments = Array(CommandLine.arguments.dropFirst())
        let renderPlanPath = arguments.first == "--render" ? arguments.dropFirst().first : nil
        let inputPath = (arguments.first == "--render" ? arguments.dropFirst(2).first : arguments.first)
            ?? "build/FramewiseWorkrooReviewCorrectionGemma12B.frameproj"
        let original = try ProjectRepository.load(from: URL(fileURLWithPath: inputPath))
        var raw = original
        raw.clips.removeAll()
        raw.captions.removeAll()
        raw.titles = []
        raw.markers = []

        let speech = OnDeviceSpeechTranscriptionService()
        guard let language = await speech.supportedLanguages().first(where: {
            $0.isInstalled && $0.identifier.lowercased().hasPrefix("en-")
        }) else {
            throw NSError(domain: "FramewiseFeasibility", code: 1, userInfo: [NSLocalizedDescriptionKey: "No installed English on-device transcription language is available."])
        }
        let preparation = try await ProjectEditorialMediaPreparer().prepare(raw, localeIdentifier: language.identifier) { _ in }
        let videoTrackID = preparation.project.tracks.first(where: { $0.kind == .video })?.id
        let primaryAssetIDs = Set(preparation.project.clips.compactMap { clip -> UUID? in
            clip.trackID == videoTrackID ? clip.assetID : nil
        })
        let segments = try await ProjectMediaVisionAnalyzer.analyzeEditorialSegments(
            preparation.project.mediaAssets,
            projectFrameRate: preparation.project.frameRate,
            excludingAssetIDs: primaryAssetIDs.union(preparation.redundantAssetIDs),
            maximumSegmentsPerAsset: 4,
            maximumTotalSegments: 128
        )
        let primaryAssets = preparation.project.mediaAssets.filter { primaryAssetIDs.contains($0.id) }
        let profiles = try await ProjectMediaVisionAnalyzer.analyze(primaryAssets)
            + ProjectMediaVisionAnalyzer.visualProfiles(from: segments)
        var request = try ProjectEditorialContextBuilder.request(
            for: brief,
            in: preparation.project,
            visualProfiles: profiles,
            footageSegments: segments,
            maximumFootageSegments: 128
        )
        // This diagnostic asks for an editorially coherent short cut, so the
        // documentary's normal two-to-three-minute target is intentionally not
        // imposed on the small evidence sample.
        request.requestedDuration = nil

        if let renderPlanPath {
            try await renderPlan(from: URL(fileURLWithPath: renderPlanPath), request: request, project: preparation.project)
            return
        }

        let indexedBeats = request.beats.enumerated().map { index, beat in
            let token = String(format: "B%03d", index + 1)
            return (token, beat, [
                "id": token,
                "sourceStartSeconds": beat.startSeconds,
                "sourceEndSeconds": beat.endSeconds,
                "availableSeconds": beat.availableDurationSeconds,
                "text": beat.transcript,
                "transcriptConfidence": beat.transcriptionConfidence.map { $0 as Any } ?? NSNull(),
                "minimumWordConfidence": beat.minimumWordTranscriptionConfidence.map { $0 as Any } ?? NSNull(),
                "possibleIncompleteOpening": beat.mayBeIncompleteOpening,
                "possibleIncompleteEnding": beat.mayEndMidThought
            ] as [String: Any])
        }
        let beats = indexedBeats.compactMap { selectedBeatTokens.contains($0.0) ? $0.2 : nil }
        let contextIDs = Set(selectedBeatTokens.flatMap { token -> [String] in
            guard let index = indexedBeats.firstIndex(where: { $0.0 == token }) else { return [] }
            return [index > 0 ? indexedBeats[index - 1].0 : nil,
                    index + 1 < indexedBeats.count ? indexedBeats[index + 1].0 : nil].compactMap { $0 }
        })
        let neighboringContext = indexedBeats.compactMap { token, _, record in
            contextIDs.contains(token) ? record : nil
        }
        var footage: [[String: Any]] = []
        for (index, segment) in request.segmentCatalog.enumerated() {
            let token = String(format: "S%03d", index + 1)
            guard selectedSegmentTokens.contains(token) else { continue }
            footage.append([
                "id": token,
                "source": segment.context.sourceName,
                "sourceStartSeconds": request.frameRate.time(forFrame: segment.sourceStartFrame).seconds,
                "availableSeconds": request.frameRate.time(forFrame: segment.durationFrames).seconds,
                "automaticDescription": segment.context.semanticDescription,
                "automaticLabels": segment.context.visualLabels.map { ["label": $0.name, "confidence": $0.confidence] as [String: Any] }
            ])
        }
        let frameObservations: [[String: String]] = [
            [
                "segmentID": "S008",
                "sourceName": "C0037.MP4",
                "basis": "Direct inspection of one representative rendered still; not a full-clip review.",
                "description": "Tight view of a desktop monitor showing a browser or web application page. The interface text is too blurred to read. No vehicle repair is visible in this still."
            ],
            [
                "segmentID": "S021",
                "sourceName": "C0041.MP4",
                "basis": "Direct inspection of one representative rendered still; not a full-clip review.",
                "description": "Over-the-shoulder view of a seated person looking at a smartphone at a desk, with a keyboard, calculator and two monitors. Screen contents are not legible. No brake-pad repair is visible in this still."
            ]
        ]

        let bundle: [String: Any] = [
            "creativeBrief": brief,
            "durationObjective": "Prioritize quality over exact runtime; the supplied passages support only a short diagnostic cut.",
            "transcriptSource": "Cached Apple Speech on-device transcript; not manually verified against source audio.",
            "passages": beats,
            "neighboringTranscriptContext": neighboringContext,
            "footage": footage,
            "manuallyInspectedFrameObservations": frameObservations,
            "sourceProject": original.name,
            "cachedTranscriptSources": preparation.cacheHits,
            "transcribedSources": preparation.transcribedSources,
            "visualAnalysisReused": true
        ]
        let outputURL = URL(fileURLWithPath: "Diagnostics/FramewiseFeasibility/evidence.json")
        let data = try JSONSerialization.data(withJSONObject: bundle, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: outputURL, options: .atomic)
        print("EVIDENCE \(outputURL.path)")
        print("cached_transcripts=\(preparation.cacheHits) newly_transcribed=\(preparation.transcribedSources) cues=\(preparation.transcriptCueCount)")
        print("selected_passages=\(beats.count) selected_visual_segments=\(footage.count)")
        for beat in beats {
            print("\(beat["id"]!) \(String(format: "%.2f–%.2f", beat["sourceStartSeconds"] as! Double, beat["sourceEndSeconds"] as! Double))s · \(beat["text"]!)")
        }
        for segment in footage {
            print("\(segment["id"]!) \(segment["source"]!) · \(segment["automaticDescription"]!)")
        }
    }

    static func renderPlan(from url: URL, request: ProjectEditorialRequest, project: ProjectDocument) async throws {
        let data = try Data(contentsOf: url)
        guard let planData = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let model = planData["model"] as? String,
              let intent = planData["intent"] as? String,
              let summary = planData["summary"] as? String,
              let selectedTokens = planData["orderedPassageIDs"] as? [String], !selectedTokens.isEmpty else {
            throw NSError(domain: "FramewiseFeasibility", code: 2, userInfo: [NSLocalizedDescriptionKey: "The decision file is missing its required structured plan fields."])
        }
        let beatIDs = Dictionary(uniqueKeysWithValues: request.beats.enumerated().map {
            (String(format: "B%03d", $0.offset + 1), $0.element.id)
        })
        let selectedBeats = try selectedTokens.map { token -> UUID in
            guard let id = beatIDs[token] else {
                throw NSError(domain: "FramewiseFeasibility", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unknown transcript passage \(token)."])
            }
            return id
        }
        let segmentIDs = Dictionary(uniqueKeysWithValues: request.segmentCatalog.enumerated().map {
            (String(format: "S%03d", $0.offset + 1), $0.element.id)
        })
        let broll = try (planData["cutaways"] as? [[String: Any]] ?? []).map { item -> ProjectBrollPlacement in
            guard let segmentToken = item["segmentID"] as? String,
                  let segmentID = segmentIDs[segmentToken],
                  let passageToken = item["overPassageID"] as? String,
                  let passageID = beatIDs[passageToken],
                  selectedTokens.contains(passageToken),
                  let rationale = item["rationale"] as? String, !rationale.isEmpty else {
                throw NSError(domain: "FramewiseFeasibility", code: 4, userInfo: [NSLocalizedDescriptionKey: "A cutaway references an unavailable or unselected ID."])
            }
            return ProjectBrollPlacement(segmentID: segmentID, anchorBeatID: passageID, rationale: rationale)
        }
        let projectHasVideoTimeline = project.clips.contains { clip in
            project.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
        }
        let plan = ProjectEditorialPlan(
            intent: intent,
            summary: summary,
            primaryAssetID: projectHasVideoTimeline ? nil : request.primaryVideoAssetIDs.first,
            orderedBeatIDs: selectedBeats,
            brollPlacements: broll,
            openingTitleText: planData["openingTitleText"] as? String
        )
        let compiled = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: project)
        try EditEngine.validate(compiled)
        let beatByToken = Dictionary(uniqueKeysWithValues: request.beats.enumerated().map {
            (String(format: "B%03d", $0.offset + 1), $0.element)
        })
        let inspectedDraft: [String: Any] = [
            "model": model,
            "intent": intent,
            "summary": summary,
            "orderedPassageIDs": selectedTokens,
            "durationSeconds": Double(compiled.durationFrames) / compiled.frameRate.framesPerSecond,
            "passages": selectedTokens.compactMap { token -> [String: Any]? in
                guard let beat = beatByToken[token] else { return nil }
                return ["id": token, "text": beat.transcript,
                        "availableSeconds": beat.availableDurationSeconds,
                        "possibleIncompleteOpening": beat.mayBeIncompleteOpening,
                        "possibleIncompleteEnding": beat.mayEndMidThought]
            },
            "cutaways": (planData["cutaways"] as? [[String: Any]] ?? []).map { item in
                ["segmentID": item["segmentID"] ?? "", "overPassageID": item["overPassageID"] ?? "",
                 "rationale": item["rationale"] ?? ""]
            },
            "captions": compiled.captions.count,
            "compilerValidation": "passed"
        ]
        let draftURL = URL(fileURLWithPath: "build/FramewiseFeasibility_\(slugForFile(model)).draft.json")
        let draftData = try JSONSerialization.data(withJSONObject: inspectedDraft, options: [.prettyPrinted, .sortedKeys])
        try draftData.write(to: draftURL, options: .atomic)
        let slug = model.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "-", options: .regularExpression)
        let stem = "build/FramewiseFeasibility_\(slug)"
        try ProjectRepository.save(compiled, to: URL(fileURLWithPath: stem + ".frameproj"))

        let composition = try await VideoExporter.makePreviewComposition(compiled, includeCoreAnimationOverlays: true)
        guard let session = AVAssetExportSession(asset: composition.asset, presetName: AVAssetExportPreset1280x720) else {
            throw NSError(domain: "FramewiseFeasibility", code: 5, userInfo: [NSLocalizedDescriptionKey: "A 720p diagnostic export session could not be created."])
        }
        session.videoComposition = composition.videoComposition
        session.audioMix = composition.audioMix
        try await session.export(to: URL(fileURLWithPath: stem + ".mov"), as: .mov)
        let captions = SRTParser.encode(SRTParser.clipped(compiled.captions, to: compiled.durationFrames), frameRate: compiled.frameRate)
        try captions.write(to: URL(fileURLWithPath: stem + ".srt"), atomically: true, encoding: .utf8)
        print("RENDER model=\(model) passages=\(selectedTokens.joined(separator: ",")) cutaways=\(broll.count) duration=\(Double(compiled.durationFrames) / compiled.frameRate.framesPerSecond)s")
        print("INSPECT \(draftURL.path)")
        print("OUTPUT \(stem).mov")
    }

    static func slugForFile(_ model: String) -> String {
        model.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "-", options: .regularExpression)
    }
}
