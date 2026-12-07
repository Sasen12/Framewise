import Foundation
import Testing
@testable import FramewiseCore

@Suite("Project Editorial Agent", .serialized)
struct ProjectEditorialAgentTests {
    @Test
    func cutawaysDefaultOffAndApplyUsesOnlyTheExactConfirmedPreview() throws {
        let beat = UUID()
        let offered = ProjectEditorialPlan(
            intent: "Short cut", summary: "Draft", primaryAssetID: nil, orderedBeatIDs: [beat],
            brollPlacements: [
                .init(segmentID: "phone", anchorBeatID: beat, rationale: "Potential shot."),
                .init(segmentID: "desk", anchorBeatID: beat, rationale: "Unverified shot.")
            ],
            editorialReview: .init(risks: ["Check both shots."])
        )
        var review = ProjectEditorialCutawayReview()
        #expect(review.canApply)
        #expect(review.applyPlan(from: offered)?.brollPlacements.isEmpty == true)
        #expect(review.previewPlan(from: offered).editorialReview == nil)
        review.setIncluded("invented", true, in: offered)
        #expect(review.selected.isEmpty)

        review.setIncluded("phone", true, in: offered)
        #expect(review.previewPlan(from: offered).brollPlacements.map(\.id) == ["phone"])
        #expect(review.applyPlan(from: offered) == nil)
        let wrongChoice = review.approvePreview(selection: ["desk"])
        let approvedChoice = review.approvePreview(selection: ["phone"])
        #expect(!wrongChoice)
        #expect(approvedChoice)
        #expect(review.applyPlan(from: offered) == review.previewPlan(from: offered))

        review.setIncluded("desk", true, in: offered)
        #expect(review.applyPlan(from: offered) == nil)
        let oldChoice = review.approvePreview(selection: ["phone"])
        #expect(!oldChoice)
        review.setIncluded("desk", false, in: offered)
        #expect(review.applyPlan(from: offered) == nil)
        review.setIncluded("phone", false, in: offered)
        #expect(review.applyPlan(from: offered)?.brollPlacements.isEmpty == true)
        #expect(offered.brollPlacements.count == 2)
    }

