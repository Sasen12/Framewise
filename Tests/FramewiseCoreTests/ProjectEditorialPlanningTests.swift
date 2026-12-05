import Foundation
@testable import FramewiseCore
import Testing

@Suite("Project-wide local editorial planning", .serialized)
struct ProjectEditorialPlanningTests {
    @Test
    func firstRunModelSetupEstimateIncludesStorageHeadroom() {
        let model = LocalAIModelRecommendation(
            name: "qwen3.5:4b",
            sizeBytes: 4_000_000_000,
            minimumMemoryBytes: 16_000_000_000,
            description: "Compact local model."
        )

        #expect(LocalAIStoragePolicy.requiredFreeSpaceBytes(for: model) == 7_000_000_000)
        #expect(LocalAIStoragePolicy.hasRequiredFreeSpace(7_000_000_000, for: model))
        #expect(!LocalAIStoragePolicy.hasRequiredFreeSpace(6_999_999_999, for: model))
    }

    @Test
    func compilesNarrativeReorderBrollTitleAndDialogueGainAsOneTimeline() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Make a short, reflective documentary about the work.",
            in: fixture.project,
            visualProfiles: [ProjectMediaVisualProfile(
                assetID: fixture.brollAssetID,
                sampledFrameCount: 3,
                labels: [ProjectVisualLabel(name: "outdoor", confidence: 0.78)]
            )],
            footageSegments: [fixture.brollSegment]
        )
        let beats = Dictionary(uniqueKeysWithValues: request.beats.map { ($0.id, $0) })
        let plan = ProjectEditorialPlan(
            intent: "A concise reflective story.",
            summary: "Reorders three interview moments, covers one cut with B-roll, adds a restrained title and balances linked interview sound.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.thirdCaptionID, fixture.firstCaptionID, fixture.secondCaptionID],
            brollPlacements: [
                ProjectBrollPlacement(
                    segmentID: fixture.brollSegment.id,
                    anchorBeatID: fixture.firstCaptionID,
                    rationale: "Brief outdoor cutaway over the interview."
                )
            ],
            openingTitleText: "Workroo",
            dialogueGainDB: -3
        )
        #expect(Set(plan.orderedBeatIDs) == Set(beats.keys))
        let compiled = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)

        #expect(fixture.project.clips.isEmpty)
        #expect(compiled.id == fixture.project.id)
        #expect(compiled.name == "Workroo AI Edit")
        #expect(compiled.durationFrames == 75)
        #expect(compiled.captions.map(\.text) == ["Third thought about outdoor work.", "First thought about outdoor work.", "Second thought about outdoor work."])
        #expect(compiled.clips.filter { $0.trackID == fixture.videoTrackID }.map(\.sourceIn.seconds) == [4, 0.4, 2])
        let overlay = try #require(compiled.clips.first(where: { $0.assetID == fixture.brollAssetID }))
        #expect(compiled.tracks.first(where: { $0.id == overlay.trackID })?.name == "V2")
        #expect(overlay.timelineStartFrame == 25)
        #expect(overlay.durationFrames == 25)
        #expect(overlay.sourceIn.seconds == 137.0 / 25.0)
        #expect(overlay.linkedGroupID == nil)
        #expect(compiled.titles?.first?.text == "Workroo")
        let audioClips = compiled.clips.filter { clip in
            compiled.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio
        }
        #expect(audioClips.count == 3)
        #expect(audioClips.allSatisfy { abs(($0.audioGain ?? 0) - pow(10, -3.0 / 20)) < 0.000_001 })
    }

    @Test
    func compilerPreservesSpeechBetweenCaptionsGroupedIntoOneEditorialPassage() throws {
        var fixture = makeFixture()
        fixture.project.captions[0].startFrame = 10
        fixture.project.captions[0].endFrame = 35
        fixture.project.captions[0].text = "The brake pad began to fail as soon as I"
        fixture.project.captions[1].startFrame = 60
        fixture.project.captions[1].endFrame = 85
        fixture.project.captions[1].text = "called her and explained the problem."
        fixture.project.captions[2].startFrame = 100
        fixture.project.captions[2].endFrame = 125
        fixture.project.captions[2].text = "We kept the repair record."

        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell a clear story about the repair.",
            in: fixture.project,
            beatGapSeconds: 0.5
        )
        #expect(request.beats.count == 2)
        let groupedOpening = try #require(request.beats.first)
        #expect(groupedOpening.captionIDs == [fixture.firstCaptionID, fixture.secondCaptionID])
        #expect(groupedOpening.availableDurationSeconds == 3.0)

        let plan = ProjectEditorialPlan(
            intent: "Explain the problem and its resolution.",
            summary: "Open with the full customer incident, then resolve the repair story.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: request.beats.map(\.id)
        )
        let compiled = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
        let videoClips = compiled.clips
            .filter { $0.trackID == fixture.videoTrackID }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        let audioClips = compiled.clips
            .filter { clip in compiled.tracks.first(where: { $0.id == clip.trackID })?.kind == .audio }

        #expect(compiled.durationFrames == 100)
        #expect(videoClips.count == 2)
        #expect(videoClips[0].timelineStartFrame == 0)
        #expect(videoClips[0].durationFrames == 75)
        #expect(videoClips[0].sourceIn.seconds == 10.0 / 25.0)
        #expect(videoClips[1].timelineStartFrame == 75)
        #expect(videoClips[1].durationFrames == 25)
        #expect(audioClips.count == 2)
        #expect(audioClips[0].timelineStartFrame == 0)
        #expect(audioClips[0].durationFrames == 75)
        #expect(audioClips[0].linkedGroupID == videoClips[0].linkedGroupID)
        #expect(compiled.captions.map(\.text) == [
            "The brake pad began to fail as soon as I",
            "called her and explained the problem.",
            "We kept the repair record."
        ])
        #expect(compiled.captions[1].startFrame == 50)
        #expect(compiled.captions[2].startFrame == 75)
    }

    @Test
    func transcriptContextBudgetRetainsAndCompilesCompleteCaptionPassages() throws {
        var fixture = makeFixture()
        let trackID = fixture.project.captionTrack!.id
        let first = Caption(trackID: trackID, startFrame: 10, endFrame: 25, text: "The first part is")
        let continuation = Caption(trackID: trackID, startFrame: 28, endFrame: 43, text: "the complete thought.")
        let omittedPassage = Caption(trackID: trackID, startFrame: 100, endFrame: 125, text: "A middle passage outside this context sample.")
        let final = Caption(trackID: trackID, startFrame: 200, endFrame: 225, text: "The final thought is still represented.")
        fixture.project.captions = [first, continuation, omittedPassage, final]

        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the story clearly.", in: fixture.project, maximumCaptionCues: 3
        )

        #expect(request.omittedTranscriptCueCount == 1)
        #expect(request.beats.map(\.captionIDs) == [[first.id, continuation.id], [final.id]])
        #expect(request.beats.first?.transcript == "The first part is the complete thought.")

        let plan = ProjectEditorialPlan(
            intent: "Use complete statements.", summary: "Keep each selected passage intact.",
            primaryAssetID: fixture.interviewAssetID, orderedBeatIDs: request.beats.map(\.id)
        )
        let compiled = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)

        #expect(compiled.captions.map(\.text) == [first.text, continuation.text, final.text])
        #expect(compiled.durationFrames == 58)
        #expect(compiled.clips.first(where: { $0.trackID == fixture.videoTrackID })?.durationFrames == 33)
    }

    @Test
    func fastPlanningBudgetReportsOmissionsAndPreservesBriefAnchors() async throws {
        var fixture = makeFixture()
        let trackID = fixture.project.captionTrack!.id
        let openingID = UUID()
        let closingID = UUID()
        fixture.project.captions = (0..<100).map { index in
            let text: String
            if index == 50 {
                text = "The brake pad dispute made the customer furious."
            } else if index == 99 {
                text = "Our business is built on trust."
            } else {
                text = "Supporting passage number \(index) explains the workshop process."
            }
            return Caption(
                id: index == 50 ? openingID : index == 99 ? closingID : UUID(),
                trackID: trackID, startFrame: Int64(index * 300), endFrame: Int64(index * 300 + 50),
                text: text
            )
        }
        let brief = "Begin with the brake pad dispute. End on the business built on trust."
        var request = try ProjectEditorialContextBuilder.request(for: brief, in: fixture.project)
        request.beats = (0..<100).map { index in
            let id = index == 50 ? openingID : index == 99 ? closingID : UUID()
            let text = index == 50
                ? "The brake pad dispute made the customer furious."
                : index == 99
                    ? "Our business is built on trust."
                    : "Passage \(index) contributes unique evidence about topic \(index) in this interview."
            let start = Double(index * 12)
            return ProjectEditorialBeatContext(
                id: id, captionIDs: [id], startSeconds: start, endSeconds: start + 2,
                cueCount: 1, isImportant: false, transcript: text
            )
        }
        #expect(request.beats.count == 100)

        let fast = LocalAIPlanningOptions(qualityPreset: .fast)
        let fastBudget = fast.budget(hardware: .current)
        let bounded = OllamaCreativePlanProvider.boundedBeats(
            request.beats, limit: fastBudget.maximumBeats, preserving: [openingID, closingID]
        )
        #expect(bounded.count == fastBudget.maximumBeats)
        #expect(bounded.contains(where: { $0.id == openingID }))
        #expect(bounded.contains(where: { $0.id == closingID }))

        let tokens = Dictionary(uniqueKeysWithValues: bounded.enumerated().map {
            ($0.element.id, String(format: "B%03d", $0.offset + 1))
        })
        let openingToken = try #require(tokens[openingID])
        let closingToken = try #require(tokens[closingID])
        let ranks = Dictionary(uniqueKeysWithValues: bounded.compactMap { beat -> (String, Int)? in
            guard beat.id != openingID, beat.id != closingID, let token = tokens[beat.id] else { return nil }
            return (token, 0)
        })
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Open on the customer dispute and resolve on trust.",
            "summary": "The brake pad dispute opens the interview, and the business's trust commitment gives the story a clear ending.",
            "primaryAssetID": "A001",
            "openingBeatID": openingToken,
            "candidateRanks": ranks,
            "closingBeatIDs": [closingToken]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model", options: fast)

        #expect(plan.orderedBeatIDs == [openingID, closingID])
        #expect(plan.planningWarnings?.contains(where: {
            $0.contains("evaluated 36 of 100 complete transcript passages; 64 were outside the AI context")
        }) == true)
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        let outlineBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(outlineBody["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let openingSchema = try #require(properties["openingBeatID"] as? [String: Any])
        #expect(openingSchema["enum"] as? [String] == [openingToken])
        let closingSchema = try #require(properties["closingBeatIDs"] as? [String: Any])
        #expect(closingSchema["const"] as? [String] == [closingToken])
        let messages = try #require(outlineBody["messages"] as? [[String: Any]])
        let prompt = messages.last?["content"] as? String ?? ""
        #expect(prompt.contains("The brake pad dispute made the customer furious."))
        #expect(prompt.contains("Our business is built on trust."))
    }

    @Test
    func compiledPlanRejectsStaleProjectAndOutOfContextBeat() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)
        let plan = ProjectEditorialPlan(
            intent: "Use the interview.",
            summary: "Keep all three beats in source order.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID]
        )
        var editedSource = fixture.project
        editedSource.name = "Renamed during planning"
        #expect(throws: ProjectEditorialPlanError.staleProject) {
            try ProjectEditorialPlanCompiler.compile(plan, for: request, in: editedSource)
        }
        let forgedBeat = ProjectEditorialPlan(
            intent: plan.intent,
            summary: plan.summary,
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [UUID()]
        )
        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialPlanCompiler.compile(forgedBeat, for: request, in: fixture.project)
        }
    }

    @Test
    func compilerRejectsBrollOnInterviewSourceAndInvalidRanges() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the story.", in: fixture.project,
            footageSegments: [fixture.interviewSegment]
        )
        let badPlacement = ProjectBrollPlacement(
            segmentID: fixture.interviewSegment.id,
            anchorBeatID: fixture.firstCaptionID,
            rationale: "Use the interview as its own cutaway."
        )
        let plan = ProjectEditorialPlan(
            intent: "Reorder.",
            summary: "This should be refused safely.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID],
            brollPlacements: [badPlacement]
        )
        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
        }
        #expect(fixture.project.clips.isEmpty)
    }

    @Test
    func compilerRejectsAnUnrelatedCutawayEvenWhenItsRationaleSoundsPlausible() throws {
        let fixture = makeFixture()
        var unrelated = fixture.brollSegment
        unrelated.context.visualLabels = [ProjectVisualLabel(name: "headphones", confidence: 0.96)]
        unrelated.context.visualSuggestion = ProjectVisualSuggestion(
            segmentID: unrelated.id,
            modelName: "local-vision",
            confidence: 0.99,
            summary: "A mechanic repairs a car outdoors."
        )
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the outdoor-work story.", in: fixture.project, footageSegments: [unrelated]
        )
        let plan = ProjectEditorialPlan(
            intent: "Tell the story clearly.",
            summary: "Select all complete thoughts and cover one cut with a contextual cutaway.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID],
            brollPlacements: [ProjectBrollPlacement(
                segmentID: unrelated.id,
                anchorBeatID: fixture.firstCaptionID,
                rationale: "A relevant visual break that supports the story."
            )]
        )

        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
        }
        #expect(ProjectBrollGrounding.isRelevant(
            visualLabels: [ProjectVisualLabel(name: "tire", confidence: 0.9)],
            to: "The car's wheel needs attention."
        ))
        #expect(!ProjectBrollGrounding.isRelevant(
            visualLabels: [ProjectVisualLabel(name: "car", confidence: 0.96)],
            to: "The car's brake pads need attention."
        ))
        #expect(!ProjectBrollGrounding.isRelevant(
            visualLabels: [ProjectVisualLabel(name: "headphones", confidence: 0.96)],
            to: "The car's brake pads need attention."
        ))
        #expect(!ProjectBrollGrounding.isRelevant(
            visualLabels: [
                ProjectVisualLabel(name: "people", confidence: 0.93),
                ProjectVisualLabel(name: "adult", confidence: 0.88)
            ],
            to: "People need a good mechanic and someone they can trust."
        ))
        #expect(!ProjectBrollGrounding.isRelevant(
            visualLabels: [ProjectVisualLabel(name: "person", confidence: 0.94)],
            to: "A customer needs advice about their car."
        ))
    }

    @Test
    func compilerRejectsMultipleCutawaysOnOneSelectedPassage() throws {
        let fixture = makeFixture()
        var secondSegment = fixture.brollSegment
        secondSegment.context.id = "second-outdoor-cutaway"
        secondSegment.sourceStartFrame = 0
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the outdoor-work story.", in: fixture.project,
            footageSegments: [fixture.brollSegment, secondSegment]
        )
        let plan = ProjectEditorialPlan(
            intent: "Keep the interview clear.",
            summary: "Use one relevant outdoor image over the first selected thought.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID],
            brollPlacements: [
                ProjectBrollPlacement(segmentID: fixture.brollSegment.id, anchorBeatID: fixture.firstCaptionID, rationale: "Show the exterior."),
                ProjectBrollPlacement(segmentID: secondSegment.id, anchorBeatID: fixture.firstCaptionID, rationale: "Show another exterior.")
            ]
        )

        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
        }
        #expect(fixture.project.clips.isEmpty)
    }

    @Test
    func groundedVisionActionsRetrieveAndValidateCutawayWhenObjectLabelsAreTooBroad() async throws {
        let fixture = makeFixture()
        var segment = fixture.brollSegment
        segment.context.visualLabels = [
            ProjectVisualLabel(name: "car", confidence: 0.96),
            ProjectVisualLabel(name: "workshop", confidence: 0.91)
        ]
        segment.context.visualSuggestion = ProjectVisualSuggestion(
            segmentID: segment.id,
            modelName: "installed-vision-model",
            confidence: 0.90,
            summary: "A mechanic checks a brake rotor beside a raised car.",
            subjects: ["mechanic", "brake rotor"],
            actions: ["inspecting the brake rotor"],
            shotComposition: "close-up"
        )
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a clear story about a brake repair.",
            in: fixture.project,
            footageSegments: [segment]
        )
        request.beats[0].transcript = "The brake pads were worn down against the rotor."

        #expect(!ProjectBrollGrounding.isRelevant(visualLabels: segment.context.visualLabels, to: request.beats[0].transcript))
        #expect(ProjectBrollGrounding.isRelevant(segment: segment.context, to: request.beats[0].transcript))
        #expect(ProjectMediaVisionAnalyzer.visualReviewCandidates(
            from: [segment], beats: request.beats, creativeBrief: request.creativeBrief
        ).map(\.id) == [segment.id])

        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Explain the customer concern and its resolution.",
            "summary": "The interview explains the brake wear, the customer's concern, and the repair outcome.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S001", "anchorBeatID": "B001",
                "rationale": "Cover the brake discussion with the observed brake inspection."
            ]],
            "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        #expect(plan.brollPlacements.map(\.segmentID) == [segment.id])
        #expect(plan.planningWarnings?.contains(where: { $0.contains("unverified") && $0.contains("local vision model") }) == true)
        let compiled = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
        #expect(compiled.clips.contains { $0.assetID == fixture.brollAssetID && $0.trackID != fixture.videoTrackID })
    }

    @Test
    func weakOrGenericVisionSuggestionsCannotGroundCutaways() {
        var context = ProjectEditorialSegmentContext(
            id: "shot-1", assetID: UUID(), sourceName: "Workshop shot",
            semanticDescription: "A workshop shot.", availableDurationSeconds: 3,
            visualLabels: [ProjectVisualLabel(name: "car", confidence: 0.96)]
        )
        let dialogue = "The brake pads were worn down against the rotor."
        context.visualSuggestion = ProjectVisualSuggestion(
            segmentID: context.id,
            modelName: "installed-vision-model",
            confidence: ProjectBrollGrounding.minimumVisionObservationConfidence - 0.01,
            summary: "Brake service in a workshop.",
            subjects: ["brake rotor"],
            actions: ["inspecting brake pads"]
        )
        #expect(!ProjectBrollGrounding.isRelevant(segment: context, to: dialogue))

        context.visualSuggestion = ProjectVisualSuggestion(
            segmentID: context.id,
            modelName: "installed-vision-model",
            confidence: 0.96,
            summary: "A person in a close-up shot.",
            subjects: ["mechanic"],
            actions: [],
            shotComposition: "close-up"
        )
        #expect(!ProjectBrollGrounding.isRelevant(segment: context, to: dialogue))
        #expect(!ProjectBrollGrounding.isRelevant(segment: context, to: "This business is built on trust."))

        context.visualSuggestion?.segmentID = "another-shot"
        #expect(!ProjectBrollGrounding.isRelevant(segment: context, to: dialogue))
    }

    @Test
    func contextDependentOpeningGetsTargetedCorrectionAndCanRemainLaterInStory() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell the story clearly.", in: fixture.project)
        request.beats[0].transcript = "So for that, even she said not to touch the vehicle, don't do anything, leave it there, I'm gonna come and pick it up."
        #expect(request.beats[0].mayBeginMidThought)
        #expect(request.beats[0].mayBeIncompleteOpening)
        #expect(ProjectEditorialContextBuilder.hasContextDependentOpening("So for that even she said not to touch the vehicle."))
        #expect(!ProjectEditorialContextBuilder.hasContextDependentOpening("So we opened the workshop early."))
        #expect(!ProjectEditorialContextBuilder.hasContextDependentOpening("So what happened next?"))
        #expect(ProjectEditorialContextBuilder.explicitlyRequestsOpeningLine(
            "Open with ‘So for that even she said not to touch’ exactly.",
            transcript: request.beats[0].transcript
        ))
        #expect(!ProjectEditorialContextBuilder.explicitlyRequestsOpeningLine(
            "Open with the interviewer's remembered example.",
            transcript: "And I remember there was some specific examples when you actually used the"
        ))

        let invalidOpening = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story clear.",
            "summary": "Select the three complete interview thoughts and keep a clear beginning and ending.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let correctedOpening = try responseJSON([
            "schemaVersion": 1,
            "intent": "Start from a complete point before the response.",
            "summary": "Begin with the complete second thought, retain the earlier connective passage as context, and finish on the final answer.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B002", "B001", "B003"]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [invalidOpening, correctedOpening, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs.first == fixture.secondCaptionID)
        #expect(plan.orderedBeatIDs.contains(fixture.firstCaptionID))
        let retryBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let retryMessages = try #require(retryBody["messages"] as? [[String: Any]])
        let retryPrompt = retryMessages.last?["content"] as? String ?? ""
        #expect(retryPrompt.contains("starts or ends mid-thought"))
        #expect(retryPrompt.contains("possibleIncompleteOpening"))
    }

    @Test
    func compilerUsesBoundedDefaultForOpeningTitleWhenSmallModelOmitsDuration() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)
        let plan = ProjectEditorialPlan(
            intent: "Tell the story.",
            summary: "Order the three transcript beats and add a short opening title.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID],
            openingTitleText: "Workroo"
        )
        let compiled = try ProjectEditorialPlanCompiler.compile(plan, for: request, in: fixture.project)
        #expect(compiled.titles?.first?.endFrame == 75)
    }

    @Test
    func wholeProjectContextIsBoundedAndOmitsLocalPaths() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "A carefully told profile.",
            in: fixture.project,
            visualProfiles: [ProjectMediaVisualProfile(
                assetID: fixture.brollAssetID,
                sampledFrameCount: 3,
                labels: [ProjectVisualLabel(name: "outdoor", confidence: 0.78)]
            )]
        )
        let encoded = [
            String(decoding: try JSONEncoder().encode(request.assets), as: UTF8.self),
            String(decoding: try JSONEncoder().encode(request.beats), as: UTF8.self),
            String(decoding: try JSONEncoder().encode(request.segments), as: UTF8.self)
        ].joined(separator: "\n")
        #expect(request.assets.count == 2)
        #expect(request.beats.count == 3)
        #expect(request.assets.first(where: { $0.assetID == fixture.brollAssetID })?.visualLabels.first?.name == "outdoor")
        #expect(!encoded.contains("/private/source"))
        #expect(encoded.contains("First thought about outdoor work."))
    }

    @Test
    func creativeBriefRuntimeRangeIsDetectedWithoutAcceptingModelTiming() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Create a 2–3-minute documentary from the interview.", in: fixture.project
        )
        #expect(request.requestedDuration?.minimumSeconds == 120)
        #expect(request.requestedDuration?.maximumSeconds == 180)
        #expect(request.beats.allSatisfy { abs($0.availableDurationSeconds - 1) < 0.000_001 })
    }

    @Test
    func ordinaryCreativeBriefDurationPhrasesAreRecognized() {
        let cases: [(String, Double, Double)] = [
            ("Make a one-minute reel from these clips.", 54, 60),
            ("Please make it around 90 seconds for social media.", 81, 99),
            ("Keep the finished video under two minutes.", 1, 120),
            ("Make a 1 minute 30 second trailer.", 81, 90),
            ("Cut it to 2:30 for the launch video.", 135, 150),
            ("Make me a one minute and thirty second trailer.", 81, 90),
            ("Create a video between one and two minutes long.", 60, 120),
            ("I need a 90-second highlight.", 81, 90)
        ]

        for (brief, minimum, maximum) in cases {
            let target = ProjectEditorialContextBuilder.requestedDuration(in: brief)
            #expect(target.map { abs($0.minimumSeconds - minimum) < 0.000_001 } == true, "Unexpected minimum for: \(brief)")
            #expect(target.map { abs($0.maximumSeconds - maximum) < 0.000_001 } == true, "Unexpected maximum for: \(brief)")
        }
    }

    @Test
    func durationTargetAcceptsOnlySubNanosecondBoundaryNoise() {
        let target = ProjectEditorialDurationTarget(minimumSeconds: 2, maximumSeconds: 4)
        #expect(target.contains(1.999_999_999_5))
        #expect(target.contains(4.000_000_000_5))
        #expect(!target.contains(1.999_999))
        #expect(!target.contains(4.000_001))
    }

    @Test
    func editorialBeatBuilderGroupsCompactStatementsAndRepairsDanglingCueEdges() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 20, text: "The customer can read this."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 20, endFrame: 40, text: "The mechanic explained the next step."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 50, endFrame: 70, text: "We invited her to look at the"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 80, endFrame: 105, text: "inspection together.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)

        #expect(request.beats.count == 1)
        #expect(request.beats[0].transcript == "The customer can read this. The mechanic explained the next step. We invited her to look at the inspection together.")
        #expect(request.beats[0].cueCount == 4)
    }

    @Test
    func editorialBeatBuilderSeparatesPunctuatedLowercaseLeadInFromFollowingThought() throws {
        var fixture = makeFixture()
        let falseStart = Caption(
            trackID: fixture.project.captionTrack!.id,
            startFrame: 0,
            endFrame: 60,
            text: "test, then they will actually read this.",
            transcriptionConfidence: 0.40,
            minimumTranscriptionConfidence: 0.08
        )
        let brakePadCaptions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 60, endFrame: 122, text: "So replacing the brake pad, as soon as I"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 122, endFrame: 161, text: "ran her, and when I said that the brake"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 161, endFrame: 237, text: "pad is going to be replaced, she was furious about it.")
        ]
        fixture.project.captions = [falseStart] + brakePadCaptions
        fixture.project.clips = [TimelineClip(
            assetID: fixture.interviewAssetID,
            trackID: fixture.videoTrackID,
            timelineStartFrame: 0,
            durationFrames: 250
        )]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell a clear story about earning trust.", in: fixture.project)

        #expect(request.beats.count == 2)
        #expect(request.beats[0].captionIDs == [falseStart.id])
        #expect(request.beats[0].transcript == falseStart.text)
        #expect(request.beats[1].captionIDs == brakePadCaptions.map(\.id))
        #expect(request.beats[1].transcript == brakePadCaptions.map(\.text).joined(separator: " "))

        // The selected later thought remains a legal unit even though its first
        // caption touches the omitted fragment in source time.
        let selectedPassages = try EditEngine.transcriptAssemblyPassageIDs(
            in: fixture.project,
            captionIDs: Set(request.beats[1].captionIDs)
        )
        #expect(selectedPassages == [brakePadCaptions.map(\.id)])
    }

    @Test
    func editorialBeatBuilderKeepsUnfinishedThoughtsTogetherPastCompactPassageLimit() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 180, text: "We ended up"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 180, endFrame: 240, text: "having a conversation about the work,"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 240, endFrame: 350, text: "which helped us understand the issue."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 360, endFrame: 410, text: "That helped later.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)

        #expect(request.beats.count == 2)
        #expect(request.beats[0].transcript == "We ended up having a conversation about the work, which helped us understand the issue.")
        #expect(request.beats[0].cueCount == 3)
        #expect(request.beats[1].transcript == "That helped later.")
    }

    @Test
    func editorialBeatBuilderKeepsUnfinishedThoughtAcrossNaturalPause() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 50, text: "So we ran the workshop the first time"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 95, endFrame: 400, text: "and found the repair records were hard to search.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Explain how the process changed.", in: fixture.project)

        #expect(request.beats.count == 1)
        #expect(request.beats[0].cueCount == 2)
        #expect(request.beats[0].transcript == "So we ran the workshop the first time and found the repair records were hard to search.")
        #expect(request.beats[0].mayEndMidThought == false)
    }

    @Test
    func editorialBeatsDoNotSplitSourceContiguousAssemblyPassages() throws {
        var fixture = makeFixture()
        fixture.project.clips = [TimelineClip(
            assetID: fixture.interviewAssetID,
            trackID: fixture.videoTrackID,
            timelineStartFrame: 0,
            durationFrames: 750
        )]
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 180, text: "The first complete statement explains the customer's concern."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 180, endFrame: 400, text: "The second complete statement gives the workshop's answer."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 410, endFrame: 460, text: "A separate short conclusion.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)
        let selectedCaptionIDs = Set(request.beats.flatMap(\.captionIDs))
        let safePassages = try EditEngine.transcriptAssemblyPassageIDs(
            in: fixture.project,
            captionIDs: selectedCaptionIDs
        )

        #expect(request.beats.count == 2)
        #expect(request.beats[0].cueCount == 2)
        #expect(request.beats[0].availableDurationSeconds == 16)
        #expect(safePassages == request.beats.map(\.captionIDs))
    }

    @Test
    func editorialBeatDurationIncludesRetainedSourceGapBetweenCaptionCues() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 25, text: "Because we can"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 50, endFrame: 75, text: "explain every step clearly.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)

        #expect(request.beats.count == 1)
        #expect(abs(request.beats[0].availableDurationSeconds - 3) < 0.000_001)
        #expect(abs(request.beats[0].endSeconds - request.beats[0].startSeconds - 3) < 0.000_001)
    }

    @Test
    func editorialBeatMarksGenericIntroductionsConclusionsAndRepeatedStatements() throws {
        var fixture = makeFixture()
        let repeated = "This complete explanation helps every person understand the process and the important next step."
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 60, text: "Hello everyone, I am Alex."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 80, endFrame: 150, text: repeated),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 180, endFrame: 250, text: repeated),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 280, endFrame: 340, text: "Thanks for watching.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Make a short profile.", in: fixture.project)

        #expect(request.beats.count == 4)
        #expect(request.beats[0].isGreetingOrIntroduction)
        #expect(!request.beats[1].isRepeatedStatement)
        #expect(request.beats[2].isRepeatedStatement)
        #expect(request.beats[3].isConclusionOrFarewell)
    }

    @Test
    func editorialBeatBuilderReportsMeasuredPausesAndPossibleIncompleteEndings() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 25, text: "We needed a clear process."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 50, endFrame: 70, text: "So the customer needed to"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 90, endFrame: 110, text: "look at the")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Explain the process.", in: fixture.project)

        #expect(request.beats.count == 2)
        #expect(request.beats[0].speechPauseBeforeSeconds == nil)
        #expect(abs((request.beats[1].speechPauseBeforeSeconds ?? 0) - 1.0) < 0.001)
        #expect(request.beats[1].transcript == "So the customer needed to look at the")
        #expect(request.beats[1].mayEndMidThought)
    }

    @Test
    func runtimeOptimizerPreservesProtectedAnchorsAndNarrativeOrder() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 50, text: "A supported opening statement."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 70, endFrame: 120, text: "A complete middle detail."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 140, endFrame: 190, text: "A supported closing statement.")
        ]
        var request = try ProjectEditorialContextBuilder.request(for: "Tell a four-second story.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 4, maximumSeconds: 4)
        let ids = request.beats.map(\.id)

        let selected = try ProjectEditorialRuntimeOptimizer.select(
            orderedBeatIDs: ids,
            requiredBeatIDs: Set([ids[0], ids[2]]),
            request: request
        )

        #expect(selected == [ids[0], ids[2]])
        #expect(abs(selected.compactMap { id in request.beats.first(where: { $0.id == id })?.availableDurationSeconds }.reduce(0, +) - 4) < 0.000_001)
    }

    @Test
    func runtimeOptimizerPrefersFewerCompletePassagesOverMicroCuts() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell the story in twenty seconds.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 20, maximumSeconds: 20)
        let template = try #require(request.beats.first)
        request.beats = (0..<14).map { index in
            var beat = template
            beat.id = UUID()
            beat.captionIDs = [UUID()]
            beat.transcript = "A complete passage about the customer's experience."
            beat.transcriptionConfidence = 0.5
            beat.minimumWordTranscriptionConfidence = nil
            beat.isImportant = false
            beat.isRepeatedStatement = false
            beat.editorialDurationSeconds = index < 10 ? 2 : 5
            beat.startSeconds = Double(index * 10)
            beat.endSeconds = beat.startSeconds + beat.availableDurationSeconds
            return beat
        }

        let selected = try ProjectEditorialRuntimeOptimizer.select(
            orderedBeatIDs: request.beats.map(\.id), request: request
        )
        let selectedBeats = selected.compactMap { id in request.beats.first(where: { $0.id == id }) }

        #expect(selectedBeats.count == 4)
        #expect(selectedBeats.allSatisfy { $0.availableDurationSeconds == 5 })
        #expect(selectedBeats.reduce(0) { $0 + $1.availableDurationSeconds } == 20)
    }

    @Test
    func runtimeOptimizerRejectsPoolsThatCannotMeetTheExactRange() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 5, maximumSeconds: 5)

        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialRuntimeOptimizer.select(
                orderedBeatIDs: request.beats.map(\.id), request: request
            )
        }
    }

    @Test
    func reviewerCorrectionWithUnreachableRuntimeGetsTargetedRetry() async throws {
        let fixture = makeFixture()
        var project = fixture.project
        project.captions = [
            Caption(trackID: project.captionTrack!.id, startFrame: 0, endFrame: 25, text: "First complete thought."),
            Caption(trackID: project.captionTrack!.id, startFrame: 75, endFrame: 100, text: "Second complete thought."),
            Caption(trackID: project.captionTrack!.id, startFrame: 150, endFrame: 175, text: "Third complete thought."),
            Caption(trackID: project.captionTrack!.id, startFrame: 225, endFrame: 250, text: "Fourth complete thought."),
            Caption(trackID: project.captionTrack!.id, startFrame: 300, endFrame: 325, text: "Fifth complete thought.")
        ]
        var request = try ProjectEditorialContextBuilder.request(for: "Tell the story in 3 to 4 seconds.", in: project)
        #expect(request.beats.count == 5)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 4)
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use a clear sequence of complete thoughts.",
            "summary": "The five complete interview thoughts provide enough material for a short story with a simple beginning and ending.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "candidateRanks": ["B001": 1, "B002": 2, "B003": 3, "B004": 4, "B005": 5],
            "closingBeatIDs": []
        ])
        let audit = try responseJSON(["issues": [[
            "beatID": "B002", "category": "redundant", "reason": "This passage repeats the neighboring point."
        ]]])
        let tooShortCorrection = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the clearest moment.",
            "summary": "Use one clear interview moment and remove the other available passages from the short cut.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "candidateRanks": ["B001": 1, "B003": 0, "B004": 0, "B005": 0],
            "closingBeatIDs": []
        ])
        let reachableCorrection = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep enough complete moments to tell the short story.",
            "summary": "Use four distinct complete interview thoughts so the short cut has enough material and a clear progression.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "candidateRanks": ["B001": 1, "B003": 2, "B004": 3, "B005": 4],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        let review = try JSONEncoder().encode(ProjectEditorialReview(strengths: [], risks: []))
        ProjectEditorialURLProtocol.configure(contents: [
            outline, audit, tooShortCorrection, reachableCorrection, finishing, String(decoding: review, as: UTF8.self)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .maximumQuality)
        )

        #expect(plan.orderedBeatIDs.count == 3)
        #expect(abs(plan.orderedBeatIDs.compactMap { id in request.beats.first(where: { $0.id == id })?.availableDurationSeconds }.reduce(0, +) - 3) < 0.000_001)
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 6)
        let correctionRequest = try #require(try JSONSerialization.jsonObject(with: captured[3]) as? [String: Any])
        let messages = try #require(correctionRequest["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("cannot reach the requested runtime"))
        #expect(correction.contains("maximum available duration is 1.00 seconds"))
        #expect(correction.contains("Return a broad narrative sequence with enough complete material"))
    }

    @Test
    func editorialBeatCarriesAvailableTranscriptionConfidence() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(
                trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 40,
                text: "We checked the repair.", transcriptionConfidence: 0.73,
                minimumTranscriptionConfidence: 0.12
            )
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)

        #expect(request.beats.first?.transcriptionConfidence == 0.73)
        #expect(request.beats.first?.minimumWordTranscriptionConfidence == 0.12)
    }

    @Test
    func veryLowWordConfidenceTriggersOnlyATargetedOutlineRetry() async throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(
                id: fixture.firstCaptionID, trackID: fixture.project.captionTrack!.id,
                startFrame: 10, endFrame: 35, text: "An uncertain phrase from the interview.",
                transcriptionConfidence: 0.71, minimumTranscriptionConfidence: 0.08
            ),
            Caption(
                id: fixture.secondCaptionID, trackID: fixture.project.captionTrack!.id,
                startFrame: 50, endFrame: 75, text: "A clear explanation of the customer's experience.",
                transcriptionConfidence: 0.92, minimumTranscriptionConfidence: 0.76
            ),
            Caption(
                id: fixture.thirdCaptionID, trackID: fixture.project.captionTrack!.id,
                startFrame: 90, endFrame: 115, text: "The complete idea ends with a thoughtful conclusion.",
                transcriptionConfidence: 0.94, minimumTranscriptionConfidence: 0.81
            )
        ]
        var request = try ProjectEditorialContextBuilder.request(for: "Tell the interview story.", in: fixture.project)
        request.omittedTranscriptCueCount = 2
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 2, maximumSeconds: 4)
        let initial = try responseJSON([
            "schemaVersion": 1,
            "intent": "Trace the conversation through its main idea.",
            "summary": "Start with the uncertain interview phrase, then use the two clearer complete thoughts to reach a useful conclusion.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let corrected = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the clearer interview evidence.",
            "summary": "Use the clear explanation and complete closing thought to make a concise, well-supported interview cut.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B002", "B003"]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [initial, corrected, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "arbitrary-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        #expect(plan.orderedBeatIDs == [fixture.secondCaptionID, fixture.thirdCaptionID])
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let schema = try #require(retry["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let candidateRanks = try #require(properties["candidateRanks"] as? [String: Any])
        let rankProperties = try #require(candidateRanks["properties"] as? [String: Any])
        #expect(Set(rankProperties.keys) == Set(["B002", "B003"]))
        #expect(candidateRanks["required"] as? [String] == ["B002", "B003"])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("not offered as eligible candidates"))
        #expect(correction.contains("B001"))
        #expect(!correction.contains("An uncertain phrase from the interview."))
        #expect(!correction.contains("above the 4-second maximum"))
        let initialRequestBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let initialSchema = try #require(initialRequestBody["format"] as? [String: Any])
        let initialProperties = try #require(initialSchema["properties"] as? [String: Any])
        let initialRanks = try #require(initialProperties["candidateRanks"] as? [String: Any])
        #expect(Set((initialRanks["properties"] as? [String: Any] ?? [:]).keys) == Set(["B002", "B003"]))
        let initialMessages = try #require(initialRequestBody["messages"] as? [[String: Any]])
        let initialPrompt = (initialMessages.last?["content"] as? String) ?? ""
        #expect(!initialPrompt.contains("An uncertain phrase from the interview."))
        #expect(plan.planningWarnings?.contains(where: { $0.contains("withheld 1 transcript passage") }) == true)
        #expect(plan.planningWarnings?.contains(where: {
            $0.contains("left 2 transcript cue(s) out of the AI context as complete passages")
        }) == true)
    }

    @Test
    func onePassNarrativePoolUsesDeterministicRuntimeSelection() async throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 50, text: "The opening idea is complete."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 70, endFrame: 120, text: "A supporting detail is clear."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 140, endFrame: 190, text: "The final thought resolves the story.")
        ]
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a concise story in 3 to 4 seconds.", in: fixture.project
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 4)
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Choose a clear, complete story sequence.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "candidateRanks": ["B001": 1, "B002": 2, "B003": 3],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request, model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        #expect(plan.orderedBeatIDs == Array(request.beats.prefix(2).map { $0.id }))
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        let outlineBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(outlineBody["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let ranks = try #require(properties["candidateRanks"] as? [String: Any])
        let rankProperties = try #require(ranks["properties"] as? [String: Any])
        #expect(Set(rankProperties.keys) == Set(["B001", "B002", "B003"]))
        #expect(ranks["required"] as? [String] == ["B001", "B002", "B003"])
        #expect((rankProperties["B001"] as? [String: Any])?["minimum"] as? Int == 0)
        #expect((rankProperties["B001"] as? [String: Any])?["maximum"] as? Int == 3)
        let messages = try #require(outlineBody["messages"] as? [[String: Any]])
        let prompt = messages.last?["content"] as? String ?? ""
        #expect(prompt.contains("candidateRanks"))
        #expect(prompt.contains("Each supplied candidate ID appears as exactly one object key"))
        #expect(prompt.contains("Framewise deterministically keeps the strongest-ranked candidates"))
        #expect(prompt.contains("then chooses an exact-runtime subsequence"))
        #expect(!prompt.contains("Framewise will ask for additional unique passages"))
    }

    @Test
    func runtimeValidationTreatsSupportedOpeningCandidatesAsAlternatives() async throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(
                trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 25,
                text: "The brake-pad misunderstanding caused the customer's furious reaction."
            ),
            Caption(
                trackID: fixture.project.captionTrack!.id, startFrame: 100, endFrame: 125,
                text: "The customer's furious reaction followed the brake-pad misunderstanding."
            ),
            Caption(
                trackID: fixture.project.captionTrack!.id, startFrame: 200, endFrame: 225,
                text: "Clear progress updates help customers understand the work."
            ),
            Caption(
                trackID: fixture.project.captionTrack!.id, startFrame: 300, endFrame: 325,
                text: "Trust is essential when a customer chooses a mechanic."
            ),
            Caption(
                trackID: fixture.project.captionTrack!.id, startFrame: 400, endFrame: 425,
                text: "Honest advice helps people find a mechanic they trust."
            )
        ]
        var request = try ProjectEditorialContextBuilder.request(
            for: "Open with the brake-pad misunderstanding and the customer's reaction. Tell a concise story in 3 to 4 seconds.",
            in: fixture.project
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 4)

        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Open on the customer's reaction, then show why clear communication builds trust.",
            "summary": "Begin with the brake-pad misunderstanding and the customer's reaction, then connect clearer service updates to the trust customers place in a mechanic.",
            "primaryAssetID": "A001",
            "openingBeatID": "B002",
            "candidateRanks": ["B003": 1, "B004": 2, "B005": 3],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request, model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        #expect(plan.orderedBeatIDs.first == request.beats[1].id)
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        let body = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(body["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let opening = try #require(properties["openingBeatID"] as? [String: Any])
        #expect(opening["enum"] as? [String] == ["B001", "B002"])
        let ranks = try #require(properties["candidateRanks"] as? [String: Any])
        #expect(Set((ranks["properties"] as? [String: Any] ?? [:]).keys) == Set(["B003", "B004", "B005"]))
    }

    @Test
    func editorialBeatCatalogOmitsOnlyUnmarkedMicroAcknowledgements() throws {
        var fixture = makeFixture()
        let acknowledgementID = UUID()
        let shortMeaningfulLineID = UUID()
        let shortQuestionID = UUID()
        let markedShortLineID = UUID()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 40, text: "We checked the repair."),
            Caption(id: acknowledgementID, trackID: fixture.project.captionTrack!.id, startFrame: 40, endFrame: 48, text: "Yeah."),
            Caption(id: shortMeaningfulLineID, trackID: fixture.project.captionTrack!.id, startFrame: 60, endFrame: 70, text: "All good."),
            Caption(id: shortQuestionID, trackID: fixture.project.captionTrack!.id, startFrame: 72, endFrame: 78, text: "Right?"),
            Caption(id: markedShortLineID, trackID: fixture.project.captionTrack!.id, startFrame: 80, endFrame: 88, text: "Yes.", isImportant: true),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 100, endFrame: 130, text: "Then we explained the next step.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)

        #expect(request.beats.map(\.transcript) == ["We checked the repair.", "All good.", "Right?", "Yes.", "Then we explained the next step."])
        #expect(request.beats.contains(where: { $0.captionIDs.contains(markedShortLineID) }))
        #expect(request.beats.contains(where: { $0.captionIDs.contains(shortMeaningfulLineID) }))
        #expect(request.beats.contains(where: { $0.captionIDs.contains(shortQuestionID) }))
        #expect(!request.beats.contains(where: { $0.captionIDs.contains(acknowledgementID) }))
    }

    @Test
    func explicitBriefOpeningAndClosingAnchorsAreCheckedAgainstTranscriptAndRetried() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Open with the brake-pad misunderstanding and the customer's reaction, but preserve context. Close on the idea that a business is built on trust and the value of a good mechanic.",
            in: fixture.project
        )
        request.beats[0].transcript = "The brake pads had been replaced before. The customer was furious and accused me of being a thief."
        request.beats[1].transcript = "This business is pretty much built on trust."
        request.beats[2].transcript = "I would say, you have a good mechanic."

        let unsupportedAnchors = try responseJSON([
            "schemaVersion": 1,
            "intent": "Explain a simple workshop service link.",
            "summary": "This cut starts with the service link and ends on the earlier customer complaint, leaving out the requested final theme.",
            "primaryAssetID": "A001",
            "openingBeatID": "B002",
            "orderedBeatIDs": [],
            "closingBeatIDs": ["B001"]
        ])
        let supportedAnchors = try responseJSON([
            "schemaVersion": 1,
            "intent": "Trace a customer misunderstanding into a lasting commitment to trust.",
            "summary": "A disputed brake-pad recommendation made one mechanic feel like a thief, prompting clearer communication and a business built on trust.",
            "primaryAssetID": "A001",
            "openingBeatID": "B001",
            "orderedBeatIDs": [],
            "closingBeatIDs": ["B002", "B003"]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [unsupportedAnchors, supportedAnchors, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID])
        let firstRequest = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let firstMessages = try #require(firstRequest["messages"] as? [[String: Any]])
        let initialPrompt = firstMessages.last?["content"] as? String ?? ""
        #expect(initialPrompt.contains("closingBeatIDs"))
        let initialSchema = try #require(firstRequest["format"] as? [String: Any])
        let initialProperties = try #require(initialSchema["properties"] as? [String: Any])
        let primaryAssetSchema = try #require(initialProperties["primaryAssetID"] as? [String: Any])
        #expect(primaryAssetSchema["enum"] as? [String] == ["A001", "A002"])
        let allowedOpening = try #require(initialProperties["openingBeatID"] as? [String: Any])
        #expect(allowedOpening["enum"] as? [String] == ["B001"])
        let closingSchema = try #require(initialProperties["closingBeatIDs"] as? [String: Any])
        #expect(closingSchema["const"] as? [String] == ["B002", "B003"])
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("openingBeatID selected unsupported beat B002"))
        #expect(correction.contains("unsupported beat B002"))
        #expect(correction.contains("brake-pad misunderstanding"))
        #expect(correction.contains("B002"))
    }

    @Test
    func lowConfidenceBriefAnchorIsNotForcedIntoTheOpening() async throws {
        let fixture = makeFixture()
        var project = fixture.project
        project.captions = [
            Caption(
                trackID: project.captionTrack!.id, startFrame: 0, endFrame: 25,
                text: "The brake-pad misunderstanding left the customer furious.",
                transcriptionConfidence: 0.41, minimumTranscriptionConfidence: 0.08
            ),
            Caption(
                trackID: project.captionTrack!.id, startFrame: 75, endFrame: 100,
                text: "Clear explanations help customers understand the work.",
                transcriptionConfidence: 0.91, minimumTranscriptionConfidence: 0.82
            ),
            Caption(
                trackID: project.captionTrack!.id, startFrame: 150, endFrame: 175,
                text: "Trust grows when the workshop communicates clearly.",
                transcriptionConfidence: 0.93, minimumTranscriptionConfidence: 0.84
            )
        ]
        let request = try ProjectEditorialContextBuilder.request(
            for: "Open with the brake-pad misunderstanding, but keep the cut grounded and concise.",
            in: project
        )
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use clear evidence to establish the workshop's customer communication.",
            "summary": "The clearer passages explain why communication matters and conclude that trust grows when the workshop shares useful information.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "candidateRanks": ["B002": 1, "B003": 2],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        #expect(plan.orderedBeatIDs == Array(request.beats.dropFirst().map(\.id)))
        #expect(plan.planningWarnings?.contains(where: { $0.contains("requested opening anchor appears only in transcript passages that are incomplete or uncertain") }) == true)
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        let body = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(body["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let openingSchema = try #require(properties["openingBeatID"] as? [String: Any])
        #expect(openingSchema["type"] as? String == "null")
        let ranks = try #require(properties["candidateRanks"] as? [String: Any])
        #expect(Set((ranks["properties"] as? [String: Any] ?? [:]).keys) == Set(["B002", "B003"]))
        let messages = try #require(body["messages"] as? [[String: Any]])
        let prompt = messages.last?["content"] as? String ?? ""
        #expect(!prompt.contains("The brake-pad misunderstanding left the customer furious."))
    }

    @Test
    func reliableButIncompleteBriefOpeningIsSurfacedForReview() async throws {
        let fixture = makeFixture()
        var project = fixture.project
        project.captions = [
            Caption(
                trackID: project.captionTrack!.id, startFrame: 0, endFrame: 25,
                text: "So for the brake-pad misunderstanding, the customer was furious.",
                transcriptionConfidence: 0.95, minimumTranscriptionConfidence: 0.90
            ),
            Caption(
                trackID: project.captionTrack!.id, startFrame: 75, endFrame: 100,
                text: "Clear explanations help customers understand the work.",
                transcriptionConfidence: 0.91, minimumTranscriptionConfidence: 0.82
            ),
            Caption(
                trackID: project.captionTrack!.id, startFrame: 150, endFrame: 175,
                text: "Trust grows when the workshop communicates clearly.",
                transcriptionConfidence: 0.93, minimumTranscriptionConfidence: 0.84
            )
        ]
        let request = try ProjectEditorialContextBuilder.request(
            for: "Open with the brake-pad misunderstanding, but keep the cut grounded and concise.",
            in: project
        )
        #expect(request.beats[0].mayBeIncompleteOpening)
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use clear evidence to establish the workshop's customer communication.",
            "summary": "The clearer passages explain why communication matters and conclude that trust grows when the workshop shares useful information.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "candidateRanks": ["B001": 0, "B002": 1, "B003": 2],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        #expect(plan.orderedBeatIDs == Array(request.beats.dropFirst().map(\.id)))
        #expect(plan.planningWarnings?.contains(where: {
            $0.contains("requested opening anchor appears only in transcript passages that are incomplete or uncertain")
        }) == true)
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        let initial = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(initial["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let openingSchema = try #require(properties["openingBeatID"] as? [String: Any])
        #expect(openingSchema["type"] as? String == "null")
    }

    @Test
    func existingVideoTimelineConstrainsPrimaryAssetToNull() async throws {
        var fixture = makeFixture()
        fixture.project.clips = [TimelineClip(
            assetID: fixture.interviewAssetID,
            trackID: fixture.project.videoTrack!.id,
            timelineStartFrame: 0,
            durationFrames: 125
        )]
        let request = try ProjectEditorialContextBuilder.request(for: "Keep the interview clear.", in: fixture.project)
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the existing interview foundation.",
            "summary": "Three complete interview thoughts preserve the current timeline and move from context toward a resolved ending.",
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001", "B002", "B003"],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        #expect(plan.primaryAssetID == nil)
        let initial = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(initial["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let primaryAssetSchema = try #require(properties["primaryAssetID"] as? [String: Any])
        #expect(primaryAssetSchema["type"] as? String == "null")
        let rankSchema = try #require(properties["candidateRanks"] as? [String: Any])
        #expect(rankSchema["type"] as? String == "object")
        #expect(rankSchema["additionalProperties"] as? Bool == false)
        #expect(rankSchema["required"] as? [String] == ["B001", "B002", "B003"])
    }

    @Test
    func repeatedOutlineBeatIsExcludedFromItsTargetedRetry() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell the short story.", in: fixture.project)
        let repeatedOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use distinct interview thoughts.",
            "summary": "Three selected thoughts establish the interview context, but the first passage was repeated.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001", "B001", "B002"],
            "closingBeatIDs": []
        ])
        let correctedOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use distinct interview thoughts.",
            "summary": "Two complete interview thoughts present the context and its practical consequence without repeating a passage.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B002", "B003"],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [repeatedOutline, correctedOutline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.secondCaptionID, fixture.thirdCaptionID])
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let schema = try #require(retry["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let candidateRanks = try #require(properties["candidateRanks"] as? [String: Any])
        #expect(candidateRanks["required"] as? [String] == ["B002", "B003"])
        #expect(Set((candidateRanks["properties"] as? [String: Any] ?? [:]).keys) == Set(["B002", "B003"]))
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("repeated transcript beat IDs"))
        #expect(correction.contains("These IDs repeated and are excluded: B001"))
    }

    @Test
    func shortNarrativeSummaryGetsAFieldSpecificTargetedCorrection() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(for: "Tell a concise story about the work.", in: fixture.project)
        let shortOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use the interview.",
            "summary": "Too short.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001", "B002", "B003"],
            "closingBeatIDs": []
        ])
        let correctedOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Use the interview.",
            "summary": "Three complete interview passages introduce the work, explain its value, and end with a reflective thought.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001", "B002", "B003"],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [shortOutline, correctedOutline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID])
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("summary must contain 45–700 non-whitespace characters"))
        #expect(correction.contains("the previous summary had 10"))
        #expect(correction.contains("fix the validation issue"))
    }

    @Test
    func explicitOpeningCannotBeSatisfiedByAGenericCustomerMention() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Open with the brake-pad misunderstanding and the customer's reaction.",
            in: fixture.project
        )
        request.beats[0].transcript = "A returning customer visited the workshop." // one generic shared term
        request.beats[1].transcript = "She was furious when I explained the brake pads had already been replaced."
        request.beats[1].transcriptionConfidence = 0.91
        request.beats[1].minimumWordTranscriptionConfidence = 0.82
        request.beats[2].transcript = "We invited her to inspect the vehicle together."

        let genericOpening = try responseJSON([
            "schemaVersion": 1,
            "intent": "Introduce the workshop relationship before the dispute.",
            "summary": "A returning customer visits the workshop before the mechanic describes a brake pad dispute and explains the vehicle together.",
            "primaryAssetID": "A001",
            "openingBeatID": "B001",
            "orderedBeatIDs": ["B003"]
        ])
        let anchoredOpening = try responseJSON([
            "schemaVersion": 1,
            "intent": "Open on the customer's reaction to the brake-pad recommendation.",
            "summary": "The customer's anger at the brake-pad recommendation leads the mechanic to invite a careful inspection together.",
            "primaryAssetID": "A001",
            "openingBeatID": "B002",
            "orderedBeatIDs": ["B003"],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [genericOpening, anchoredOpening, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.secondCaptionID, fixture.thirdCaptionID])
        let initial = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let initialSchema = try #require(initial["format"] as? [String: Any])
        let initialProperties = try #require(initialSchema["properties"] as? [String: Any])
        let openingIDSchema = try #require(initialProperties["openingBeatID"] as? [String: Any])
        #expect(openingIDSchema["enum"] as? [String] == ["B002"])
        let initialMessages = try #require(initial["messages"] as? [[String: Any]])
        let initialUser = initialMessages.last?["content"] as? String ?? ""
        #expect(initialUser.contains("\"confidence\":0.91"))
        #expect(initialUser.contains("\"minWordConfidence\":0.82"))
        #expect(!initialUser.contains("minimumWordTranscriptionConfidence"))
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let retrySchema = try #require(retry["format"] as? [String: Any])
        let retryProperties = try #require(retrySchema["properties"] as? [String: Any])
        let retryOpeningIDSchema = try #require(retryProperties["openingBeatID"] as? [String: Any])
        #expect(retryOpeningIDSchema["enum"] as? [String] == ["B002"])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("Strongest matching transcript evidence: B002"))
        #expect(correction.contains("unsupported beat B001"))
        #expect(correction.contains("A returning customer visited the workshop"))
    }

    @Test
    func explicitNarrativeAnchorsWorkForUnrelatedFootageAndVocabulary() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Open with the flooded basement and the family's response; close on the neighborhood rebuilding after the storm.",
            in: fixture.project
        )
        request.beats[0].transcript = "The basement flooded overnight and my family panicked when we saw the water."
        request.beats[1].transcript = "Our neighborhood is rebuilding, one house at a time."
        request.beats[2].transcript = "The storm was difficult for everyone."
        let wrong = try responseJSON([
            "schemaVersion": 1,
            "intent": "Move from the flood into recovery.",
            "summary": "The cut begins at the flood and ends on a general comment about the storm, leaving the neighborhood recovery unfinished.",
            "primaryAssetID": "A001",
            "openingBeatID": "B001",
            "orderedBeatIDs": ["B003"],
            "closingBeatIDs": ["B003"]
        ])
        let corrected = try responseJSON([
            "schemaVersion": 1,
            "intent": "Move from the flood's impact toward recovery.",
            "summary": "A family faces a flooded basement and a difficult storm, then sees its neighborhood begin to rebuild.",
            "primaryAssetID": "A001",
            "openingBeatID": "B001",
            "orderedBeatIDs": ["B003"],
            "closingBeatIDs": ["B002"]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [wrong, corrected, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.thirdCaptionID, fixture.secondCaptionID])
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("flooded basement"))
        #expect(correction.contains("neighborhood rebuilding"))
        #expect(correction.contains("B002"))
    }

    @Test
    func independentNarrativeReviewTriggersOnlyTargetedOutlineCorrection() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell a concise story about outdoor work.", in: fixture.project
        )
        let outline = { (ids: [String], summary: String) throws -> String in
            try responseJSON([
                "schemaVersion": 1,
                "intent": "Explain the central point with a clear progression.",
                "summary": summary,
                "primaryAssetID": "A001",
                "orderedBeatIDs": ids
            ])
        }
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        let review = try JSONEncoder().encode(ProjectEditorialReview(strengths: [], risks: []))
        ProjectEditorialURLProtocol.configure(contents: [
            try outline(["B001", "B002", "B003"], "Include every available statement before reaching the final point."),
            try responseJSON(["issues": [[
                "beatID": "B002", "category": "offBrief", "reason": "This passage leaves the brief's outdoor-work topic."
            ]]]),
            try outline(["B001", "B003"], "Keep the opening idea and the relevant conclusion as one concise story."),
            finishing,
            String(decoding: review, as: UTF8.self)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "model-picked-by-user",
            options: LocalAIPlanningOptions(qualityPreset: .maximumQuality)
        )
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 5)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.thirdCaptionID])

        let auditBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let auditSchema = try #require(auditBody["format"] as? [String: Any])
        let auditProperties = try #require(auditSchema["properties"] as? [String: Any])
        let issues = try #require(auditProperties["issues"] as? [String: Any])
        let issueProperties = try #require(issues["items"] as? [String: Any])
        let issueFields = try #require(issueProperties["properties"] as? [String: Any])
        let beatID = try #require(issueFields["beatID"] as? [String: Any])
        #expect(beatID["enum"] as? [String] == ["B001", "B002", "B003"])

        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let messages = try #require(correctionBody["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("B002"))
        #expect(correction.contains("complete transcript evidence"))
        #expect(correction.contains("calculate timestamps"))
        let correctionSchema = try #require(correctionBody["format"] as? [String: Any])
        let correctionProperties = try #require(correctionSchema["properties"] as? [String: Any])
        let candidateRanks = try #require(correctionProperties["candidateRanks"] as? [String: Any])
        let allowed = try #require(candidateRanks["properties"] as? [String: Any])
        #expect(Set(allowed.keys) == Set(["B001", "B003"]))
        #expect(!(candidateRanks["required"] as? [String] ?? []).contains("B002"))
        #expect(plan.planningWarnings?.first?.contains("independent narrative review flagged 1 passage") == true)
    }

    @Test
    func runtimeNarrativeReviewReplacesOnlyFlaggedBeatAndRetainsOtherStoryBeats() async throws {
        var fixture = makeFixture()
        let fourthCaptionID = UUID()
        let trackID = fixture.project.captionTrack!.id
        fixture.project.captions = [
            Caption(id: fixture.firstCaptionID, trackID: trackID, startFrame: 0, endFrame: 1_500, text: "The workshop has served this neighborhood for years."),
            Caption(id: fixture.secondCaptionID, trackID: trackID, startFrame: 1_501, endFrame: 3_000, text: "An unrelated passage about an old television."),
            Caption(id: fixture.thirdCaptionID, trackID: trackID, startFrame: 3_001, endFrame: 4_500, text: "Customers come back because they can trust the mechanic."),
            Caption(id: fourthCaptionID, trackID: trackID, startFrame: 4_501, endFrame: 6_000, text: "Clear progress photos help customers understand the repair.")
        ]
        var request = try ProjectEditorialContextBuilder.request(
            for: "Make a concise 2–3-minute profile of the workshop and how it builds customer trust.",
            in: fixture.project
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 120, maximumSeconds: 180)
        let initial = try responseJSON([
            "schemaVersion": 1,
            "intent": "Introduce the workshop, remove the irrelevant detour, and end on customer trust.",
            "summary": "Establish the local workshop, briefly leave the topic, then return to the trust customers place in the mechanic.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let audit = try responseJSON(["issues": [[
            "beatID": "B002", "category": "offBrief", "reason": "This television passage does not support the workshop profile."
        ]]])
        let replacement = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the workshop context and trust ending, replacing only the irrelevant passage with useful process detail.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001", "B004", "B003"],
            "closingBeatIDs": []
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        let review = try JSONEncoder().encode(ProjectEditorialReview(strengths: [], risks: []))
        ProjectEditorialURLProtocol.configure(contents: [
            initial,
            audit,
            replacement,
            finishing,
            String(decoding: review, as: UTF8.self)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "model-picked-by-user",
            options: LocalAIPlanningOptions(qualityPreset: .maximumQuality)
        )

        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 5)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fourthCaptionID, fixture.thirdCaptionID])
        #expect(plan.planningWarnings?.first?.contains("retaining the other selected story beats") == true)
        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let correctionSchema = try #require(correctionBody["format"] as? [String: Any])
        let correctionProperties = try #require(correctionSchema["properties"] as? [String: Any])
        let candidateRanks = try #require(correctionProperties["candidateRanks"] as? [String: Any])
        #expect(Set((candidateRanks["properties"] as? [String: Any] ?? [:]).keys) == Set(["B001", "B003", "B004"]))
        #expect(candidateRanks["required"] as? [String] == ["B001", "B003", "B004"])
        let messages = try #require(correctionBody["messages"] as? [[String: Any]])
        let correctionText = (messages.last?["content"] as? String) ?? ""
        #expect(correctionText.contains("The independent reviewer flagged B002 for replacement"))
        #expect(correctionText.contains("complete, transcript-supported passages"))
        #expect(correctionText.contains("The workshop has served this neighborhood for years."))
        #expect(!correctionText.contains("An unrelated passage about an old television."))
    }

    @Test
    func compilerRejectsNarrativeThatCannotMeetRequestedRuntime() throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Make a concise 1–2 second cut.", in: fixture.project
        )
        let tooLong = ProjectEditorialPlan(
            intent: "Use the whole interview.", summary: "Three passages exceed the requested runtime.",
            primaryAssetID: fixture.interviewAssetID,
            orderedBeatIDs: [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID]
        )
        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialPlanCompiler.compile(tooLong, for: request, in: fixture.project)
        }
    }

    @Test
    func runtimeTargetSetsBeatCountSchemaCapWithoutRemovingCandidateChoices() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Create a two-to-three-minute documentary.", in: fixture.project
        )
        let seed = try #require(request.beats.first)
        request.beats = (0..<44).map { index in
            var beat = seed
            beat.id = UUID()
            beat.transcript = "Editorial beat \(index + 1)"
            beat.startSeconds = Double(index) * 14
            beat.endSeconds = beat.startSeconds + 14
            beat.editorialDurationSeconds = 14
            return beat
        }

        #expect(OllamaCreativePlanProvider.maximumOutlineBeatCount(for: request, planningLimit: 180) == 14)
        #expect(OllamaCreativePlanProvider.minimumOutlineBeatCount(for: request, maximumBeats: 180) == 11)
        #expect(request.beats.count == 44)
    }

    @Test
    func footageCatalogueRejectsDuplicateIDsAndSourceRangesThatExceedMedia() throws {
        let fixture = makeFixture()
        let duplicate = fixture.brollSegment
        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialContextBuilder.request(
                for: "Tell the story.", in: fixture.project,
                footageSegments: [duplicate, duplicate]
            )
        }

        let outOfRange = ProjectEditorialFootageSegment(
            context: ProjectEditorialSegmentContext(
                id: "outside-source", assetID: fixture.brollAssetID, sourceName: "Outdoor cutaway",
                semanticDescription: "A bounded visual sample.", availableDurationSeconds: 0.4,
                visualLabels: []
            ),
            sourceStartFrame: 250,
            durationFrames: 10
        )
        #expect(throws: ProjectEditorialPlanError.self) {
            try ProjectEditorialContextBuilder.request(
                for: "Tell the story.", in: fixture.project,
                footageSegments: [outOfRange]
            )
        }
    }

    @Test
    func memoryPolicyChoosesLargestModelWithinConservativeBudget() {
        let models = [
            LocalAIModel(name: "small", sizeBytes: 2_000_000_000),
            LocalAIModel(name: "balanced", sizeBytes: 4_900_000_000),
            LocalAIModel(name: "large", sizeBytes: 9_800_000_000)
        ]
        #expect(LocalAIModelMemoryPolicy.recommendedModel(from: models, physicalMemoryBytes: 16_000_000_000)?.name == "balanced")
        #expect(LocalAIModelMemoryPolicy.recommendedModel(from: models, physicalMemoryBytes: 8_000_000_000)?.name == "small")
    }

    @Test
    func visionAnalysisUsesOrderedLocalFramesAndTargetsOnlyAnInvalidSegment() async throws {
        let valid = #"{"confidence":0.7,"summary":"A person stands beside a parked vehicle.","subjects":["person","vehicle"],"actions":[],"shotComposition":"wide shot","cameraMovement":"uncertain","lighting":"daylight","technicalQuality":"stable image","backgroundActivity":[]}"#
        ProjectEditorialURLProtocol.configure(contents: ["not-json", valid])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        let frames = [Data([1, 2]), Data([3, 4]), Data([5, 6])]

        let suggestion = try await provider.describeVisualSegment(
            segmentID: "S014",
            chronologicalFrames: frames,
            model: "small-local-vision",
            unloadAfterRequest: true
        )

        #expect(suggestion.segmentID == "S014")
        #expect(suggestion.modelName == "small-local-vision")
        #expect(suggestion.summary == "A person stands beside a parked vehicle.")
        #expect(suggestion.actions.isEmpty)
        let requests = ProjectEditorialURLProtocol.capturedRequests()
        #expect(requests.count == 2)
        let first = try #require(try JSONSerialization.jsonObject(with: requests[0]) as? [String: Any])
        let second = try #require(try JSONSerialization.jsonObject(with: requests[1]) as? [String: Any])
        #expect(first["keep_alive"] as? String == "0")
        #expect(second["keep_alive"] as? String == "0")
        #expect(first["think"] as? Bool == false)
        #expect(second["think"] as? Bool == false)
        let secondMessages = try #require(second["messages"] as? [[String: Any]])
        let userMessage = try #require(secondMessages.last)
        let imagePayloads = try #require(userMessage["images"] as? [String])
        #expect(imagePayloads == frames.map { $0.base64EncodedString() })
        #expect((userMessage["content"] as? String ?? "").contains("Targeted correction for this visual segment only"))
    }

    @Test
    func visionSuggestionRejectsPercentageConfidenceAfterOneTargetedRetry() async throws {
        let invalidPercent = #"{"confidence":90,"summary":"A workshop with parked vehicles.","subjects":["vehicles"],"actions":[],"shotComposition":"wide shot","cameraMovement":"uncertain","lighting":"overhead","technicalQuality":"clear","backgroundActivity":[]}"#
        let invalidRetry = #"{"confidence":95,"summary":"A workshop with parked vehicles.","subjects":["vehicles"],"actions":[],"shotComposition":"wide shot","cameraMovement":"uncertain","lighting":"overhead","technicalQuality":"clear","backgroundActivity":[]}"#
        ProjectEditorialURLProtocol.configure(contents: [invalidPercent, invalidRetry])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        var rejected = false
        do {
            _ = try await provider.describeVisualSegment(
                segmentID: "S002",
                chronologicalFrames: [Data([1]), Data([2]), Data([3])],
                model: "installed-local-vision-model",
                unloadAfterRequest: true
            )
        } catch {
            rejected = true
        }

        #expect(rejected)
        let requests = ProjectEditorialURLProtocol.capturedRequests()
        #expect(requests.count == 2)
        let retry = try #require(try JSONSerialization.jsonObject(with: requests[1]) as? [String: Any])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let prompt = messages.last?["content"] as? String ?? ""
        #expect(prompt.contains("decimal from 0.0 through 1.0"))
        #expect(prompt.contains("never a percentage"))
    }

    @Test
    func wheelFootageCanSupportBroadVehicleDialogueButNotBrakePadClaims() {
        let wheelLabels = [
            ProjectVisualLabel(name: "wheel", confidence: 0.81),
            ProjectVisualLabel(name: "tire", confidence: 0.81),
            ProjectVisualLabel(name: "rim", confidence: 0.72)
        ]

        #expect(ProjectBrollGrounding.isRelevant(
            visualLabels: wheelLabels,
            to: "She said not to touch the vehicle."
        ))
        #expect(!ProjectBrollGrounding.isRelevant(
            visualLabels: wheelLabels,
            to: "The brake pad was replaced."
        ))
    }

    @Test
    func computerFootageDoesNotGroundPhoneSpecificDialogue() {
        let computerLabels = [
            ProjectVisualLabel(name: "computer", confidence: 0.95),
            ProjectVisualLabel(name: "workshop", confidence: 0.90)
        ]
        let phoneLabels = [
            ProjectVisualLabel(name: "smartphone", confidence: 0.95),
            ProjectVisualLabel(name: "person", confidence: 0.90)
        ]
        let computerSegment = ProjectEditorialFootageSegment(
            context: ProjectEditorialSegmentContext(
                id: "computer-shot", assetID: UUID(), sourceName: "Workshop computer",
                semanticDescription: "A computer in a workshop.", availableDurationSeconds: 3,
                visualLabels: computerLabels
            ),
            sourceStartFrame: 0,
            durationFrames: 75
        )

        #expect(!ProjectBrollGrounding.isRelevant(
            visualLabels: computerLabels,
            to: "She used the phone app to send photographs of the repair."
        ))
        #expect(ProjectBrollGrounding.rankedCandidates(
            [computerSegment],
            for: "She used the phone app to send photographs of the repair.",
            limit: 1
        ).isEmpty)
        #expect(ProjectBrollGrounding.isRelevant(
            visualLabels: phoneLabels,
            to: "She used the phone app to send photographs of the repair."
        ))
        #expect(ProjectBrollGrounding.isRelevant(
            visualLabels: computerLabels,
            to: "He checked the invoice on the computer."
        ))
    }

    @Test
    func brollRetrievalRanksDirectVehicleEvidenceAheadOfRelatedParts() {
        let vehicle = ProjectEditorialFootageSegment(
            context: ProjectEditorialSegmentContext(
                id: "direct-vehicle", assetID: UUID(), sourceName: "Vehicle on lift",
                semanticDescription: "A vehicle is raised on a lift.", availableDurationSeconds: 3,
                visualLabels: [ProjectVisualLabel(name: "vehicle", confidence: 0.74)]
            ),
            sourceStartFrame: 100,
            durationFrames: 75
        )
        let wheel = ProjectEditorialFootageSegment(
            context: ProjectEditorialSegmentContext(
                id: "related-wheel", assetID: UUID(), sourceName: "Wheel detail",
                semanticDescription: "A wheel and tire are visible.", availableDurationSeconds: 3,
                visualLabels: [ProjectVisualLabel(name: "wheel", confidence: 0.98)]
            ),
            sourceStartFrame: 0,
            durationFrames: 75
        )

        let ranked = ProjectBrollGrounding.rankedCandidates(
            [wheel, vehicle], for: "She said not to touch the vehicle.", limit: 2
        )

        #expect(ranked.map(\.id) == ["direct-vehicle", "related-wheel"])
        #expect(ProjectBrollGrounding.rankedCandidates(
            [wheel, vehicle], for: "The brake pad was replaced.", limit: 2
        ).isEmpty)
    }

    @Test
    func brollGroundingSeparatesDirectContextualAndIllustrativeRelevance() {
        let brakePad = [ProjectVisualLabel(name: "brake pad", confidence: 0.91)]
        let garage = [
            ProjectVisualLabel(name: "garage", confidence: 0.88),
            ProjectVisualLabel(name: "machine", confidence: 0.81)
        ]
        let classroom = [
            ProjectVisualLabel(name: "classroom", confidence: 0.92),
            ProjectVisualLabel(name: "book", confidence: 0.84)
        ]
        let landscape = [ProjectVisualLabel(name: "landscape", confidence: 0.94)]
        let headphones = [ProjectVisualLabel(name: "headphones", confidence: 0.96)]

        #expect(ProjectBrollGrounding.relevance(
            visualLabels: brakePad, to: "The brake pad was replaced yesterday."
        ) == .direct)
        #expect(ProjectBrollGrounding.relevance(
            visualLabels: garage,
            to: "The workshop software gives each customer a live progress update for every service job."
        ) == .contextual)
        #expect(ProjectBrollGrounding.relevance(
            visualLabels: classroom,
            to: "Teachers use a learning platform to help students track their progress."
        ) == .contextual)
        #expect(ProjectBrollGrounding.relevance(
            visualLabels: landscape, to: "We believe trust gives every community a hopeful future."
        ) == .illustrative)
        #expect(ProjectBrollGrounding.relevance(
            visualLabels: headphones, to: "We believe trust gives every community a hopeful future."
        ) == nil)
        #expect(ProjectBrollGrounding.relevance(
            visualLabels: garage, to: "The brake pad was replaced yesterday."
        ) == nil)
    }

    @Test
    func visualSuggestionCacheIsBoundToSourceModelAndAnalysisRevision() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseVisualCache-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let media = root.appending(path: "source.mov")
        try Data([1, 2, 3]).write(to: media)
        let cache = ProjectVisualSuggestionCache(directory: root.appending(path: "cache", directoryHint: .isDirectory))
        let key = try ProjectVisualSuggestionCacheKey(
            mediaURL: media,
            segmentID: "S003",
            sourceStartFrame: 120,
            durationFrames: 48,
            modelName: "vision-small"
        )
        let suggestion = ProjectVisualSuggestion(
            segmentID: "S003",
            modelName: "vision-small",
            confidence: 0.62,
            sampledSourceTimes: [
                RationalTime(value: 121, timescale: 30),
                RationalTime(value: 126, timescale: 30),
                RationalTime(value: 132, timescale: 30)
            ],
            summary: "A wide exterior shot."
        )
        try cache.store(suggestion, for: key)

        #expect(cache.load(for: key) == suggestion)
        let legacySuggestion = try JSONDecoder().decode(
            ProjectVisualSuggestion.self,
            from: Data(#"{"segmentID":"S003","modelName":"vision-small","confidence":0.62,"summary":"A wide exterior shot.","subjects":[],"actions":[],"shotComposition":"","cameraMovement":"","lighting":"","technicalQuality":"","backgroundActivity":[]}"#.utf8)
        )
        #expect(legacySuggestion.sampledSourceTimes == nil)
        let otherModel = try ProjectVisualSuggestionCacheKey(
            mediaURL: media,
            segmentID: "S003",
            sourceStartFrame: 120,
            durationFrames: 48,
            modelName: "vision-large"
        )
        let otherRevision = try ProjectVisualSuggestionCacheKey(
            mediaURL: media,
            segmentID: "S003",
            sourceStartFrame: 120,
            durationFrames: 48,
            modelName: "vision-small",
            analysisRevision: "timestamped-ordered-three-frame-v3"
        )
        #expect(cache.load(for: otherModel) == nil)
        #expect(cache.load(for: otherRevision) == nil)
        try Data([1, 2, 3, 4]).write(to: media)
        let changedSource = try ProjectVisualSuggestionCacheKey(
            mediaURL: media,
            segmentID: "S003",
            sourceStartFrame: 120,
            durationFrames: 48,
            modelName: "vision-small"
        )
        #expect(cache.load(for: changedSource) == nil)
    }

    @Test
    func visualEvidenceTimestampsMustBeChronological() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "FramewiseVisualTimestampCache-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let media = root.appending(path: "source.mov")
        try Data([1, 2, 3]).write(to: media)
        let key = try ProjectVisualSuggestionCacheKey(
            mediaURL: media,
            segmentID: "S004",
            sourceStartFrame: 0,
            durationFrames: 120,
            modelName: "vision-small"
        )
        let invalid = ProjectVisualSuggestion(
            segmentID: "S004",
            modelName: "vision-small",
            confidence: 0.72,
            sampledSourceTimes: [
                RationalTime(value: 50, timescale: 30),
                RationalTime(value: 20, timescale: 30)
            ],
            summary: "A mechanic works beside a car."
        )

        #expect(throws: ProjectVisualSuggestionCacheError.invalidSuggestion) {
            try ProjectVisualSuggestionCache(directory: root.appending(path: "cache", directoryHint: .isDirectory))
                .store(invalid, for: key)
        }
    }

    @Test
    func visualFrameTimestampMustComeFromInsideTheSelectedSourceSegment() {
        let segment = ProjectEditorialFootageSegment(
            context: ProjectEditorialSegmentContext(
                id: "S016", assetID: UUID(), sourceName: "workshop.mov",
                semanticDescription: "Workshop cutaway", availableDurationSeconds: 1.6,
                visualLabels: []
            ),
            sourceStartFrame: 120,
            durationFrames: 48
        )
        let frameRate = FrameRate.fps30

        #expect(!ProjectMediaVisionAnalyzer.isWithinSourceSegment(
            RationalTime(value: 119, timescale: 30), segment: segment, projectFrameRate: frameRate
        ))
        #expect(ProjectMediaVisionAnalyzer.isWithinSourceSegment(
            RationalTime(value: 120, timescale: 30), segment: segment, projectFrameRate: frameRate
        ))
        #expect(ProjectMediaVisionAnalyzer.isWithinSourceSegment(
            RationalTime(value: 167, timescale: 30), segment: segment, projectFrameRate: frameRate
        ))
        #expect(!ProjectMediaVisionAnalyzer.isWithinSourceSegment(
            RationalTime(value: 168, timescale: 30), segment: segment, projectFrameRate: frameRate
        ))
    }

    @Test
    func visionModelRecommendationsRespectTheSixteenGigabyteMemoryReserve() {
        let hardware = LocalAIHardwareProfile(
            physicalMemoryBytes: 16_000_000_000,
            availableMemoryBytes: 16_000_000_000
        )
        let models = [
            LocalAIModel(name: "compact-vision", sizeBytes: 4_000_000_000, capabilities: ["vision"]),
            LocalAIModel(name: "oversized-vision", sizeBytes: 9_800_000_000, capabilities: ["vision"])
        ]
        let available = LocalAIModelMemoryPolicy.visionModelsAvailableOnThisMac(
            from: models,
            hardware: hardware,
            contextTokens: 4_096
        )
        #expect(available.map(\.name) == ["compact-vision"])
    }

    @Test
    func initialOutlineCapacityScalesWithContextAndOutputBudget() {
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 4_096, outputTokenBudget: 768
        ) == 32)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 8_192, outputTokenBudget: 4_096
        ) == 64)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 11_264, outputTokenBudget: 4_096
        ) == 64)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 32_768, outputTokenBudget: 4_096
        ) == 64)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 5, contextTokens: 32_768, outputTokenBudget: 4_096
        ) == 5)
    }

    @Test
    func unloadingModelUsesTheLocalEmptyPromptKeepAliveContract() async throws {
        ProjectEditorialURLProtocol.configure(contents: ["{}"])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        try await provider.unloadModel(named: "local-model")

        let requests = ProjectEditorialURLProtocol.capturedRequests()
        #expect(requests.count == 1)
        let body = try #require(try JSONSerialization.jsonObject(with: requests[0]) as? [String: Any])
        #expect(body["model"] as? String == "local-model")
        #expect(body["prompt"] as? String == "")
        #expect(body["keep_alive"] as? String == "0")
    }

    @Test
    func hardwareRecommendationsScaleAcrossMemoryTiersAndOfferMultipleFamilies() throws {
        let sixteen = LocalAIHardwareProfile(physicalMemoryBytes: 16_000_000_000, availableMemoryBytes: 16_000_000_000)
        let sixtyFour = LocalAIHardwareProfile(physicalMemoryBytes: 64_000_000_000, availableMemoryBytes: 56_000_000_000)
        let twoFiftySix = LocalAIHardwareProfile(physicalMemoryBytes: 256_000_000_000, availableMemoryBytes: 220_000_000_000)
        #expect(LocalAIModelMemoryPolicy.recommendedDownload(for: sixteen)?.name == "qwen3.5:4b")
        #expect(LocalAIModelMemoryPolicy.recommendations(for: sixteen).contains(where: { $0.name == "gemma3:4b" }))
        #expect(LocalAIModelMemoryPolicy.recommendedDownload(for: sixtyFour)?.name == "qwen3.5:27b")
        #expect(LocalAIModelMemoryPolicy.recommendedDownload(for: twoFiftySix)?.name == "qwen3.5:122b")
    }

    @Test
    func firstRunSetupReusesBestInstalledModelThatFitsThisMac() throws {
        let hardware = LocalAIHardwareProfile(
            physicalMemoryBytes: 16_000_000_000,
            availableMemoryBytes: 14_000_000_000
        )
        let recommendation = try #require(LocalAIModelMemoryPolicy.recommendedDownload(for: hardware))
        let installed = [
            LocalAIModel(name: "small-local", sizeBytes: 2_000_000_000),
            LocalAIModel(name: "larger-local", sizeBytes: 4_500_000_000),
            LocalAIModel(name: "too-large-local", sizeBytes: 9_000_000_000)
        ]

        guard case .reuseInstalledModel(let selected) = LocalAIModelMemoryPolicy.setupDecision(
            for: recommendation,
            installedModels: installed,
            hardware: hardware
        ) else {
            Issue.record("Setup should reuse a compatible installed model rather than download another.")
            return
        }
        #expect(selected.name == "larger-local")
    }

    @Test
    func firstRunSetupDoesNotHideInstalledModelBecauseCurrentFreeMemoryIsLow() throws {
        let hardware = LocalAIHardwareProfile(
            physicalMemoryBytes: 16_000_000_000,
            availableMemoryBytes: 3_700_000_000
        )
        let recommendation = try #require(LocalAIModelMemoryPolicy.recommendedDownload(for: hardware))
        let installed = [
            LocalAIModel(name: "qwen3.5:4b", sizeBytes: 3_973_305_013, capabilities: ["completion", "vision", "tools"]),
            LocalAIModel(name: "qwen3.5:4b-q4_K_M", sizeBytes: 3_324_173_934, capabilities: ["completion", "vision", "tools"])
        ]

        #expect(Set(LocalAIModelMemoryPolicy.installedModelsForSetup(from: installed, hardware: hardware).map(\.name)) == Set(installed.map(\.name)))
        #expect(LocalAIModelMemoryPolicy.canLoadModel(installed[0], on: hardware, contextTokens: 16_384) == false)
        guard case .reuseInstalledModel(let selected) = LocalAIModelMemoryPolicy.setupDecision(
            for: recommendation,
            installedModels: installed,
            hardware: hardware
        ) else {
            Issue.record("Setup should offer the physically suitable installed model with a low-memory caution instead of requiring another download.")
            return
        }
        #expect(selected.name == installed[0].name)
        #expect(selected.id == "qwen3.5:4b")
    }

    @Test
    func recommendedModelHasFriendlyFirstRunDisplayName() {
        let qwen = LocalAIModelMemoryPolicy.downloadCatalog.first(where: { $0.name == "qwen3.5:4b" })
        #expect(qwen?.displayName == "Qwen 3.5 · 4B")
    }

    @Test
    func qualityPresetAndExplicitBudgetsRespectModelAndHardwareLimits() {
        let hardware = LocalAIHardwareProfile(physicalMemoryBytes: 64_000_000_000, availableMemoryBytes: 48_000_000_000)
        let options = LocalAIPlanningOptions(
            qualityPreset: .maximumQuality,
            contextWindowOverride: 65_536,
            inferenceTokenBudgetOverride: 8_192,
            deepEditorialReasoningEnabled: true
        )
        let budget = options.budget(
            hardware: hardware,
            modelCapabilities: LocalAIModelCapabilities(maximumContextTokens: 8_192, supportsThinking: true)
        )
        #expect(budget.contextTokens == 8_192)
        #expect(budget.includesEditorialReview)
        #expect(budget.outlineOutputTokens + budget.finishingOutputTokens + budget.reviewOutputTokens == 8_192)

        let fast = LocalAIPlanningOptions(qualityPreset: .fast).budget(hardware: hardware)
        #expect(!fast.includesEditorialReview)
        #expect(fast.maximumBeats < budget.maximumBeats)
        #expect(fast.targetedOutlineRetries == 1)
        #expect(budget.targetedOutlineRetries == 6)
        #expect(fast.targetedFinishingRetries == 1)
        #expect(budget.targetedFinishingRetries == 2)
        #expect(budget.usesDeepReasoning)
        #expect(fast.maximumVisionImages == 1)
        #expect(budget.maximumVisionImages == 2)
        let largeContext = LocalAIPlanningOptions(qualityPreset: .maximumQuality).budget(
            hardware: hardware,
            modelCapabilities: LocalAIModelCapabilities(maximumContextTokens: 65_536)
        )
        #expect(largeContext.maximumVisionImages == 10)

        let unsupported = options.budget(hardware: hardware, modelCapabilities: LocalAIModelCapabilities())
        #expect(!unsupported.usesDeepReasoning)
    }

    @Test
    func olderPlanningOptionsDefaultDeeperReasoningToOff() throws {
        let saved = Data(#"{"qualityPreset":"maximumQuality","contextWindowOverride":16384}"#.utf8)
        let options = try JSONDecoder().decode(LocalAIPlanningOptions.self, from: saved)
        #expect(options.qualityPreset == .maximumQuality)
        #expect(options.contextWindowOverride == 16_384)
        #expect(!options.deepEditorialReasoningEnabled)
    }

    @Test
    func visionEvidenceAggregationRequiresRepeatOrStrongSingleFrame() {
        let result = ProjectMediaVisionAnalyzer.aggregate([
            [ProjectVisualLabel(name: "outdoor", confidence: 0.6), ProjectVisualLabel(name: "person", confidence: 0.11)],
            [ProjectVisualLabel(name: "outdoor", confidence: 0.8)],
            [ProjectVisualLabel(name: "stadium", confidence: 0.22)]
        ])
        #expect(result.first?.name == "outdoor")
        #expect(result.first?.confidence == 0.7)
        #expect(!result.contains(where: { $0.name == "person" }))
        #expect(result.contains(where: { $0.name == "stadium" }))
    }

    @Test
    func localVisionObservationsAreReusedAndInvalidatedWithSourceChanges() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "FramewiseVisionCacheTest-\(UUID().uuidString)")
        let source = root.appending(path: "sample.mov")
        let cacheDirectory = root.appending(path: "cache", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("original local media".utf8).write(to: source)

        let cache = ProjectMediaVisionObservationCache(directory: cacheDirectory)
        let key = try ProjectMediaVisionObservationCacheKey(mediaURL: source, sampleTimeSeconds: 1.25)
        let labels = [ProjectVisualLabel(name: "automotive workshop", confidence: 0.83)]
        #expect(cache.load(for: key) == nil)
        try cache.store(labels, for: key)
        #expect(cache.load(for: key) == labels)

        let entries = try FileManager.default.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil)
        #expect(entries.count == 1)
        let entry = try String(contentsOf: try #require(entries.first), encoding: .utf8)
        #expect(!entry.contains(source.path))
        #expect(!entry.contains("original local media"))

        try Data("changed source version".utf8).write(to: source)
        let changedKey = try ProjectMediaVisionObservationCacheKey(mediaURL: source, sampleTimeSeconds: 1.25)
        #expect(changedKey != key)
        #expect(cache.load(for: changedKey) == nil)
    }

    @Test
    func multimodalFrameSelectionUsesRelevantLabelsAndKeepsModelChoiceOpen() throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Show car repair and customer software updates.", in: fixture.project
        )
        request.beats[0].transcript = "The wheel needs attention."
        request.beats[1].transcript = "The computer helps customers understand the project."
        var irrelevant = fixture.brollSegment
        irrelevant.context.id = "unrelated-headset-shot"
        irrelevant.context.visualLabels = [ProjectVisualLabel(name: "headphones", confidence: 0.92)]
        var vehicle = fixture.brollSegment
        vehicle.context.id = "vehicle-shot"
        vehicle.context.assetID = UUID()
        vehicle.context.visualLabels = [ProjectVisualLabel(name: "tire", confidence: 0.84)]
        var software = fixture.brollSegment
        software.context.id = "computer-shot"
        software.context.assetID = UUID()
        software.context.visualLabels = [ProjectVisualLabel(name: "computer", confidence: 0.81)]

        let selected = ProjectMediaVisionAnalyzer.visualReviewCandidates(
            from: [irrelevant, vehicle, software],
            beats: request.beats,
            creativeBrief: request.creativeBrief,
            maximumImages: 2
        )
        #expect(selected.map(\.id) == ["vehicle-shot", "computer-shot"])
        #expect(selected.allSatisfy { $0.id != irrelevant.id })
    }

    @Test
    func ollamaProjectPlannerUsesTwoBoundedStructuredPassesAndDropsUnselectedTranscript() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "A short reflective profile.", in: fixture.project,
            footageSegments: [fixture.brollSegment]
        )
        request.segments[0].visualSuggestion = ProjectVisualSuggestion(
            segmentID: fixture.brollSegment.id,
            modelName: "vision-small",
            confidence: 0.73,
            sampledSourceTimes: [RationalTime(value: 3_141_592, timescale: 1)],
            summary: "A wide exterior shot.",
            subjects: ["vehicle"],
            actions: ["driving"]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Show a reflective arc.",
            "summary": "Open with the outcome, then give the context and close on the second thought.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B003", "B001"]
        ])
        let finishingJSON = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S001",
                "anchorBeatID": "B001",
                "rationale": "Use the supplied outdoor cutaway."
            ]],
            "openingTitleText": "Workroo",
            "dialogueGainDB": -2
        ])
        ProjectEditorialURLProtocol.configure(contents: [outlineJSON, finishingJSON])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let result = try await provider.generateProjectPlan(for: request, model: "mock-4b")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        #expect(result.orderedBeatIDs == [fixture.thirdCaptionID, fixture.firstCaptionID])
        #expect(result.brollPlacements.count == 1)
        #expect(result.openingTitleText == "Workroo")
        let firstBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let secondBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        #expect(firstBody["keep_alive"] as? String == "2m")
        #expect(secondBody["keep_alive"] as? String == "0")
        #expect((firstBody["options"] as? [String: Any])?["num_ctx"] as? Int == LocalAIPlanningOptions().budget(hardware: .current).contextTokens)
        let secondMessages = try #require(secondBody["messages"] as? [[String: Any]])
        let secondContext = secondMessages.last?["content"] as? String ?? ""
        #expect(secondContext.contains("Third thought about outdoor work."))
        #expect(!secondContext.contains("Second thought about outdoor work."))
        #expect(!secondContext.contains("/private/source"))
        #expect(secondContext.contains("S001"))
        #expect(!secondContext.contains(fixture.brollSegment.id))
        #expect(!secondContext.contains("sourceStartFrame"))
        #expect(!secondContext.contains("sourceInSeconds"))
        #expect(!secondContext.contains("sampledSourceTimes"))
        #expect(!secondContext.contains("3141592"))
        let contextJSON = try #require(secondContext.components(separatedBy: "\n").last)
        let context = try #require(try JSONSerialization.jsonObject(with: Data(contextJSON.utf8)) as? [String: Any])
        let selectedBeats = try #require(context["selectedBeats"] as? [[String: Any]])
        #expect(selectedBeats.compactMap { $0["text"] as? String } == [
            "Third thought about outdoor work.", "First thought about outdoor work."
        ])
        let candidateGroups = try #require(context["candidateGroups"] as? [[String: Any]])
        #expect(candidateGroups.contains {
            $0["anchorBeatID"] as? String == "B001"
                && ($0["segmentIDs"] as? [String] ?? []).contains("S001")
                && ($0["relevanceCategories"] as? [String: String])?["S001"] == "direct"
        })
    }

    @Test
    func malformedOutlineJSONGetsOneFocusedRepairBeforePlanningCanContinue() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "A short reflective profile.", in: fixture.project
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the interview clear.",
            "summary": "Select the complete interview thoughts in a concise order and end on a resolved point.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let finishingJSON = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: ["{", outlineJSON, finishingJSON])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()

        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID])
        let repair = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let repairMessages = try #require(repair["messages"] as? [[String: Any]])
        let repairPrompt = repairMessages.last?["content"] as? String ?? ""
        #expect(repairPrompt.contains("Targeted correction for the narrative outline only"))
        #expect(repairPrompt.contains("could not be decoded as valid JSON"))
    }

    @Test
    func plannerRetriesOnlyTheFinishingChoiceWhenCutawayIsAnchoredToTheWrongBeat() async throws {
        let fixture = makeFixture()
        var cutaway = fixture.brollSegment
        cutaway.context.visualLabels = [ProjectVisualLabel(name: "wheel", confidence: 0.92)]
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell the story.", in: fixture.project, footageSegments: [cutaway]
        )
        request.beats[0].transcript = "The car wheel needs a brake inspection."
        request.beats[1].transcript = "We moved the meeting outdoors to catch the fresh air."
        request.beats[2].transcript = "Software history keeps the business organized."
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story easy to follow.",
            "summary": "Select the three complete thoughts in a clear sequence with a resolved final point.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let unsupportedFinishing = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S001", "anchorBeatID": "B002",
                "rationale": "A relevant visual break that supports the story."
            ]],
            "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        let correctedFinishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outlineJSON, unsupportedFinishing, correctedFinishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()

        #expect(captured.count == 3)
        #expect(plan.brollPlacements.isEmpty)
        let finishingBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let finishingMessages = try #require(finishingBody["messages"] as? [[String: Any]])
        let firstFinishingPrompt = finishingMessages.last?["content"] as? String ?? ""
        #expect(firstFinishingPrompt.contains("wheel"))
        #expect(firstFinishingPrompt.contains("S001"))
        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let messages = try #require(correctionBody["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("Correct only the listed rejected finishing decisions"))
        #expect(correction.contains("cannot support this passage"))
        #expect(correction.contains("wheel"))
        #expect(correction.contains("fresh air"))
        #expect(correction.contains("S001"))
        let correctionSchema = try #require(correctionBody["format"] as? [String: Any])
        let correctionProperties = try #require(correctionSchema["properties"] as? [String: Any])
        let placementSchema = try #require(correctionProperties["brollPlacements"] as? [String: Any])
        #expect(placementSchema["maxItems"] as? Int == 1)
        let item = try #require(placementSchema["items"] as? [String: Any])
        let itemProperties = try #require(item["properties"] as? [String: Any])
        let anchorSchema = try #require(itemProperties["anchorBeatID"] as? [String: Any])
        #expect(anchorSchema["enum"] as? [String] == ["B001"])
    }

    @Test
    func invalidBrollDecisionCannotEraseValidCutawayTitleOrGain() async throws {
        let fixture = makeFixture()
        var rejectedCandidate = fixture.brollSegment
        rejectedCandidate.context.id = "broll-segment-rejected"
        rejectedCandidate.context.sourceName = "Second outdoor cutaway"
        rejectedCandidate.sourceStartFrame = 20
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the outdoor-work story.", in: fixture.project,
            footageSegments: [fixture.brollSegment, rejectedCandidate]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story easy to follow.",
            "summary": "Select the three complete thoughts in a clear sequence and finish with a resolved point.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let initialFinishing = try responseJSON([
            "brollPlacements": [
                ["segmentID": "S001", "anchorBeatID": "B001", "rationale": "A supported outdoor cutaway."],
                ["segmentID": "S002", "anchorBeatID": "B002", "rationale": ""]
            ],
            "openingTitleText": "Workroo",
            "dialogueGainDB": -2
        ])
        let correctedFinishing = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S002", "anchorBeatID": "B002", "rationale": "A supported exterior cutaway."
            ]]
        ])
        ProjectEditorialURLProtocol.configure(contents: [outlineJSON, initialFinishing, correctedFinishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()

        #expect(captured.count == 3)
        #expect(plan.brollPlacements.map(\.segmentID) == [fixture.brollSegment.id, rejectedCandidate.id])
        #expect(plan.openingTitleText == "Workroo")
        #expect(plan.dialogueGainDB == -2)
        #expect(plan.planningWarnings?.contains(where: { $0.contains("concise editorial reason") }) == true)
        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let schema = try #require(correctionBody["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let placements = try #require(properties["brollPlacements"] as? [String: Any])
        #expect(placements["maxItems"] as? Int == 1)
        let placementItems = try #require(placements["items"] as? [String: Any])
        let placementProperties = try #require(placementItems["properties"] as? [String: Any])
        let segmentSchema = try #require(placementProperties["segmentID"] as? [String: Any])
        #expect(segmentSchema["enum"] as? [String] == ["S002"])
        #expect(properties["openingTitleText"] == nil)
        #expect(properties["dialogueGainDB"] == nil)
    }

    @Test
    func failedBrollCorrectionKeepsPreviouslyValidatedFinishingDecisions() async throws {
        let fixture = makeFixture()
        var rejectedCandidate = fixture.brollSegment
        rejectedCandidate.context.id = "broll-segment-rejected-after-retry"
        rejectedCandidate.context.sourceName = "Second outdoor cutaway"
        rejectedCandidate.sourceStartFrame = 20
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the outdoor-work story.", in: fixture.project,
            footageSegments: [fixture.brollSegment, rejectedCandidate]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story easy to follow.",
            "summary": "Select complete thoughts in order and finish with a resolved point.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let initialFinishing = try responseJSON([
            "brollPlacements": [
                ["segmentID": "S001", "anchorBeatID": "B001", "rationale": "A supported outdoor cutaway."],
                ["segmentID": "S002", "anchorBeatID": "B002", "rationale": ""]
            ],
            "openingTitleText": "Workroo",
            "dialogueGainDB": -2
        ])
        ProjectEditorialURLProtocol.configure(contents: [
            outlineJSON, initialFinishing, "not valid JSON", "still not valid JSON"
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()

        #expect(captured.count == 4)
        #expect(plan.brollPlacements.map(\.segmentID) == [fixture.brollSegment.id])
        #expect(plan.openingTitleText == "Workroo")
        #expect(plan.dialogueGainDB == -2)
        #expect(plan.planningWarnings?.contains(where: { $0.contains("concise editorial reason") }) == true)
        #expect(plan.planningWarnings?.contains(where: {
            $0.contains("stopped the optional finishing correction after an inference error")
                && $0.contains("previously validated cutaway(s)")
        }) == true)
    }

    @Test
    func duplicateCutawayAnchorRetriesOnlyRejectedPlacementAndKeepsFinishingValues() async throws {
        let fixture = makeFixture()
        var secondSegment = fixture.brollSegment
        secondSegment.context.id = "second-outdoor-cutaway"
        secondSegment.sourceStartFrame = 0
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the outdoor-work story.", in: fixture.project,
            footageSegments: [fixture.brollSegment, secondSegment]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story easy to follow.",
            "summary": "Select the three complete thoughts in a clear sequence.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let duplicateAnchorFinishing = try responseJSON([
            "brollPlacements": [
                ["segmentID": "S001", "anchorBeatID": "B001", "rationale": "Show one exterior."],
                ["segmentID": "S002", "anchorBeatID": "B001", "rationale": "Show a second exterior."]
            ],
            "openingTitleText": "Workroo",
            "dialogueGainDB": -2
        ])
        let correctedFinishing = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S002", "anchorBeatID": "B002", "rationale": "Use this exterior over the next thought."
            ]]
        ])
        ProjectEditorialURLProtocol.configure(contents: [outlineJSON, duplicateAnchorFinishing, correctedFinishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()

        #expect(captured.count == 3)
        #expect(plan.brollPlacements.map(\.segmentID) == [fixture.brollSegment.id, secondSegment.id])
        #expect(plan.brollPlacements.map(\.anchorBeatID) == [fixture.firstCaptionID, fixture.secondCaptionID])
        #expect(plan.openingTitleText == "Workroo")
        #expect(plan.dialogueGainDB == -2)
        #expect(plan.planningWarnings?.contains(where: { $0.contains("already has an accepted cutaway") }) == true)
        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let schema = try #require(correctionBody["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let placements = try #require(properties["brollPlacements"] as? [String: Any])
        let placementItems = try #require(placements["items"] as? [String: Any])
        let placementProperties = try #require(placementItems["properties"] as? [String: Any])
        let segmentSchema = try #require(placementProperties["segmentID"] as? [String: Any])
        #expect(segmentSchema["enum"] as? [String] == ["S002"])
        #expect(properties["openingTitleText"] == nil)
        #expect(properties["dialogueGainDB"] == nil)
    }

    @Test
    func exhaustedBrollCorrectionsOmitOptionalCutawaysAndSurfaceAVisibleWarning() async throws {
        let fixture = makeFixture()
        let cutaways = (0..<3).map { index -> ProjectEditorialFootageSegment in
            var segment = fixture.brollSegment
            segment.context.id = "grounding-retry-\(index + 1)"
            segment.context.visualLabels = [ProjectVisualLabel(name: "wheel", confidence: 0.92)]
            segment.sourceStartFrame = Int64(index * 10)
            return segment
        }
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell the story.", in: fixture.project, footageSegments: cutaways
        )
        request.beats[0].transcript = "The car wheel needs a brake inspection."
        request.beats[1].transcript = "We moved the meeting outdoors to catch the fresh air."
        request.beats[2].transcript = "Software history keeps the business organized."
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story easy to follow.",
            "summary": "Select the complete interview thoughts in order and finish with the resolved central point.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let unsupported = { (segmentID: String) throws -> String in
            try responseJSON([
                "brollPlacements": [[
                    "segmentID": segmentID,
                    "anchorBeatID": "B002",
                    "rationale": "Add a visual break to support the story."
                ]],
                "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
            ])
        }
        let review = try JSONEncoder().encode(ProjectEditorialReview(strengths: [], risks: []))
        ProjectEditorialURLProtocol.configure(contents: [
            outline,
            try responseJSON(["issues": []]),
            try unsupported("S001"),
            try unsupported("S002"),
            try unsupported("S003"),
            String(decoding: review, as: UTF8.self)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .maximumQuality)
        )

        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 6)
        #expect(plan.orderedBeatIDs.count == 3)
        #expect(plan.brollPlacements.isEmpty)
        #expect(plan.planningWarnings?.first?.contains("rejected") == true)
        #expect(plan.planningWarnings?.first?.contains("cannot support this passage") == true)
        let lastCorrection = try #require(try JSONSerialization.jsonObject(with: captured[4]) as? [String: Any])
        let messages = try #require(lastCorrection["messages"] as? [[String: Any]])
        let correction = messages.last?[
            "content"
        ] as? String ?? ""
        #expect(correction.contains("S001"))
        #expect(correction.contains("S002"))
        let noBrollRequest = try #require(try JSONSerialization.jsonObject(with: captured[5]) as? [String: Any])
        let reviewMessages = try #require(noBrollRequest["messages"] as? [[String: Any]])
        let reviewText = reviewMessages.last?["content"] as? String ?? ""
        #expect(reviewText.contains("selectedSegments"))
        #expect(reviewText.contains("selectedSegmentCount"))
        #expect(reviewText.contains("\"selectedSegmentCount\":0"))
    }

    @Test
    func maximumQualityKeepsFirstValidCutawayWhenLaterDecisionDuplicatesIt() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Tell the outdoor-work story.", in: fixture.project, footageSegments: [fixture.brollSegment]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the story easy to follow.",
            "summary": "Select the three complete thoughts in a clear sequence with a resolved final point.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let duplicateFinishing = try responseJSON([
            "brollPlacements": [
                ["segmentID": "S001", "anchorBeatID": "B001", "rationale": "Add a visual break."],
                ["segmentID": "S001", "anchorBeatID": "B002", "rationale": "Add a second visual break."]
            ],
            "openingTitleText": "Workroo", "dialogueGainDB": -2
        ])
        let review = try JSONEncoder().encode(ProjectEditorialReview(strengths: [], risks: []))
        let audit = try responseJSON(["issues": []])
        ProjectEditorialURLProtocol.configure(contents: [
            outlineJSON, audit, duplicateFinishing, String(decoding: review, as: UTF8.self)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "arbitrary-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .maximumQuality),
            modelCapabilities: LocalAIModelCapabilities(maximumContextTokens: 16_384)
        )
        let captured = ProjectEditorialURLProtocol.capturedRequests()

        #expect(captured.count == 4)
        #expect(plan.brollPlacements.map(\.segmentID) == [fixture.brollSegment.id])
        #expect(plan.openingTitleText == "Workroo")
        #expect(plan.dialogueGainDB == -2)
        #expect(plan.planningWarnings?.contains(where: { $0.contains("selected more than once") }) == true)
    }

    @Test
    func invalidSegmentDecisionRetriesOnlyTheFinishingPass() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "A short reflective profile.", in: fixture.project,
            footageSegments: [fixture.brollSegment]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "A reflective story.",
            "summary": "Keep the selected interview order and its central point clear.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let invalidFinishingJSON = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S999", "anchorBeatID": "B001", "rationale": "Use this shot."
            ]],
            "openingTitleText": NSNull(),
            "dialogueGainDB": NSNull()
        ])
        let validFinishingJSON = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S001", "anchorBeatID": "B001", "rationale": "Show the supplied outdoor cutaway."
            ]],
            "openingTitleText": NSNull(),
            "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [
            outlineJSON,
            invalidFinishingJSON,
            validFinishingJSON
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "arbitrary-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.brollPlacements.map(\.segmentID) == [fixture.brollSegment.id])
        let retryBody = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let retryMessages = try #require(retryBody["messages"] as? [[String: Any]])
        #expect((retryMessages.last?["content"] as? String)?.contains("Correct only the listed rejected finishing decisions") == true)
    }

    @Test
    func maximumQualityAddsTargetedNarrativeAndReadOnlyReviewsWithinSelectedBudgets() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "A concise Workroo documentary.", in: fixture.project,
            footageSegments: [fixture.brollSegment]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Explain the workshop's role.",
            "summary": "UNSUPPORTED_REMOTE_WORK_SYNOPSIS: the business builds remote-work solutions for technicians and improves their workplace flexibility.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B003"]
        ])
        let finishingJSON = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S001", "anchorBeatID": "B001",
                "rationale": "Use the sampled exterior as a brief contextual cutaway."
            ]],
            "openingTitleText": "Workroo",
            "dialogueGainDB": NSNull()
        ])
        let review = ProjectEditorialReview(
            strengths: ["The selected beats state the issue and its impact."],
            risks: ["Check the exterior shot against its neighboring frames."]
        )
        ProjectEditorialURLProtocol.configure(contents: [
            outlineJSON,
            try responseJSON(["issues": []]),
            finishingJSON,
            String(decoding: try JSONEncoder().encode(review), as: UTF8.self)
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        let options = LocalAIPlanningOptions(
            qualityPreset: .maximumQuality,
            contextWindowOverride: 65_536,
            inferenceTokenBudgetOverride: 8_192,
            deepEditorialReasoningEnabled: true
        )
        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "model-picked-by-user",
            options: options,
            modelCapabilities: LocalAIModelCapabilities(maximumContextTokens: 8_192, supportsThinking: true)
        )
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 4)
        #expect(plan.editorialReview == review)
        #expect(!plan.summary.localizedCaseInsensitiveContains("remote-work"))
        #expect(plan.summary.contains("2 selected transcript passage(s)"))
        #expect(plan.intent == "Create an editable documentary from the supplied creative brief.")
        for body in captured.dropFirst() {
            #expect(!String(decoding: body, as: UTF8.self).contains("UNSUPPORTED_REMOTE_WORK_SYNOPSIS"))
        }
        let contexts = try captured.map { bodyData -> Int in
            let body = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            let requestOptions = try #require(body["options"] as? [String: Any])
            #expect(body["think"] as? Bool == true)
            return try #require(requestOptions["num_ctx"] as? Int)
        }
        #expect(contexts == [8_192, 8_192, 8_192, 8_192])
        let outputBudgets = try captured.map { bodyData -> Int in
            let body = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            let requestOptions = try #require(body["options"] as? [String: Any])
            return try #require(requestOptions["num_predict"] as? Int)
        }
        let allocatedBudget = options.budget(
            hardware: .current,
            modelCapabilities: LocalAIModelCapabilities(maximumContextTokens: 8_192, supportsThinking: true)
        )
        #expect(outputBudgets[1] == 384)
        #expect(outputBudgets[1] + outputBudgets[3] == allocatedBudget.reviewOutputTokens)
    }

    @Test
    func longTranscriptUsesBoundedTriageAndPreservesBriefAnchors() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Open with the power failure that surprised customers. Close with the customers who returned after the lights returned.",
            in: fixture.project
        )
        request.beats[0].transcript = "A power failure surprised the first customer at the workshop."
        request.beats[1].transcript = "The staff explained how they kept each customer informed."
        request.beats[2].transcript = "The customers returned after the lights returned to the workshop."
        for index in 4...90 {
            let start = Double(index * 3)
            request.beats.append(ProjectEditorialBeatContext(
                id: UUID(), captionIDs: [UUID()], startSeconds: start, endSeconds: start + 1.8,
                cueCount: 1, isImportant: false,
                transcript: "Passage \(index) describes customer communication in the workshop."
            ))
        }

        let validSectionResponses: [String] = try stride(from: 1, through: 90, by: 12).map { start in
            let end = min(90, start + 11)
            let selected = [start, min(end, start + 1)].map { String(format: "B%03d", $0) }
            return try triageResponseJSON(selected)
        }
        let invalidFirstSection = try triageResponseJSON((1...9).map { String(format: "B%03d", $0) })
        let triageResponses = [invalidFirstSection, validSectionResponses[0]] + validSectionResponses.dropFirst()
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "A concise, reflective profile.",
            "summary": "UNSUPPORTED_SYNOPSIS: the workshop is a remote-work technology company.",
            "primaryAssetID": "A001",
            "openingBeatID": "B001",
            "orderedBeatIDs": ["B013", "B025"],
            "closingBeatIDs": ["B003"]
        ])
        let finishing = try responseJSON([
            "brollPlacements": [],
            "openingTitleText": NSNull(),
            "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: triageResponses + [outline, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced),
            modelCapabilities: LocalAIModelCapabilities(maximumContextTokens: 8_192)
        )
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 11)
        #expect(plan.orderedBeatIDs.first == fixture.firstCaptionID)
        #expect(plan.orderedBeatIDs.last == fixture.thirdCaptionID)
        #expect(!plan.summary.contains("UNSUPPORTED_SYNOPSIS"))

        let firstTriageBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let firstTriageMessages = try #require(firstTriageBody["messages"] as? [[String: Any]])
        let firstTriagePrompt = firstTriageMessages.last?["content"] as? String ?? ""
        #expect(firstTriagePrompt.contains("\"sectionNumber\":1"))
        #expect(firstTriagePrompt.contains("\"sectionCount\":8"))

        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let correctionMessages = try #require(correctionBody["messages"] as? [[String: Any]])
        let correctionPrompt = correctionMessages.last?["content"] as? String ?? ""
        #expect(correctionPrompt.contains("Targeted correction for transcript passage triage only"))
        #expect(correctionPrompt.contains("no more than 4"))

        let outlineBody = try #require(try JSONSerialization.jsonObject(with: captured[9]) as? [String: Any])
        let outlineMessages = try #require(outlineBody["messages"] as? [[String: Any]])
        let outlinePrompt = outlineMessages.last?["content"] as? String ?? ""
        #expect(outlinePrompt.contains("\"id\":\"B003\""))
        #expect(outlinePrompt.contains("\"id\":\"B085\""))
        #expect(!outlinePrompt.contains("\"id\":\"B090\""))
        #expect(!outlinePrompt.contains("UNSUPPORTED_SYNOPSIS"))
    }

    @Test
    func visionCapableModelReceivesOnlyMappedLocalMidpointImages() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Make a short reflective documentary about the work.",
            in: fixture.project,
            footageSegments: [fixture.brollSegment]
        )
        let outlineJSON = try responseJSON([
            "schemaVersion": 1,
            "intent": "Show the workshop and its work.",
            "summary": "Use the interview's central thought and one relevant exterior image.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B003"]
        ])
        let finishingJSON = try responseJSON([
            "brollPlacements": [[
                "segmentID": "S001", "anchorBeatID": "B001", "rationale": "Use the supplied exterior image briefly."
            ]],
            "openingTitleText": NSNull(),
            "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [outlineJSON, finishingJSON])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)
        _ = try await provider.generateProjectPlan(
            for: request,
            model: "vision-model-selected-by-user",
            modelCapabilities: LocalAIModelCapabilities(supportsVision: true),
            segmentImages: [fixture.brollSegment.id: Data([0xFF, 0xD8, 0xFF])]
        )
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 2)
        let outlineBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let outlineMessages = try #require(outlineBody["messages"] as? [[String: Any]])
        #expect((outlineMessages.last?["images"] as? [String]) == nil)
        let finishingBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let finishingMessages = try #require(finishingBody["messages"] as? [[String: Any]])
        let userMessage = try #require(finishingMessages.last)
        #expect((userMessage["images"] as? [String]) == ["/9j/"])
        let content = try #require(userMessage["content"] as? String)
        #expect(content.contains("\"imageNumber\":1"))
    }

    @Test
    func ollamaDiscoveryAndModelPullUseOnlyTheLocalRuntime() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        ProjectEditorialURLProtocol.configure(contents: [
            #"{"model_info":{"llama.context_length":32768},"capabilities":["completion","vision","tools","thinking"]}"#
        ])
        let capabilities = try await provider.modelCapabilities(for: "installed-by-user")
        #expect(capabilities.maximumContextTokens == 32_768)
        #expect(capabilities.supportsVision == true)
        #expect(capabilities.supportsTools == true)
        #expect(capabilities.supportsThinking == true)

        ProjectEditorialURLProtocol.configure(contents: [#"{"status":"pulling model","completed":50,"total":100}"#])
        try await provider.pullModel(named: "model-picked-by-user") { _ in }
        let requests = ProjectEditorialURLProtocol.capturedRequests()
        #expect(requests.count == 1)
        let body = try #require(JSONSerialization.jsonObject(with: requests[0]) as? [String: Any])
        #expect(body["name"] as? String == "model-picked-by-user")
        #expect(body["stream"] as? Bool == true)
    }

    private func makeFixture() -> Fixture {
        var project = ProjectDocument(name: "Workroo")
        let interview = MediaAsset(
            name: "C0046 interview",
            path: "/private/source/interview.mov",
            duration: RationalTime(value: 30, timescale: 1),
            width: 3_840,
            height: 2_160,
            nominalFrameRate: 25
        )
        let broll = MediaAsset(
            name: "Outdoor cutaway",
            path: "/private/source/broll.mov",
            duration: RationalTime(value: 10, timescale: 1),
            width: 1_920,
            height: 1_080,
            nominalFrameRate: 25
        )
        project.mediaAssets = [interview, broll]
        let captions = [
            Caption(trackID: project.captionTrack!.id, startFrame: 10, endFrame: 35, text: "First thought about outdoor work."),
            Caption(trackID: project.captionTrack!.id, startFrame: 50, endFrame: 75, text: "Second thought about outdoor work."),
            Caption(trackID: project.captionTrack!.id, startFrame: 100, endFrame: 125, text: "Third thought about outdoor work.")
        ]
        project.captions = captions
        return Fixture(
            project: project,
            interviewAssetID: interview.id,
            brollAssetID: broll.id,
            videoTrackID: project.videoTrack!.id,
            firstCaptionID: captions[0].id,
            secondCaptionID: captions[1].id,
            thirdCaptionID: captions[2].id
        )
    }

    private func responseJSON(_ value: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
    }

    private func triageResponseJSON(_ beatIDs: [String]) throws -> String {
        let value = Dictionary(uniqueKeysWithValues: beatIDs.prefix(12).enumerated().map { index, beatID in
            ("candidate\(index + 1)", beatID as Any)
        })
        return try responseJSON(value)
    }

    private struct Fixture {
        var project: ProjectDocument
        var interviewAssetID: UUID
        var brollAssetID: UUID
        var brollSegment: ProjectEditorialFootageSegment {
            ProjectEditorialFootageSegment(
                context: ProjectEditorialSegmentContext(
                    id: "broll-segment-1", assetID: brollAssetID, sourceName: "Outdoor cutaway",
                    semanticDescription: "A sampled frame from an outdoor cutaway.",
                    availableDurationSeconds: 8,
                    visualLabels: [ProjectVisualLabel(name: "outdoor", confidence: 0.78)]
                ),
                sourceStartFrame: 50,
                durationFrames: 200
            )
        }
        var interviewSegment: ProjectEditorialFootageSegment {
            ProjectEditorialFootageSegment(
                context: ProjectEditorialSegmentContext(
                    id: "interview-segment-1", assetID: interviewAssetID, sourceName: "C0046 interview",
                    semanticDescription: "Interview sample.", availableDurationSeconds: 5,
                    visualLabels: []
                ),
                sourceStartFrame: 0,
                durationFrames: 125
            )
        }
        var videoTrackID: UUID
        var firstCaptionID: UUID
        var secondCaptionID: UUID
        var thirdCaptionID: UUID
    }

}

private final class ProjectEditorialURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responseContents: [String] = []
    nonisolated(unsafe) private static var requests: [Data] = []

    static func configure(contents: [String]) {
        lock.lock()
        defer { lock.unlock() }
        responseContents = contents
        requests = []
    }

    static func capturedRequests() -> [Data] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "127.0.0.1"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url, let body = bodyData() else {
                throw URLError(.badURL)
            }
            Self.lock.lock()
            Self.requests.append(body)
            guard !Self.responseContents.isEmpty else {
                Self.lock.unlock()
                throw URLError(.cannotParseResponse)
            }
            let content = Self.responseContents.removeFirst()
            Self.lock.unlock()
            let payload: Data
            if url.path == "/api/show" || url.path == "/api/pull" {
                payload = Data((content + (url.path == "/api/pull" ? "\n" : "")).utf8)
            } else {
                payload = try JSONSerialization.data(withJSONObject: ["message": ["role": "assistant", "content": content]])
            }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private func bodyData() -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 8_192)
        defer { buffer.deallocate() }
        var data = Data()
        while true {
            let count = stream.read(buffer, maxLength: 8_192)
            if count < 0 { return nil }
            if count == 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