    @Test
    func productionReviewAppliesOpeningCorrectionAndRequiresReinspection() async throws {
        var fixture = makeFixture()
        fixture.project.captions[1].text = "So replacing the part"
        // Keep the following complete passage separate. Otherwise sentence-aware
        // grouping correctly joins it to this unfinished fragment, leaving the
        // scripted B003 selection unavailable before the opening-review stage.
        fixture.project.captions[2].startFrame = 150
        fixture.project.captions[2].endFrame = 175
        let request = try ProjectEditorialContextBuilder.request(for: "Tell the supplied story.", in: fixture.project)
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B002", "B003"], "intent": "Tell the story.",
                "summary": "Two selected thoughts.", "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(content: #"{"category":"objective_incomplete","action":"prepend","target_id":"B002","candidate_id":"B001","reason":"The first selected thought starts mid-sentence; the preceding passage supplies relevant context."}"#),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(tool: "review_decision", arguments: ["action": "retain"]),
            try chatResponse(content: "The changed draft is ready for review.")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        let result: ProjectEditorialGenerationResult
        do {
            result = try await provider.generateProjectPlanForEditing(
                for: request, in: fixture.project, model: "local-test",
                modelCapabilities: LocalAIModelCapabilities(supportsTools: true),
                agentLimits: ProjectEditorialAgentLimits(maximumRequests: 8, maximumToolCalls: 8, contextTokens: 4096, outputTokens: 384, unloadModelWhenFinished: false)
            )
        } catch {
            print("Focused opening test responses: \(AgentURLProtocol.capturedResponseSummaries())")
            throw error
        }
        #expect(result.plan.orderedBeatIDs == request.beats.map(\.id))
        #expect(result.compiledDraft.clips.count == 6)
        #expect(try EditEngine.validate(result.compiledDraft) == ())
        #expect(fixture.project.clips.isEmpty)
        #expect(result.agentMetrics?.modelRequests == 7)
        #expect(result.agentEvents.contains { $0.contains("focused_opening_review: category=objective_incomplete action=prepend target=B002 candidate=B001") })
    }
    @Test
    func reviewCorrectionAppliesBeforeOpeningAndRejectsInvalidDestination() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        _ = draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B002", "B003"], "intent": "A short story.",
            "summary": "Two supplied thoughts.", "picture_asset_id": "A001"
        ]))
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        #expect(throws: ProjectEditorialPlanError.self) {
            try draft.applyReviewCorrection(action: "extend", passageID: "B001", otherID: "B999")
        }
        #expect(try draft.applyReviewCorrection(action: "retain") == false)
        #expect(try draft.applyReviewCorrection(action: "extend", passageID: "B001", otherID: "B002"))
        #expect(throws: ProjectEditorialPlanError.self) { try draft.finalizedResult() }
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        let (plan, compiled) = try draft.finalizedResult()
        #expect(plan.orderedBeatIDs == request.beats.map(\.id))
        #expect(compiled.clips.count == 6)
        #expect(try EditEngine.validate(compiled) == ())
    }
    @Test
    func toolsCompileAReversibleRuntimeValidDraftAndSupportTargetedChanges() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a short story about outdoor work.", in: fixture.project,
            footageSegments: [fixture.brollSegment]
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 3)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)

        let info = try object(draft.execute(name: "inspect_project", arguments: json([:])))
        #expect(info["completePassageCount"] as? Int == 3)
        #expect(info["timelineExists"] as? Bool == false)

        let matches = try object(draft.execute(name: "search_passages", arguments: json(["query": "second outdoor", "limit": 4])))
        let searchResults = try #require(matches["results"] as? [[String: Any]])
        #expect(searchResults.first?["id"] as? String == "B002")
        #expect(searchResults.first?["text"] as? String == "Second thought about outdoor work.")

        let unavailable = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B099"], "intent": "Tell a true story.", "summary": "A short interview story.", "picture_asset_id": "A001"
        ])))
        #expect(unavailable["ok"] as? Bool == false)
        #expect(draft.hasDraft == false)

        let made = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Build a short story from complete interview moments.",
            "summary": "Three supplied thoughts establish, develop, and resolve the topic.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        #expect(made["durationSeconds"] as? Double == 3)
        #expect(made["compiledClipCount"] as? Int == 6)
        #expect(fixture.project.clips.isEmpty)

        let cutaway = try object(draft.execute(name: "add_cutaway", arguments: json([
            "segment_id": "S001", "passage_id": "B001", "rationale": "The sampled frame supports the outdoor-work line."
        ])))
        #expect(cutaway["ok"] as? Bool == true)
        #expect(cutaway["relevanceCategory"] as? String == "direct")
        #expect(cutaway["cutaways"] as? [[String: String]] == [["segment": "S001", "over": "B001", "relevance": "direct", "reason": "The sampled frame supports the outdoor-work line."]])

        let revised = try object(draft.execute(name: "revise_rough_cut", arguments: json([
            "action": "move", "passage_id": "B003", "other_id": "B002"
        ])))
        #expect(revised["ok"] as? Bool == true)
        let reviewed = try object(draft.execute(name: "inspect_draft", arguments: json([:])))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        #expect(reviewed["ok"] as? Bool == true)
        let (plan, compiled) = try draft.finalizedResult()
        #expect(plan.orderedBeatIDs == [request.beats[0].id, request.beats[2].id, request.beats[1].id])
        #expect(plan.brollPlacements.count == 1)
        #expect(compiled.clips.count == 7)
        #expect(try EditEngine.validate(compiled) == ())
        #expect(fixture.project.clips.isEmpty)
    }

    @Test
    func rejectsUnsupportedCutawayWithoutChangingDraft() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the story.", in: fixture.project,
            footageSegments: [fixture.computerSegment]
        )
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let made = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Use the interview.", "summary": "Use the complete supplied interview thoughts.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        let result = try object(draft.execute(name: "add_cutaway", arguments: json([
            "segment_id": "S001", "passage_id": "B001", "rationale": "A computer shot for an outdoor-work line."
        ])))
        #expect(result["ok"] as? Bool == false)
        #expect(result["draftChanged"] as? Bool == false)
        let review = try object(draft.execute(name: "inspect_draft", arguments: json([:])))
        #expect((review["cutaways"] as? [Any])?.isEmpty == true)
    }

    @Test
    func passageSearchMarksConnectiveGerundAndSuppliesItsAdjacentSetup() throws {
        let fixture = makeFixture()
        var project = fixture.project
        project.captions[0].text = "A customer brought a vehicle in for a brake test."
        project.captions[1].text = "So replacing the brake pad made her angry about it."
        project.captions[2].text = "Trust matters to this customer."
        let request = try ProjectEditorialContextBuilder.request(for: "Tell the supplied automotive story.", in: project)
        #expect(request.beats.count == 3)
        #expect(request.beats[1].mayBeIncompleteOpening)

        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: project)
        let search = try object(draft.execute(name: "search_passages", arguments: json([
            "query": "brake pad angry", "limit": 8
        ])))
        let results = try #require(search["results"] as? [[String: Any]])
        let continuation = try #require(results.first(where: { $0["id"] as? String == "B002" }))
        #expect(continuation["incompleteOpening"] as? Bool == true)
        let context = try #require(continuation["adjacentContext"] as? [String: Any])
        #expect(context["relation"] as? String == "immediately follows")
        #expect(context["passageID"] as? String == "B001")
        #expect((context["text"] as? String)?.contains("customer brought a vehicle") == true)
        #expect(context["pauseSeconds"] as? Double != nil)
    }

    @Test
    func draftReviewOffersAdjacentOpeningContextAndActionableAlternatives() throws {
        let fixture = makeFixture()
        var project = fixture.project
        project.captions[0].text = "A customer brought a vehicle in for a brake test."
        project.captions[1].text = "So replacing the brake pad made her angry about it."
        project.captions[2].text = "Trust matters to this customer."
        let request = try ProjectEditorialContextBuilder.request(for: "Make a short story about the customer experience.", in: project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        _ = draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B002", "B003"],
            "intent": "Open on the customer's reaction, then explain trust.",
            "summary": "The customer reaction leads into the trust theme.",
            "picture_asset_id": "A001"
        ]))
        let inspection = try object(draft.execute(name: "inspect_draft", arguments: try json([:])))
        let opening = try #require(inspection["openingReview"] as? [String: Any])
        #expect((opening["actions"] as? [String])?.contains("add preceding passage before opening") == true)
        #expect((opening["adjacentContext"] as? [String: Any])?["passageID"] as? String == "B001")
        #expect(inspection["continuityReview"] as? [String: Any] != nil)
    }

    @Test
    func footageSearchRanksVisualEvidenceAgainstItsSelectedPassage() throws {
        var fixture = makeFixture()
        fixture.project.captions[0].text = "The customer can follow service progress and job status on a live platform."
        let garageAsset = MediaAsset(
            name: "Garage establishing shot", path: "/private/garage.mov",
            duration: .init(value: 10, timescale: 1), width: 1_920, height: 1_080, nominalFrameRate: 25
        )
        fixture.project.mediaAssets.append(garageAsset)
        let garageSegment = ProjectEditorialFootageSegment(
            context: .init(
                id: "garage-establishing-1", assetID: garageAsset.id, sourceName: "garage.mov",
                semanticDescription: "A wide vehicle-service workshop with parked cars, tools, and a lift.",
                availableDurationSeconds: 8,
                visualLabels: [.init(name: "garage", confidence: 0.9), .init(name: "vehicle", confidence: 0.8), .init(name: "machine", confidence: 0.7)]
            ),
            sourceStartFrame: 0, durationFrames: 200
        )
        var computerSegment = fixture.computerSegment
        computerSegment.context.semanticDescription = "Frame sample: a mechanic at a workstation using a keyboard in front of two monitors displaying a browser and service software."
        var request = try ProjectEditorialContextBuilder.request(
            for: "A local automotive workshop explains customer progress updates.",
            in: fixture.project,
            footageSegments: [garageSegment, computerSegment]
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 1, maximumSeconds: 30)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let made = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001"],
            "intent": "Show how the customer follows the service job.",
            "summary": "A customer can see progress through a live platform.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)

        let search = try object(draft.execute(name: "search_footage", arguments: json([
            "query": "workshop computer live platform vehicle repair trust",
            "passage_ids": ["B001"], "limit": 3
        ])))
        let groups = try #require(search["groups"] as? [[String: Any]])
        let candidates = try #require(groups.first?["candidates"] as? [[String: Any]])
        let computer = try #require(candidates.first(where: { $0["source"] as? String == "Computer shot" }))
        let computerID = try #require(computer["id"] as? String)
        let added = try object(draft.execute(name: "add_cutaway", arguments: json([
            "segment_id": computerID, "passage_id": "B001",
            "rationale": "A mechanic uses service software while the dialogue describes customer progress on a live platform."
        ])))
        #expect(added["ok"] as? Bool == true)
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        let (plan, compiled) = try draft.finalizedResult()
        #expect(plan.brollPlacements.count == 1)
        #expect(try EditEngine.validate(compiled) == ())
        #expect(compiled.clips.contains { clip in
            compiled.tracks.first(where: { $0.id == clip.trackID })?.kind == .video
                && compiled.tracks.first(where: { $0.id == clip.trackID })?.name == "V2"
        })
    }

    @Test
    func footageSearchMatchesNaturalLanguageWorkshopAndMachineryTerms() throws {
        var fixture = makeFixture()
        fixture.project.captions[0].text = "The workshop platform sends every customer a progress update about the service job."
        let garageAsset = MediaAsset(
            name: "Workshop machinery shot", path: "/private/garage.mov",
            duration: .init(value: 10, timescale: 1), width: 1_920, height: 1_080, nominalFrameRate: 25
        )
        fixture.project.mediaAssets.append(garageAsset)
        let garageSegment = ProjectEditorialFootageSegment(
            context: .init(
                id: "garage-machine-1", assetID: garageAsset.id, sourceName: "C0042.MP4",
                semanticDescription: "A short local footage excerpt.", availableDurationSeconds: 8,
                visualLabels: [
                    .init(name: "garage", confidence: 0.85),
                    .init(name: "machine", confidence: 0.81)
                ]
            ),
            sourceStartFrame: 0, durationFrames: 200
        )
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a short story about a workshop.", in: fixture.project,
            footageSegments: [garageSegment]
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 3)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        _ = draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Tell the supplied interview clearly.",
            "summary": "Three complete thoughts introduce, develop, and resolve the story.",
            "picture_asset_id": "A001"
        ]))

        let invalid = try object(draft.execute(name: "search_footage", arguments: try json([
            "query": "workshop tools machinery", "passage_ids": ["B099"]
        ])))
        #expect(invalid["ok"] as? Bool == false)
        #expect(draft.canSearchFootage)
        let search = try object(draft.execute(name: "search_footage", arguments: try json([
            "query": "workshop tools machinery", "passage_ids": ["B001"], "limit": 3
        ])))
        let groups = try #require(search["groups"] as? [[String: Any]])
        let group = try #require(groups.first(where: { $0["passageID"] as? String == "B001" }))
        let candidates = try #require(group["candidates"] as? [[String: Any]])
        #expect(candidates.count == 1)
        #expect(candidates.first?["id"] as? String == "S001")
        #expect(candidates.first?["source"] as? String == "C0042.MP4")
        #expect(candidates.first?["relevance"] as? String == "contextual")
        #expect(search["retrieval"] as? String == "apple_sentence_embedding")
        #expect(!draft.canSearchFootage)
        let cutaway = try object(draft.execute(name: "add_cutaway", arguments: try json([
            "segment_id": "S001", "passage_id": "B001", "rationale": "Show the service setting around the customer update."
        ])))
        #expect(cutaway["ok"] as? Bool == true)
        #expect(cutaway["relevanceCategory"] as? String == "contextual")
        #expect(draft.hasDraft)
    }

    @Test
    func passageSearchNormalizesOnlyBoundedIntegerStrings() throws {
        let source = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: source.project)
        var numeric = ProjectEditorialAgentDraft(request: request, sourceProject: source.project)
        var quoted = numeric
        _ = numeric.execute(name: "inspect_project", arguments: try json([:]))
        _ = quoted.execute(name: "inspect_project", arguments: try json([:]))
        for malformed in ["9", "04", "4.0", "four"] {
            let bad = try object(quoted.execute(name: "search_passages", arguments: json(["query": "outdoor", "limit": malformed])))
            #expect(bad["ok"] as? Bool == false)
        }
        let standard = try object(numeric.execute(name: "search_passages", arguments: json(["query": "outdoor", "limit": 4])))
        let normalized = try object(quoted.execute(name: "search_passages", arguments: json(["query": "outdoor", "limit": "4"])))
        #expect(standard["ok"] as? Bool == true)
        #expect(normalized["ok"] as? Bool == true)
        #expect(NSDictionary(dictionary: standard) == NSDictionary(dictionary: normalized))
    }

    @Test
    func toolSurfaceNarrowsByStageAndRequiresReviewAfterTheLastEdit() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        #expect(toolNames(ProjectEditorialAgentTools.definitions(for: draft)) == ["inspect_project", "search_passages"])
        let malformed = try object(draft.execute(name: "search_passages", arguments: json(["query": 7])))
        #expect((malformed["error"] as? String)?.contains("query") == true)
        #expect((malformed["error"] as? String)?.contains("expected String") == true)

        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        for query in ["first outdoor", "second outdoor", "third outdoor"] {
            _ = draft.execute(name: "search_passages", arguments: try json(["query": query, "limit": 8]))
        }
        #expect(toolNames(ProjectEditorialAgentTools.definitions(for: draft)) == ["make_rough_cut", "no_matching_dialogue"])

        _ = draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Tell the supplied interview story clearly.",
            "summary": "Three complete thoughts introduce, develop, and resolve the story.",
            "picture_asset_id": "A001"
        ]))
        #expect(toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains("search_footage"))
        #expect(toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains("inspect_draft"))

        _ = draft.execute(name: "search_footage", arguments: try json(["query": "outdoor landscape", "passage_ids": ["B001"], "limit": 3]))
        #expect(!toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains("search_footage"))
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        #expect(!toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains("inspect_draft"))
        #expect(try draft.finalizedResult().0.orderedBeatIDs.count == 3)
    }

    @Test
    func projectInspectionAndFinalDraftReviewAreRequiredStages() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        let arguments = try json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Tell the supplied story.",
            "summary": "Use the provided complete passages.",
            "picture_asset_id": "A001"
        ])

        let skippedOverview = try object(draft.execute(name: "make_rough_cut", arguments: arguments))
        #expect(skippedOverview["ok"] as? Bool == false)
        #expect((skippedOverview["error"] as? String)?.contains("Inspect the project") == true)
        #expect(!draft.hasDraft)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        #expect(try object(draft.execute(name: "make_rough_cut", arguments: arguments))["ok"] as? Bool == true)

        #expect(throws: ProjectEditorialPlanError.self) { try draft.finalizedResult() }
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        #expect(try draft.finalizedResult().0.orderedBeatIDs.count == 3)
    }

    @Test
    func automaticFootageDiscoverySuppliesCandidatesWithoutModelSearchCall() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Make a short story about outdoor work.", in: fixture.project,
            footageSegments: [fixture.outdoorSegment]
        )
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        _ = draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "A small story about working outdoors.",
            "summary": "Set the scene, show the work and resolve the moment.",
            "picture_asset_id": "A001"
        ]))
        let result = draft.discoverSupportingFootage()
        let encodedResult = try #require(result)
        let value = try object(encodedResult)
        #expect(value["ok"] as? Bool == true)
        let groups = try #require(value["groups"] as? [[String: Any]])
        #expect(groups.contains { group in
            (group["candidates"] as? [[String: Any]])?.contains { $0["id"] as? String == "S001" } == true
        })
        #expect(draft.hasDraft)
        #expect(draft.canInspectDraft)
    }

    @Test
    func runtimeCandidatePoolNeverAddsUnapprovedPassagesToTheDraft() throws {
        let fixture = makeFixture()
        var project = fixture.project
        let captionTrackID = try #require(project.captionTrack?.id)
        project.captions.append(contentsOf: [
            Caption(trackID: captionTrackID, startFrame: 150, endFrame: 175, text: "Fourth thought about trust is complete."),
            Caption(trackID: captionTrackID, startFrame: 200, endFrame: 225, text: "Fifth thought about service is complete.")
        ])
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a three second story.", in: project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 3)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: project)

        let inspection = try object(draft.execute(name: "inspect_project", arguments: try json([:])))
        let candidates = try #require(inspection["runtimeCandidatePool"] as? [[String: Any]])
        #expect(!candidates.isEmpty)
        #expect(candidates.compactMap { $0["seconds"] as? Double }.reduce(0, +) >= 3)
        let made = try object(draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001"],
            "intent": "Tell a clear short story.",
            "summary": "A complete opening thought introduces the story.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        #expect(made["durationSeconds"] as? Double == 1)
        #expect((made["passages"] as? [[String: Any]])?.compactMap { $0["id"] as? String } == ["B001"])
        #expect((made["warnings"] as? [String] ?? []).contains(where: { $0.contains("model-selected passages") && $0.contains("reviewable draft") }))
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        #expect(try EditEngine.validate(draft.finalizedResult().1) == ())
    }

    @Test
    func draftPreservesModelSelectedOrderAndDoesNotAddRuntimeFiller() throws {
        let fixture = makeFixture()
        var project = fixture.project
        let captionTrackID = try #require(project.captionTrack?.id)
        project.captions.append(contentsOf: [
            Caption(trackID: captionTrackID, startFrame: 150, endFrame: 175, text: "A supporting thought about the outdoor work."),
            Caption(trackID: captionTrackID, startFrame: 200, endFrame: 225, text: "We'll see you guys in the future."),
            Caption(trackID: captionTrackID, startFrame: 250, endFrame: 275, text: "A final supporting thought about outdoor work.")
        ])
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a four-second story about outdoor work.", in: project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 4, maximumSeconds: 4)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let made = try object(draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B003"], "intent": "Tell a coherent story about outdoor work.",
            "summary": "Keep the complete opening and conclusion, then add nearby supporting thoughts.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        #expect(made["durationSeconds"] as? Double == 2)
        let selected = (made["passages"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        #expect(selected == ["B001", "B003"])
        #expect((made["warnings"] as? [String] ?? []).contains(where: { $0.contains("reviewable draft") }))
    }

    @Test
    func insufficientMaterialProducesAnExplicitValidReviewableDraft() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a coherent five-second story.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 5, maximumSeconds: 5)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))

        let made = try object(draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B002", "B003"],
            "intent": "Keep the opening and conclusion intact.",
            "summary": "Use the complete available thoughts as a short reviewable draft.",
            "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        #expect(made["durationSeconds"] as? Double == 3)
        #expect((made["warnings"] as? [String] ?? []).contains(where: { $0.contains("reviewable draft") && $0.contains("inspect the duration") }))

        let revised = try object(draft.execute(name: "revise_rough_cut", arguments: try json([
            "action": "remove", "passage_id": "B002"
        ])))
        #expect(revised["ok"] as? Bool == true)
        #expect((revised["warnings"] as? [String] ?? []).contains(where: { $0.contains("reviewable draft") }))
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        let (plan, compiled) = try draft.finalizedResult()
        #expect(plan.orderedBeatIDs.first == request.beats[0].id)
        #expect(plan.orderedBeatIDs.last == request.beats[2].id)
        #expect(try EditEngine.validate(compiled) == ())
        let reviewed = try ProjectEditorialPlanCompiler.compileForReview(plan, for: request, in: fixture.project)
        #expect(reviewed.clips.count == compiled.clips.count)
        #expect(fixture.project.clips.isEmpty)

        do {
            _ = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
            Issue.record("A warning string alone must not bypass the normal requested-duration check.")
        } catch let error as ProjectEditorialPlanError {
            #expect(String(describing: error).contains("requests"))
        }
    }

    @Test
    func protectedAnchorsRemainReviewableWhenTheyExceedTheDurationPreference() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a coherent story.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 1.5, maximumSeconds: 1.5)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let made = try object(draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B003"], "intent": "Preserve the chosen boundaries.",
            "summary": "Both complete boundary thoughts remain in this reviewable draft.", "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == true)
        #expect(made["durationSeconds"] as? Double == 2)
        #expect((made["warnings"] as? [String] ?? []).contains(where: { $0.contains("reviewable draft") }))
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        _ = draft.execute(name: "review_decision", arguments: try json(["action": "retain"]))
        let (_, compiled) = try draft.finalizedResult()
        #expect(try EditEngine.validate(compiled) == ())
    }

    @Test
    func draftEvidenceUsesSelectedSourceWordsAndFlagsContextAndAmounts() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        request.beats[1].transcript = "This is what the repair cost us: $230."
        request.beats[2].transcript = "We explained the options to the customer."
        let selected = [request.beats[1].id, request.beats[2].id]
        let plan = ProjectEditorialPlan(intent: "Use selected passages.", summary: "It cost $9,999.",
                                        primaryAssetID: nil, orderedBeatIDs: selected)
        let evidence = ProjectEditorialReviewEvidence(plan: plan, request: request)
        #expect(evidence.passages.map(\.id) == selected)
        #expect(evidence.passages[0].transcript == "This is what the repair cost us: $230.")
        #expect(!evidence.passages.contains(where: { $0.transcript.contains("9,999") }))
        #expect(evidence.needsOpeningContextCheck)
        #expect(evidence.needsQuantityCheck)

        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let result = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B002", "B003"], "intent": "Discuss the repair.",
            "summary": "Review the actual repair options.", "picture_asset_id": "A001"
        ])))
        #expect(result["ok"] as? Bool == true)
        _ = draft.execute(name: "inspect_draft", arguments: try json([:]))
        let review = try #require(draft.focusedOpeningReviewContext()?["openingReview"] as? [String: Any])
        #expect(review["needsReferentCheck"] as? Bool == true)
    }

    @Test(arguments: [
        ("But it ignores the input.", true),
        ("And, it stores the result.", true),
        ("So it’s still unresolved.", true),
        ("But they cancelled the booking.", true),
        ("So I built a counting table.", false),
        ("And what happens next?", false),
        ("But the model ignores its input.", false)
    ])
    func openingHeuristicDistinguishesDependentPronounsFromNamedSubjects(sample: (String, Bool)) throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        request.beats[0].transcript = sample.0
        let plan = ProjectEditorialPlan(intent: "Tell a story.", summary: "Model wording.",
                                        primaryAssetID: nil, orderedBeatIDs: [request.beats[0].id])
        #expect(ProjectEditorialReviewEvidence(plan: plan, request: request).needsOpeningContextCheck == sample.1)
    }

    @Test
    func editorialEvidenceMarksOnlySelectedUncertainOrQualifiedSpeechWithoutRewritingIt() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        request.beats[0].transcript = "The shuttle runs only if the bridge is open."
        request.beats[0].transcriptionConfidence = 0.93
        request.beats[0].minimumWordTranscriptionConfidence = 0.11
        request.beats[1].transcript = "The shuttle uses the east entrance."
        request.beats[2].transcript = "I meant the late shuttle."
        let ids = request.beats.map(\.id)
        let plan = ProjectEditorialPlan(intent: "Describe the shuttle.", summary: "The shuttle always runs.",
                                        primaryAssetID: nil, orderedBeatIDs: [ids[0], ids[1]])
        let review = ProjectEditorialReviewEvidence(plan: plan, request: request)
        #expect(review.needsSpeechCheck && review.needsQualificationCheck)
        #expect(review.passages.map(\.transcript) == [request.beats[0].transcript, request.beats[1].transcript])
        #expect(review.passages.map(\.hasUncertainSpeech) == [true, false])
        #expect(review.passages.map(\.mayContainQualification) == [true, false])
    }

    @Test
    func omittedNearbyConditionIsShownOnlyWhenItSharesTheActualSourceClip() throws {
        var fixture = makeFixture()
        fixture.project.captions[0].text = "The depot offers a shuttle through the valley."
        fixture.project.captions[1].text = "The shuttle runs only if the river bridge is open."
        let sourceID = try #require(fixture.project.mediaAssets.first?.id)
        let trackID = try #require(fixture.project.videoTrack?.id)
        fixture.project.clips = [.init(assetID: sourceID, trackID: trackID, timelineStartFrame: 0, durationFrames: 100)]
        let request = try ProjectEditorialContextBuilder.request(for: "Build a short shuttle draft.", in: fixture.project)
        let plan = ProjectEditorialPlan(intent: "Describe the shuttle.", summary: "A shuttle runs.",
                                        primaryAssetID: nil, orderedBeatIDs: [request.beats[0].id])
        let evidence = ProjectEditorialReviewEvidence(plan: plan, request: request)
        #expect(evidence.needsQualificationCheck)
        #expect(evidence.passages[0].nearbyUnselectedQualification == fixture.project.captions[1].text)

        fixture.project.clips = [
            .init(assetID: sourceID, trackID: trackID, timelineStartFrame: 0, durationFrames: 45),
            .init(assetID: sourceID, trackID: trackID, timelineStartFrame: 45, durationFrames: 55)
        ]
        let split = try ProjectEditorialContextBuilder.request(for: "Build a short shuttle draft.", in: fixture.project)
        let separate = ProjectEditorialReviewEvidence(plan: plan, request: split)
        #expect(!separate.needsQualificationCheck)
        #expect(separate.passages[0].nearbyUnselectedQualification == nil)
    }

    @Test
    func durationRepairOffersOnlyWholeInRangeNonOverlappingPassages() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Build a 30-second opening about outdoor work.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 27, maximumSeconds: 30)
        for index in 0..<3 {
            request.beats[index].startSeconds = Double(index * 20)
            request.beats[index].endSeconds = Double(index * 20 + 12)
            request.beats[index].editorialDurationSeconds = 12
        }
        let ordered = request.beats.map(\.id)
        var shorter = request.beats[1]
        shorter.id = UUID()
        shorter.transcript = "Outdoor work starts with the right equipment."
        shorter.startSeconds = 62
        shorter.endSeconds = 68
        shorter.editorialDurationSeconds = 6
        var overlapping = shorter
        overlapping.id = UUID()
        overlapping.startSeconds = 5
        overlapping.endSeconds = 11
        var incomplete = shorter
        incomplete.id = UUID()
        incomplete.transcript = "But it would be"
        request.beats += [shorter, overlapping, incomplete]
        let expected = [ordered[0], shorter.id, ordered[2]]
        let options = ProjectEditorialRuntimeOptimizer.repairOptions(orderedBeatIDs: ordered, request: request)
        #expect(options.contains(expected))
        for option in options {
            try ProjectEditorialPlanCompiler.validateRequestedDuration(beatIDs: option, request: request)
            #expect(!option.contains(incomplete.id))
            if option.contains(overlapping.id) { #expect(!option.contains(ordered[0])) }
        }
        #expect(ProjectEditorialRuntimeOptimizer.repairOptions(orderedBeatIDs: expected, request: request).isEmpty)
    }

    @Test
    func overlappingPassagesDoNotDoubleCountTowardRequestedRuntime() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a coherent story.", in: fixture.project)
        request.beats[1].startSeconds = request.beats[0].startSeconds + 0.25
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 3)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let made = try object(draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B001", "B002", "B003"], "intent": "Preserve complete non-overlapping thoughts.",
            "summary": "The runtime selector must not count overlapping source passages twice.", "picture_asset_id": "A001"
        ])))
        #expect(made["ok"] as? Bool == false)
        #expect((made["error"] as? String)?.contains("overlap") == true)
        #expect(draft.hasDraft == false)
    }

    @Test
    func ollamaAgentExecutesMultiTurnToolCallsThenReturnsCompiledCopy() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B001", "B002", "B003"],
                "intent": "Tell the supplied interview story clearly.",
                "summary": "Three complete thoughts introduce, develop, and resolve the story.",
                "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(tool: "review_decision", arguments: ["action": "retain"]),
            try chatResponse(content: "The draft uses three complete thoughts and is ready for review.")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let result = try await provider.generateAgenticProjectPlan(
            for: request, in: fixture.project, model: "qwen3.5:4b-q4_K_M",
            limits: ProjectEditorialAgentLimits(maximumRequests: 6, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false)
        )
        #expect(result.metrics.modelRequests == 5)
        #expect(result.metrics.toolCalls == 4)
        #expect(result.plan.orderedBeatIDs == request.beats.map(\.id))
        #expect(result.compiledDraft.clips.count == 6)
        #expect(fixture.project.clips.isEmpty)
        let requests = AgentURLProtocol.capturedRequests()
        #expect(requests.count == 5)
        let first = try #require(try JSONSerialization.jsonObject(with: requests[0]) as? [String: Any])
        #expect(first["tools"] as? [[String: Any]] != nil)
        let second = try #require(try JSONSerialization.jsonObject(with: requests[1]) as? [String: Any])
        let messages = try #require(second["messages"] as? [[String: Any]])
        #expect(messages.contains(where: { $0["role"] as? String == "tool" && $0["tool_name"] as? String == "inspect_project" }))
    }

    @Test
    func inspectionShowsOnlyBoundedTimingFitsWithoutBuildingOrChangingADraft() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Make an exactly 2-second edit about outdoor work.", in: fixture.project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        let inspection = try object(draft.execute(name: "inspect_project", arguments: json([:])))
        let options = try #require(inspection["verifiedTimingOnlyOptions"] as? [[String: Any]])
        #expect(!options.isEmpty && options.count <= 4)
        for option in options {
            let tokens = try #require(option["passageIDs"] as? [String])
            #expect(tokens.count == 2 && Set(tokens).count == 2)
            #expect(option["seconds"] as? Double == 2)
            let beats = try tokens.map { token in
                let index = try #require(Int(token.dropFirst())) - 1
                return request.beats[index].id
            }
            try ProjectEditorialPlanCompiler.validateRequestedDuration(beatIDs: beats, request: request)
        }
        #expect(!draft.hasDraft)
        let untimed = try ProjectEditorialContextBuilder.request(for: "Make an opening about outdoor work.", in: fixture.project)
        var other = ProjectEditorialAgentDraft(request: untimed, sourceProject: fixture.project)
        let result = try object(other.execute(name: "inspect_project", arguments: json([:])))
        #expect(result["verifiedTimingOnlyOptions"] == nil)
    }

    @Test
    func exactFirstDraftMayOmitOnlyAWholeNominatedOptionalMiddlePassage() async throws {
        var fixture = makeFixture()
        fixture.project.captions.append(.init(
            trackID: fixture.project.captionTrack!.id, startFrame: 150, endFrame: 175,
            text: "The work concludes after checking the equipment."
        ))
        let request = try ProjectEditorialContextBuilder.request(for: "Make an exactly 3-second edit about outdoor work.", in: fixture.project)
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B001", "B002", "B003", "B004"],
                "optional_passage_ids": ["B003"], "intent": "Show outdoor work.",
                "summary": "The opening, essential explanation and conclusion.", "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(tool: "review_decision", arguments: ["action": "retain"]),
            try chatResponse(content: "The draft is ready for review.")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        let result = try await provider.generateProjectPlanForEditing(
            for: request, in: fixture.project, model: "local-test-model",
            modelCapabilities: .init(supportsTools: true),
            agentLimits: .init(maximumRequests: 8, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false)
        )
        #expect(result.plan.orderedBeatIDs == [0, 1, 3].map { request.beats[$0].id })
        #expect(result.compiledDraft.durationFrames == 75)
        #expect(result.plan.planningWarnings == nil)
        #expect(result.agentMetrics?.modelRequests == 5)
        #expect(result.agentEvents.contains("first_pass_runtime: omitted nominated optional passages"))
    }

    @Test(arguments: [["B001"], ["B003"], ["B999"], ["B002", "B002"]])
    func cannotNominateAnAnchorUnknownOrDuplicatePassageAsOptional(optional: [String]) throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Make a 2-second edit.", in: fixture.project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        _ = draft.execute(name: "inspect_project", arguments: try json([:]))
        let result = try object(draft.execute(name: "make_rough_cut", arguments: json([
            "passage_ids": ["B001", "B002", "B003"], "optional_passage_ids": optional,
            "intent": "Show outdoor work.", "summary": "Three thoughts.", "picture_asset_id": "A001"
        ])))
        #expect(result["ok"] as? Bool == false)
        #expect(!draft.hasDraft)
    }

    @Test(arguments: ["R1", "retain", "R99"])
    func oneRuntimeRepairUsesOnlyOfferedChoicesAndKeepsWarningOnFailure(choice: String) async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Make a short story about outdoor work.", in: fixture.project)
        request.requestedDuration = .init(minimumSeconds: 2, maximumSeconds: 2)
        let decision = String(decoding: try json(["choice": choice, "summary": "Outdoor work, from opening to conclusion."]), as: UTF8.self)
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B001", "B002", "B003"], "intent": "Show outdoor work.",
                "summary": "Three complete outdoor work thoughts.", "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(tool: "review_decision", arguments: ["action": "retain"]),
            try chatResponse(content: "The draft is ready for review."),
            try chatResponse(content: decision)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        let result = try await provider.generateProjectPlanForEditing(
            for: request, in: fixture.project, model: "local-test-model",
            modelCapabilities: .init(supportsTools: true),
            agentLimits: .init(maximumRequests: 6, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false)
        )
        #expect(result.agentMetrics?.modelRequests == 6)
        #expect(fixture.project.clips.isEmpty)
        let expectedFrames = Int64((choice == "R1" ? 2.0 : 3.0) * fixture.project.frameRate.framesPerSecond)
        #expect(result.compiledDraft.durationFrames == expectedFrames)
        #expect(try ProjectEditorialPlanCompiler.compileForReview(result.plan, for: request, in: fixture.project).durationFrames == expectedFrames)
        if choice == "R1" {
            #expect(result.plan.orderedBeatIDs == [request.beats[0].id, request.beats[2].id])
            #expect(result.agentEvents.contains("runtime_repair: validated in-range draft"))
        } else {
            #expect(result.plan.planningWarnings?.contains(where: { $0.hasPrefix("Requested runtime was not achievable") }) == true)
        }
    }

    @Test
    func agentAutomaticallyDeliversFootageShortlistAndCompilesAcceptedSelection() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Make a short story about outdoor work.", in: fixture.project,
            footageSegments: [fixture.outdoorSegment]
        )
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B001", "B002", "B003"],
                "intent": "A small story about working outdoors.",
                "summary": "Set the scene, show the work and resolve the moment.",
                "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "add_cutaway", arguments: [
                "segment_id": "S001", "passage_id": "B001",
                "rationale": "The landscape establishes the outdoor setting."
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(tool: "review_decision", arguments: ["action": "retain"]),
            try chatResponse(content: "The short story uses three complete thoughts and one relevant establishing shot.")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let result = try await provider.generateProjectPlanForEditing(
            for: request, in: fixture.project, model: "qwen3.5:4b-q4_K_M",
            modelCapabilities: LocalAIModelCapabilities(supportsTools: true),
            agentLimits: ProjectEditorialAgentLimits(maximumRequests: 6, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 384, unloadModelWhenFinished: false)
        )
        #expect(result.route == .toolAgent)
        #expect(result.agentMetrics?.modelRequests == 6)
        #expect(result.plan.brollPlacements.count == 1)
        #expect(result.compiledDraft.clips.count == 7)
        #expect(try EditEngine.validate(result.compiledDraft) == ())
        let requests = AgentURLProtocol.capturedRequests()
        let candidateRequest = try #require(requests.count >= 3 ? requests[2] : nil)
        let body = try #require(try JSONSerialization.jsonObject(with: candidateRequest) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.contains { ($0["role"] as? String) == "user" && ($0["content"] as? String)?.contains("S001") == true })
    }

    @Test
    func noMatchingDialogueRequiresEvidenceAndIsUnavailableAfterDraftAttempt() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Build a ferry timetable cut.", in: fixture.project)
        var draft = ProjectEditorialAgentDraft(request: request, sourceProject: fixture.project)
        let noMatch = "no_matching_dialogue"
        let empty = try json([:])
        #expect(try object(draft.execute(name: noMatch, arguments: empty))["ok"] as? Bool == false)
        _ = draft.execute(name: "inspect_project", arguments: empty)
        _ = draft.execute(name: "search_passages", arguments: try json(["query": " "]))
        #expect(!toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains(noMatch))
        _ = draft.execute(name: "search_passages", arguments: try json(["query": "ferry timetable"]))
        #expect(toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains(noMatch))
        #expect(try object(draft.execute(name: noMatch, arguments: json(["reason": "model prose"])))["ok"] as? Bool == false)
        let result = try object(draft.execute(name: noMatch, arguments: empty))
        #expect(result["outcome"] as? String == noMatch)
        #expect(result["draftChanged"] as? Bool == false)
        #expect(!draft.hasDraft)
        _ = draft.execute(name: "make_rough_cut", arguments: try json([
            "passage_ids": ["B999"], "intent": "unsupported", "summary": "bad passage"
        ]))
        #expect(!draft.hasDraft)
        #expect(!toolNames(ProjectEditorialAgentTools.definitions(for: draft)).contains(noMatch))
        #expect(try object(draft.execute(name: noMatch, arguments: empty))["ok"] as? Bool == false)
    }

    @Test(arguments: ["direct", "afterProse", "broken"])
    func noMatchOnlyFollowsAnExplicitToolDecision(style: String) async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Build a ferry timetable cut.", in: fixture.project)
        let snapshot = try ProjectEditorialContextBuilder.snapshotToken(for: fixture.project)
        var responses = [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "search_passages", arguments: ["query": "ferry timetable"])
        ]
        if style != "direct" { responses.append(try chatResponse(content: "I found no suitable dialogue.")) }
        responses.append(try style == "broken" ? chatResponse(content: "") : chatResponse(tool: "no_matching_dialogue", arguments: [:]))
        AgentURLProtocol.configure(responses: responses)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        do {
            _ = try await provider.generateProjectPlanForEditing(
                for: request, in: fixture.project, model: "local-test-model",
                modelCapabilities: .init(supportsTools: true),
                agentLimits: .init(maximumRequests: 8, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false)
            )
            Issue.record("Unsupported brief must not return a plan")
        } catch {
            if style == "broken" {
                #expect(!(error is ProjectEditorialNoDraft))
                #expect(error.localizedDescription.contains("without creating a compiled rough cut"))
            } else {
                #expect(error as? ProjectEditorialNoDraft == .noMatchingDialogue)
                #expect(error.localizedDescription.contains("timeline is unchanged"))
            }
        }
        #expect(AgentURLProtocol.capturedRequests().count == responses.count)
        #expect(try ProjectEditorialContextBuilder.snapshotToken(for: fixture.project) == snapshot)
    }

    @Test
    func scopedTopicRequiresSomeTextualEvidenceWithoutConstrainingGeneralOpenings() {
        #expect(OllamaCreativePlanProvider.explicitTopicHasTextAnchor(
            brief: "Build an opening from actual coverage of the backup ferry service timetable.",
            dialogue: ["The community shuttle runs only if the river bridge reopens. Board beside the depot."]
        ) == false)
        #expect(OllamaCreativePlanProvider.explicitTopicHasTextAnchor(
            brief: "Build an opening about ferry schedules.",
            dialogue: ["The ferry schedule changes when the pier closes."]
        ) == true)
        #expect(OllamaCreativePlanProvider.explicitTopicHasTextAnchor(
            brief: "Make an opening from the actual interview.",
            dialogue: ["The community shuttle runs on Thursdays."]
        ) == nil)
        #expect(OllamaCreativePlanProvider.explicitTopicHasTextAnchor(
            brief: "Build a short opening about the ferry timetable.",
            dialogue: ["El ferry sale desde el puerto varias veces cada día. Los pasajeros compran el billete antes de embarcar."]
        ) == nil)
    }

    @Test(arguments: ["supported", "unsupported", "uncertain", "bad-format"])
    func independentBriefCheckCanStopAnOtherwiseValidButIrrelevantDraft(verdict: String) async throws {
        let fixture = makeFixture()
        let brief = verdict == "supported" ? "Tell a story about outdoor work." : "Build a short opening about outdoor ferry schedules."
        let request = try ProjectEditorialContextBuilder.request(for: brief, in: fixture.project)
        AgentURLProtocol.configure(responses: [
            try chatResponse(tool: "inspect_project", arguments: [:]),
            try chatResponse(tool: "make_rough_cut", arguments: [
                "passage_ids": ["B001", "B002", "B003"], "intent": "Show outdoor work.",
                "summary": "Actual outdoor work dialogue.", "picture_asset_id": "A001"
            ]),
            try chatResponse(tool: "inspect_draft", arguments: [:]),
            try chatResponse(tool: "review_decision", arguments: ["action": "retain"]),
            try chatResponse(content: "A compiled cut is ready."),
            try chatResponse(content: "{\"verdict\":\"\(verdict)\"}")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        do {
            let result = try await provider.generateProjectPlanForEditing(
                for: request, in: fixture.project, model: "local-test-model",
                modelCapabilities: .init(supportsTools: true),
                agentLimits: .init(maximumRequests: 8, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false),
                verifyBriefSupport: true
            )
            #expect(verdict != "unsupported")
            let warning = result.plan.planningWarnings?.contains(where: { $0.contains("could not confirm") }) == true
            #expect(warning == (verdict != "supported"))
            #expect(result.agentMetrics?.modelRequests == 6)
        } catch {
            #expect(verdict == "unsupported")
            #expect(error as? ProjectEditorialNoDraft == .noMatchingDialogue)
        }
        let sent = AgentURLProtocol.capturedRequests()
        let reviewer = try #require(sent.last)
        let json = try #require(try JSONSerialization.jsonObject(with: reviewer) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: Any]])
        #expect(messages.count == 2)
        #expect((messages.last?["content"] as? String)?.contains(brief) == true)
        #expect((messages.last?["content"] as? String)?.contains("Actual outdoor work dialogue.") == false)
        #expect(fixture.project.clips.isEmpty)
    }

    @Test
    func repeatedRejectedToolRequestsStopBeforeTheGlobalCallLimit() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a short story.", in: fixture.project)
        let repeatedSearch = try chatResponse(tool: "search_passages", arguments: ["query": "first outdoor", "limit": 1])
        AgentURLProtocol.configure(responses: Array(repeating: repeatedSearch, count: 5))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AgentURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        var failure: Error?
        do {
            _ = try await provider.generateAgenticProjectPlan(
                for: request, in: fixture.project, model: "qwen3.5:4b-q4_K_M",
                limits: ProjectEditorialAgentLimits(maximumRequests: 8, maximumToolCalls: 8, contextTokens: 4_096, outputTokens: 512, unloadModelWhenFinished: false)
            )
        } catch {
            failure = error
        }
        #expect(failure?.localizedDescription.contains("three consecutive repeated tool requests") == true)
        #expect(AgentURLProtocol.capturedRequests().count == 4)
        #expect(fixture.project.clips.isEmpty)
    }

    private func makeFixture() -> Fixture {
        var project = ProjectDocument(name: "Agent Fixture")
        let interview = MediaAsset(name: "C0046 interview", path: "/private/interview.mov", duration: .init(value: 30, timescale: 1), width: 3_840, height: 2_160, nominalFrameRate: 25)
        let outdoor = MediaAsset(name: "Outdoor cutaway", path: "/private/outdoor.mov", duration: .init(value: 10, timescale: 1), width: 1_920, height: 1_080, nominalFrameRate: 25)
        let computer = MediaAsset(name: "Computer shot", path: "/private/computer.mov", duration: .init(value: 10, timescale: 1), width: 1_920, height: 1_080, nominalFrameRate: 25)
        project.mediaAssets = [interview, outdoor, computer]
        let captions = [
            Caption(trackID: project.captionTrack!.id, startFrame: 10, endFrame: 35, text: "First thought about outdoor work."),
            Caption(trackID: project.captionTrack!.id, startFrame: 50, endFrame: 75, text: "Second thought about outdoor work."),
            Caption(trackID: project.captionTrack!.id, startFrame: 100, endFrame: 125, text: "Third thought about outdoor work.")
        ]
        project.captions = captions
        let outdoorSegment = ProjectEditorialFootageSegment(
            context: .init(id: "outdoor-1", assetID: outdoor.id, sourceName: outdoor.name,
                           semanticDescription: "Sampled outdoor landscape and trees.", availableDurationSeconds: 8,
                           visualLabels: [.init(name: "outdoor", confidence: 0.9), .init(name: "landscape", confidence: 0.8)]),
            sourceStartFrame: 0, durationFrames: 200
        )
        let computerSegment = ProjectEditorialFootageSegment(
            context: .init(id: "computer-1", assetID: computer.id, sourceName: computer.name,
                           semanticDescription: "Sampled computer screen and keyboard.", availableDurationSeconds: 8,
                           visualLabels: [.init(name: "computer", confidence: 0.9), .init(name: "keyboard", confidence: 0.8)]),
            sourceStartFrame: 0, durationFrames: 200
        )
        return Fixture(project: project, outdoorSegment: outdoorSegment, computerSegment: computerSegment)
    }

    private func json(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: value) }

    private func object(_ string: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(string.utf8)) as? [String: Any])
    }

    private func toolNames(_ definitions: [[String: Any]]) -> Set<String> {
        Set(definitions.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
    }

    private func chatResponse(tool: String, arguments: [String: Any]) throws -> Data {
        let response: [String: Any] = [
            "message": ["role": "assistant", "content": "", "tool_calls": [[
                "type": "function", "function": ["index": 0, "name": tool, "arguments": arguments]
            ]]],
            "total_duration": 1_000_000_000, "prompt_eval_count": 100, "eval_count": 20
        ]
        return try JSONSerialization.data(withJSONObject: response)
    }

    private func chatResponse(content: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "message": ["role": "assistant", "content": content],
            "total_duration": 1_000_000_000, "prompt_eval_count": 120, "eval_count": 25
        ])
    }

    private struct Fixture {
        var project: ProjectDocument
        var outdoorSegment: ProjectEditorialFootageSegment
        var computerSegment: ProjectEditorialFootageSegment
        var brollAssetID: UUID { outdoorSegment.context.assetID }
        var brollSegment: ProjectEditorialFootageSegment { outdoorSegment }
    }
}

private final class AgentURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responses: [Data] = []
    nonisolated(unsafe) private static var requests: [Data] = []
    nonisolated(unsafe) private static var responseSummaries: [String] = []

    static func configure(responses: [Data]) {
        lock.lock(); defer { lock.unlock() }
        self.responses = responses; requests = []; responseSummaries = []
    }

    static func capturedRequests() -> [Data] {
        lock.lock(); defer { lock.unlock() }
        return requests
    }

    static func capturedResponseSummaries() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return responseSummaries
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "127.0.0.1" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url, let data = try bodyData() else { throw URLError(.badURL) }
            Self.lock.lock()
            Self.requests.append(data)
            guard !Self.responses.isEmpty else { Self.lock.unlock(); throw URLError(.cannotParseResponse) }
            let payload = Self.responses.removeFirst()
            let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] ?? [:]
            let message = object["message"] as? [String: Any] ?? [:]
            let calls = message["tool_calls"] as? [[String: Any]] ?? []
            let names = calls.compactMap { ($0["function"] as? [String: Any])?["name"] as? String }
            Self.responseSummaries.append(names.isEmpty ? "content: \(String((message["content"] as? String ?? "").prefix(80)))" : "tools: \(names.joined(separator: ","))")
            Self.lock.unlock()
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }

    private func bodyData() throws -> Data? {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 16_384)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: 16_384)
            if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeContentData) }
            if count == 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    override func stopLoading() {}
}
