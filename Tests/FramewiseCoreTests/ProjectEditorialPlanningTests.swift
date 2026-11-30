import Foundation
@testable import FramewiseCore
import Testing

@Suite("Project-wide local editorial planning", .serialized)
struct ProjectEditorialPlanningTests {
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
    func durationTargetAcceptsOnlySubNanosecondBoundaryNoise() {
        let target = ProjectEditorialDurationTarget(minimumSeconds: 2, maximumSeconds: 4)
        #expect(target.contains(1.999_999_999_5))
        #expect(target.contains(4.000_000_000_5))
        #expect(!target.contains(1.999_999))
        #expect(!target.contains(4.000_001))
    }

    @Test
    func editorialBeatBuilderSplitsCompleteSentencesAndRepairsShortDanglingCueEdges() throws {
        var fixture = makeFixture()
        fixture.project.captions = [
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 0, endFrame: 20, text: "The customer can read this."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 20, endFrame: 40, text: "The mechanic explained the next step."),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 50, endFrame: 70, text: "We invited her to look at the"),
            Caption(trackID: fixture.project.captionTrack!.id, startFrame: 80, endFrame: 105, text: "inspection together.")
        ]

        let request = try ProjectEditorialContextBuilder.request(for: "Tell the story.", in: fixture.project)

        #expect(request.beats.count == 3)
        #expect(request.beats[0].transcript == "The customer can read this.")
        #expect(request.beats[1].transcript == "The mechanic explained the next step.")
        #expect(request.beats[2].transcript == "We invited her to look at the inspection together.")
        #expect(request.beats[2].cueCount == 2)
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
        let orderedBeatIDs = try #require(properties["orderedBeatIDs"] as? [String: Any])
        let itemSchema = try #require(orderedBeatIDs["items"] as? [String: Any])
        #expect(itemSchema["enum"] as? [String] == ["B002", "B003"])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("not offered as eligible candidates"))
        #expect(correction.contains("B001"))
        #expect(!correction.contains("An uncertain phrase from the interview."))
        #expect(!correction.contains("above the 4-second maximum"))
        let initialRequestBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let initialSchema = try #require(initialRequestBody["format"] as? [String: Any])
        let initialProperties = try #require(initialSchema["properties"] as? [String: Any])
        let initialBeatList = try #require(initialProperties["orderedBeatIDs"] as? [String: Any])
        #expect((initialBeatList["items"] as? [String: Any])?["enum"] as? [String] == ["B002", "B003"])
        let initialMessages = try #require(initialRequestBody["messages"] as? [[String: Any]])
        let initialPrompt = (initialMessages.last?["content"] as? String) ?? ""
        #expect(!initialPrompt.contains("An uncertain phrase from the interview."))
        #expect(plan.planningWarnings?.contains(where: { $0.contains("withheld 1 transcript passage") }) == true)
    }

    @Test
    func runtimeCorrectionAddsOnlyNewPassagesToValidatedOutline() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(for: "Tell the interview story clearly.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 2, maximumSeconds: 4)
        let initial = try responseJSON([
            "schemaVersion": 1,
            "intent": "Open with the first complete thought.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001"],
            "closingBeatIDs": []
        ])
        let extensionChoice = try responseJSON([
            "schemaVersion": 1,
            "intent": "Add the next relevant thought after the opening passage.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B002"],
            "closingBeatIDs": [],
            "insertAfterBeatID": "B001"
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [initial, extensionChoice, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")

        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.secondCaptionID])
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        let extensionRequest = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let extensionSchema = try #require(extensionRequest["format"] as? [String: Any])
        let extensionProperties = try #require(extensionSchema["properties"] as? [String: Any])
        let candidateIDs = try #require(extensionProperties["orderedBeatIDs"] as? [String: Any])
        let candidateSchema = try #require(candidateIDs["items"] as? [String: Any])
        #expect(candidateSchema["enum"] as? [String] == ["B002", "B003"])
        let messages = try #require(extensionRequest["messages"] as? [[String: Any]])
        let extensionPrompt = messages.last?["content"] as? String ?? ""
        #expect(extensionPrompt.contains("do not regenerate them"))
        #expect(extensionPrompt.contains("Retained outline evidence"))
        #expect(extensionPrompt.contains("insertAfterBeatID"))
    }

    @Test
    func repeatedRuntimeExtensionIDGetsAFocusedSchemaCorrection() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a concise interview story.", in: fixture.project
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 3, maximumSeconds: 4)

        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Start with the clearest complete thought.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001"],
            "closingBeatIDs": []
        ])
        let extensionResponse = { (beatID: String, insertionID: String) throws -> String in
            try responseJSON([
                "schemaVersion": 1,
                "intent": "Add the next complete idea in the interview.",
                "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
                "primaryAssetID": NSNull(),
                "openingBeatID": NSNull(),
                "orderedBeatIDs": [beatID],
                "closingBeatIDs": [],
                "insertAfterBeatID": insertionID
            ])
        }
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [
            outline,
            try extensionResponse("B002", "B001"),
            try extensionResponse("B002", "B002"), // ignored provider constraint: already retained
            try extensionResponse("B003", "B002"),
            finishing
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(
            baseURL: URL(string: "http://127.0.0.1:11434")!, session: session
        )

        let plan = try await provider.generateProjectPlan(
            for: request,
            model: "small-local-model",
            options: LocalAIPlanningOptions(qualityPreset: .balanced)
        )

        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 5)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.secondCaptionID, fixture.thirdCaptionID])
        let focusedRetry = try #require(try JSONSerialization.jsonObject(with: captured[3]) as? [String: Any])
        let schema = try #require(focusedRetry["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let beatArray = try #require(properties["orderedBeatIDs"] as? [String: Any])
        let itemSchema = try #require(beatArray["items"] as? [String: Any])
        #expect(itemSchema["enum"] as? [String] == ["B003"])
        #expect(beatArray["maxItems"] as? Int == 1)
        let messages = try #require(focusedRetry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("previous extension was rejected"))
        #expect(correction.contains("already retained"))
    }

    @Test
    func runtimeExtensionCapsEachCorrectionAtFourDistinctPassages() async throws {
        var fixture = makeFixture()
        fixture.project.mediaAssets[0].duration = RationalTime(value: 180, timescale: 1)
        fixture.project.captions = (0..<6).map { index in
            Caption(
                trackID: fixture.project.captionTrack!.id,
                startFrame: Int64(index) * 750,
                endFrame: Int64(index + 1) * 750,
                text: "Complete documentary passage number \(index + 1)."
            )
        }
        var request = try ProjectEditorialContextBuilder.request(
            for: "Tell a concise story.", in: fixture.project
        )
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 120, maximumSeconds: 180)
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Open with the first complete passage.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001"],
            "closingBeatIDs": []
        ])
        let extensionChoice = try responseJSON([
            "schemaVersion": 1,
            "intent": "Add four distinct passages that develop the story.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B002", "B003", "B004", "B005"],
            "closingBeatIDs": [],
            "insertAfterBeatID": "B001"
        ])
        let noNarrativeIssues = try responseJSON(["issues": []])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        let review = try responseJSON(["strengths": [], "risks": []])
        ProjectEditorialURLProtocol.configure(contents: [outline, extensionChoice, noNarrativeIssues, finishing, review])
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

        #expect(plan.orderedBeatIDs.count == 5)
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 5)
        let extensionRequest = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let extensionSchema = try #require(extensionRequest["format"] as? [String: Any])
        let properties = try #require(extensionSchema["properties"] as? [String: Any])
        let beatIDs = try #require(properties["orderedBeatIDs"] as? [String: Any])
        #expect(beatIDs["maxItems"] as? Int == 4)
        #expect(beatIDs["minItems"] as? Int == 2)
        let messages = try #require(extensionRequest["messages"] as? [[String: Any]])
        let extensionPrompt = messages.last?["content"] as? String ?? ""
        #expect(extensionPrompt.contains("Add no more than 4 distinct passages"))
        #expect(extensionPrompt.contains("another bounded extension"))
        #expect(extensionPrompt.contains("pauseBeforeSeconds"))
        #expect(extensionPrompt.contains("possibleIncompleteEnding"))
    }

    @Test
    func runtimeOverflowExcludesOnlyFailedAdditionAndRetriesTheExtension() async throws {
        var fixture = makeFixture()
        fixture.project.captions.append(Caption(
            trackID: fixture.project.captionTrack!.id,
            startFrame: 150,
            endFrame: 175,
            text: "A fourth complete interview thought."
        ))
        var request = try ProjectEditorialContextBuilder.request(for: "Make a concise interview cut.", in: fixture.project)
        request.requestedDuration = ProjectEditorialDurationTarget(minimumSeconds: 2, maximumSeconds: 4)
        request.beats[0].startSeconds = 0
        request.beats[0].endSeconds = 1
        request.beats[1].startSeconds = 1
        request.beats[1].endSeconds = 6
        request.beats[2].startSeconds = 6
        request.beats[2].endSeconds = 7
        request.beats[3].startSeconds = 7
        request.beats[3].endSeconds = 8
        let outline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Open with the first complete interview thought.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": "A001",
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B001"],
            "closingBeatIDs": []
        ])
        let tooLongExtension = try responseJSON([
            "schemaVersion": 1,
            "intent": "Add the longer second thought.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B002"],
            "closingBeatIDs": [],
            "insertAfterBeatID": "B001"
        ])
        let correctedExtension = try responseJSON([
            "schemaVersion": 1,
            "intent": "Add a concise distinct follow-up thought.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B003"],
            "closingBeatIDs": [],
            "insertAfterBeatID": "B001"
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        let noNarrativeIssues = try responseJSON(["issues": []])
        let review = try responseJSON(["strengths": [], "risks": []])
        ProjectEditorialURLProtocol.configure(contents: [outline, tooLongExtension, correctedExtension, noNarrativeIssues, finishing, review])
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

        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.thirdCaptionID])
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 6)
        let retryRequest = try #require(try JSONSerialization.jsonObject(with: captured[2]) as? [String: Any])
        let retrySchema = try #require(retryRequest["format"] as? [String: Any])
        let retryProperties = try #require(retrySchema["properties"] as? [String: Any])
        let candidateList = try #require(retryProperties["orderedBeatIDs"] as? [String: Any])
        let candidateSchema = try #require(candidateList["items"] as? [String: Any])
        #expect(candidateSchema["enum"] as? [String] == ["B003", "B004"])
        let messages = try #require(retryRequest["messages"] as? [[String: Any]])
        let retryPrompt = messages.last?["content"] as? String ?? ""
        #expect(retryPrompt.contains("above the 4-second maximum"))
        #expect(retryPrompt.contains("only new complete passages"))
        #expect(retryProperties["insertAfterBeatID"] != nil)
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
    func runtimeMissRetriesOnlyTheNarrativeOutline() async throws {
        let fixture = makeFixture()
        let request = try ProjectEditorialContextBuilder.request(
            for: "Make a concise 1–2 second cut.", in: fixture.project
        )
        let tooLongOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Tell the complete small story.",
            "summary": "Select every available thought despite the requested short documentary runtime.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002", "B003"]
        ])
        let correctedOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Keep the essential point.",
            "summary": "Keep two complete interview thoughts within the requested short runtime.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B003"]
        ])
        let finishingJSON = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [tooLongOutline, correctedOutline, finishingJSON])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs == [fixture.firstCaptionID, fixture.thirdCaptionID])
        let correctionBody = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let correctionSchema = try #require(correctionBody["format"] as? [String: Any])
        let correctionProperties = try #require(correctionSchema["properties"] as? [String: Any])
        let correctedBeatLimit = try #require(correctionProperties["orderedBeatIDs"] as? [String: Any])
        #expect(correctedBeatLimit["maxItems"] as? Int == 2)
        #expect(correctedBeatLimit["items"] as? [String: Any] != nil)
        let beatIDSchema = try #require(correctedBeatLimit["items"] as? [String: Any])
        #expect(beatIDSchema["enum"] as? [String] == ["B001", "B003"])
        let correctionMessages = try #require(correctionBody["messages"] as? [[String: Any]])
        let correction = correctionMessages.last?["content"] as? String ?? ""
        #expect(correction.contains("3.00 seconds"))
        #expect(correction.contains("inside the requested 1–2 range"))
        #expect(correction.contains("permits at most 2 beat IDs"))
        #expect(correction.contains("excluded from the retry schema"))
        #expect(correction.contains("B002"))
        let outlineBody = try #require(try JSONSerialization.jsonObject(with: captured[0]) as? [String: Any])
        let schema = try #require(outlineBody["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let beatsSchema = try #require(properties["orderedBeatIDs"] as? [String: Any])
        #expect(beatsSchema["maxItems"] as? Int == 3)
        let openingSchema = try #require(properties["openingBeatID"] as? [String: Any])
        #expect(openingSchema["type"] as? String == "null")
        #expect(properties["closingBeatID"] == nil)
        #expect((beatsSchema["maxItems"] as? Int ?? 0) <= LocalAIPlanningOptions().budget(hardware: .current).maximumBeats)
        #expect(correction.contains("Targeted correction for the narrative outline only"))
        #expect(correction.contains("Available transcript candidates"))
    }

    @Test
    func runtimeShortfallCorrectionReportsTheMeasuredGapWithoutAskingModelForTiming() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Make a 2–3-minute documentary.", in: fixture.project
        )
        request.beats[0].startSeconds = 0
        request.beats[0].endSeconds = 60
        request.beats[1].startSeconds = 60
        request.beats[1].endSeconds = 119.6
        request.beats[2].startSeconds = 119.6
        request.beats[2].endSeconds = 149.6
        let shortOutline = try responseJSON([
            "schemaVersion": 1,
            "intent": "Introduce the idea clearly.",
            "summary": "Use two complete statements that establish the situation and the main consequence.",
            "primaryAssetID": "A001",
            "orderedBeatIDs": ["B001", "B002"]
        ])
        let runtimeExtension = try responseJSON([
            "schemaVersion": 1,
            "intent": "Add the complete closing thought after the retained passages.",
            "summary": "Synopsis withheld; the editor uses only the brief and supplied transcript evidence.",
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B003"],
            "closingBeatIDs": [],
            "insertAfterBeatID": "B002"
        ])
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [shortOutline, runtimeExtension, finishing])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProjectEditorialURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let plan = try await provider.generateProjectPlan(for: request, model: "small-local-model")
        let captured = ProjectEditorialURLProtocol.capturedRequests()
        #expect(captured.count == 3)
        #expect(plan.orderedBeatIDs.count == 3)
        let correction = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let messages = try #require(correction["messages"] as? [[String: Any]])
        let text = messages.last?["content"] as? String ?? ""
        #expect(text.contains("119.60 seconds"))
        #expect(text.contains("0.40 seconds below the 120-second minimum"))
        #expect(text.contains("Aim near 150 seconds"))
        #expect(text.contains("do not regenerate them"))
        #expect(text.contains("Retained outline evidence"))
        #expect(text.contains("do not calculate durations or timestamps"))
        let schema = try #require(correction["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let beatList = try #require(properties["orderedBeatIDs"] as? [String: Any])
        #expect(beatList["minItems"] as? Int == 1)
        #expect(beatList["maxItems"] as? Int == 1)
        let beatIDs = try #require(beatList["items"] as? [String: Any])
        #expect(beatIDs["enum"] as? [String] == ["B003"])
    }

    @Test
    func documentaryRuntimeCorrectionLeavesRoomBelowTheUpperLimit() async throws {
        var fixture = makeFixture()
        fixture.project.mediaAssets[0].duration = RationalTime(value: 400, timescale: 1)
        var request = try ProjectEditorialContextBuilder.request(
            for: "Make a 2–3-minute documentary.", in: fixture.project
        )
        let seed = try #require(request.beats.first)
        request.beats = (0..<10).map { index in
            var beat = seed
            beat.id = UUID()
            beat.startSeconds = Double(index) * 40
            beat.endSeconds = beat.startSeconds + 40
            beat.transcript = "Complete interview thought number \(index + 1) with enough context for the viewer."
            return beat
        }
        let outline = { (beatIDs: [String], summary: String) throws -> String in
            try responseJSON([
                "schemaVersion": 1,
                "intent": "Keep the complete documentary story clear.",
                "summary": summary,
                "primaryAssetID": "A001",
                "orderedBeatIDs": beatIDs
            ])
        }
        let finishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [
            try outline((1...5).map { String(format: "B%03d", $0) }, "The five long interview thoughts exceed the requested documentary runtime by a clear margin."),
            try outline((2...5).map { String(format: "B%03d", $0) }, "Four complete thoughts retain the central idea within a measured documentary runtime."),
            finishing
        ])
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
        #expect(plan.orderedBeatIDs.count == 4)
        let retry = try #require(try JSONSerialization.jsonObject(with: captured[1]) as? [String: Any])
        let retrySchema = try #require(retry["format"] as? [String: Any])
        let properties = try #require(retrySchema["properties"] as? [String: Any])
        let beatList = try #require(properties["orderedBeatIDs"] as? [String: Any])
        #expect(beatList["maxItems"] as? Int == 4)
        let beatIDSchema = try #require(beatList["items"] as? [String: Any])
        #expect(!(beatIDSchema["enum"] as? [String] ?? []).contains("B001"))
        let correctionMessages = try #require(retry["messages"] as? [[String: Any]])
        let correction = correctionMessages.last?["content"] as? String ?? ""
        #expect(correction.contains("200.00 seconds"))
        #expect(correction.contains("20.00 seconds above the 180-second maximum"))
        #expect(correction.contains("aim near 150 seconds"))
        #expect(correction.contains("Do not calculate durations or timestamps"))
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
        let orderedSchema = try #require(properties["orderedBeatIDs"] as? [String: Any])
        #expect(orderedSchema["uniqueItems"] as? Bool == true)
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
        let beatList = try #require(properties["orderedBeatIDs"] as? [String: Any])
        #expect(beatList["maxItems"] as? Int == 2)
        let itemSchema = try #require(beatList["items"] as? [String: Any])
        #expect(itemSchema["enum"] as? [String] == ["B002", "B003"])
        let messages = try #require(retry["messages"] as? [[String: Any]])
        let correction = messages.last?["content"] as? String ?? ""
        #expect(correction.contains("repeated transcript beat IDs"))
        #expect(correction.contains("The schema excludes B001"))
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
        #expect(correction.contains("Correct only the invalid outline decisions"))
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
        request.beats[1].minimumWordTranscriptionConfidence = 0.12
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
        #expect(initialUser.contains("\"minWordConfidence\":0.12"))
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
    func maximumQualityCanTightenAnOutlineAcrossTwoTargetedRuntimeRetries() async throws {
        let fixture = makeFixture()
        var request = try ProjectEditorialContextBuilder.request(
            for: "Make a concise 2–4 second cut.", in: fixture.project
        )
        let seed = try #require(request.beats.first)
        request.beats = (0..<10).map { index in
            var beat = seed
            beat.id = UUID()
            beat.transcript = "Complete thought \(index + 1)."
            beat.startSeconds = Double(index) * 4
            beat.endSeconds = beat.startSeconds + (index < 3 ? 1 : 2.5)
            return beat
        }
        let outline = { (ids: [String], summary: String) throws -> String in
            try responseJSON([
                "schemaVersion": 1,
                "intent": "Keep the central thought.",
                "summary": summary,
                "primaryAssetID": "A001",
                "orderedBeatIDs": ids
            ])
        }
        let finishingJSON = try responseJSON([
            "brollPlacements": [], "openingTitleText": NSNull(), "dialogueGainDB": NSNull()
        ])
        ProjectEditorialURLProtocol.configure(contents: [
            try outline(["B001", "B004", "B005"], "Select the strongest complete ideas from the full interview."),
            try outline(["B005", "B006"], "Keep two complete ideas that explain the issue clearly."),
            try outline(["B006"], "Keep the clearest complete idea with enough context."),
            try responseJSON(["issues": []]),
            finishingJSON,
            try responseJSON(["strengths": [], "risks": []])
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
        #expect(plan.orderedBeatIDs == [request.beats[5].id])
        for (requestIndex, expectedLimit) in [(1, 2), (2, 1)] {
            let body = try #require(try JSONSerialization.jsonObject(with: captured[requestIndex]) as? [String: Any])
            let schema = try #require(body["format"] as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            let beatArray = try #require(properties["orderedBeatIDs"] as? [String: Any])
            #expect(beatArray["maxItems"] as? Int == expectedLimit)
            let beatIDSchema = try #require(beatArray["items"] as? [String: Any])
            let excluded = beatIDSchema["enum"] as? [String] ?? []
            #expect(!excluded.contains("B004"))
            if requestIndex == 2 { #expect(!excluded.contains("B005")) }
        }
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
        #expect(correction.contains("complete, transcript-supported passages"))
        #expect(correction.contains("calculate timestamps"))
        let correctionSchema = try #require(correctionBody["format"] as? [String: Any])
        let correctionProperties = try #require(correctionSchema["properties"] as? [String: Any])
        let orderedBeatIDs = try #require(correctionProperties["orderedBeatIDs"] as? [String: Any])
        let allowed = try #require(orderedBeatIDs["items"] as? [String: Any])
        #expect(!(allowed["enum"] as? [String] ?? []).contains("B002"))
        #expect(plan.planningWarnings?.first?.contains("independent narrative review flagged 1 passage") == true)
    }

    @Test
    func runtimeNarrativeReviewReplacesOnlyFlaggedBeatAndRetainsOtherStoryBeats() async throws {
        var fixture = makeFixture()
        let fourthCaptionID = UUID()
        let trackID = fixture.project.captionTrack!.id
        fixture.project.captions = [
            Caption(id: fixture.firstCaptionID, trackID: trackID, startFrame: 0, endFrame: 1_500, text: "The workshop has served this neighborhood for years."),
            Caption(id: fixture.secondCaptionID, trackID: trackID, startFrame: 1_500, endFrame: 3_000, text: "An unrelated passage about an old television."),
            Caption(id: fixture.thirdCaptionID, trackID: trackID, startFrame: 3_000, endFrame: 4_500, text: "Customers come back because they can trust the mechanic."),
            Caption(id: fourthCaptionID, trackID: trackID, startFrame: 4_500, endFrame: 6_000, text: "Clear progress photos help customers understand the repair.")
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
            "primaryAssetID": NSNull(),
            "openingBeatID": NSNull(),
            "orderedBeatIDs": ["B004"],
            "closingBeatIDs": [],
            "insertAfterBeatID": "B001"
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
        let orderedBeatIDs = try #require(correctionProperties["orderedBeatIDs"] as? [String: Any])
        #expect((orderedBeatIDs["items"] as? [String: Any])?["enum"] as? [String] == ["B004"])
        let messages = try #require(correctionBody["messages"] as? [[String: Any]])
        let correctionText = (messages.last?["content"] as? String) ?? ""
        #expect(correctionText.contains("marked these passages for replacement: B002"))
        #expect(correctionText.contains("retained narrative"))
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
        let secondMessages = try #require(second["messages"] as? [[String: Any]])
        let userMessage = try #require(secondMessages.last)
        let imagePayloads = try #require(userMessage["images"] as? [String])
        #expect(imagePayloads == frames.map { $0.base64EncodedString() })
        #expect((userMessage["content"] as? String ?? "").contains("Targeted correction for this visual segment only"))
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
            summary: "A wide exterior shot."
        )
        try cache.store(suggestion, for: key)

        #expect(cache.load(for: key) == suggestion)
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
            analysisRevision: "ordered-three-frame-v2"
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
    func runtimeExtensionSelectionCapacityScalesWithThePlanningBudget() {
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionBeatCount(outputTokenBudget: 768, contextTokens: 4_096) == 4)
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionBeatCount(outputTokenBudget: 2_048, contextTokens: 8_192) == 4)
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionBeatCount(outputTokenBudget: 4_096, contextTokens: 8_192) == 4)
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionBeatCount(outputTokenBudget: 4_096, contextTokens: 32_768) == 12)
    }

    @Test
    func initialOutlineCapacityScalesWithContextAndOutputBudget() {
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 4_096, outputTokenBudget: 768
        ) == 4)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 8_192, outputTokenBudget: 4_096
        ) == 4)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 11_264, outputTokenBudget: 4_096
        ) == 5)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 180, contextTokens: 32_768, outputTokenBudget: 4_096
        ) == 16)
        #expect(OllamaCreativePlanProvider.maximumInitialOutlineBeatCount(
            maximumTotalBeats: 5, contextTokens: 32_768, outputTokenBudget: 4_096
        ) == 5)
    }

    @Test
    func runtimeExtensionRetryAllowanceIncludesBoundedCorrectionHeadroom() {
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionRetryCount(
            maximumTotalBeats: 3, initialBeatCount: 3, maximumGroupSize: 8
        ) == 6)
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionRetryCount(
            maximumTotalBeats: 40, initialBeatCount: 8, maximumGroupSize: 12
        ) == 7)
        #expect(OllamaCreativePlanProvider.maximumRuntimeExtensionRetryCount(
            maximumTotalBeats: 180, initialBeatCount: 8, maximumGroupSize: 4
        ) == 12)
        #expect(OllamaCreativePlanProvider.maximumTotalTargetedRetryCount(
            maximumRuntimeExtensionRounds: 12, baseTargetedRetries: 6
        ) == 18)
        #expect(OllamaCreativePlanProvider.maximumTotalTargetedRetryCount(
            maximumRuntimeExtensionRounds: 4, baseTargetedRetries: 1
        ) == 16)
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
        let request = try ProjectEditorialContextBuilder.request(
            for: "A short reflective profile.", in: fixture.project,
            footageSegments: [fixture.brollSegment]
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
        #expect(correction.contains("Targeted correction for the finishing plan"))
        #expect(correction.contains("does not support the anchored dialogue"))
        #expect(correction.contains("wheel"))
        #expect(correction.contains("fresh air"))
        #expect(correction.contains("S001"))
        let correctionSchema = try #require(correctionBody["format"] as? [String: Any])
        let correctionProperties = try #require(correctionSchema["properties"] as? [String: Any])
        let placementSchema = try #require(correctionProperties["brollPlacements"] as? [String: Any])
        #expect(placementSchema["maxItems"] as? Int == 0)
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
        #expect(plan.planningWarnings?.first?.contains("optional B-roll") == true)
        #expect(plan.planningWarnings?.first?.contains(fixture.brollSegment.context.sourceName) == true)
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
    func maximumQualityUsesAnotherFinishingOnlyRetryAfterRepeatedSegmentIDs() async throws {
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
        let correctedFinishing = try responseJSON([
            "brollPlacements": [], "openingTitleText": "Workroo", "dialogueGainDB": -2
        ])
        let review = try JSONEncoder().encode(ProjectEditorialReview(strengths: [], risks: []))
        ProjectEditorialURLProtocol.configure(contents: [
            outlineJSON, try responseJSON(["issues": []]), duplicateFinishing, duplicateFinishing, correctedFinishing,
            String(decoding: review, as: UTF8.self)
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

        #expect(captured.count == 6)
        #expect(plan.brollPlacements.isEmpty)
        #expect(plan.openingTitleText == "Workroo")
        let retrySchema = try #require(try JSONSerialization.jsonObject(with: captured[3]) as? [String: Any])
        let firstCorrectionMessages = try #require(retrySchema["messages"] as? [[String: Any]])
        let firstCorrection = firstCorrectionMessages.last?["content"] as? String ?? ""
        #expect(firstCorrection.contains("same segment ID was selected more than once"))
        let schema = try #require(retrySchema["format"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let placements = try #require(properties["brollPlacements"] as? [String: Any])
        #expect(placements["maxItems"] as? Int == 0)
        let retryBody = try #require(try JSONSerialization.jsonObject(with: captured[4]) as? [String: Any])
        let retryMessages = try #require(retryBody["messages"] as? [[String: Any]])
        let correction = retryMessages.last?["content"] as? String ?? ""
        #expect(correction.contains("Targeted correction for the finishing plan only"))
        #expect(correction.contains("unknown footage segment ID S001"))
        #expect(correction.contains("Original validated context and allowed IDs"))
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
        #expect((retryMessages.last?["content"] as? String)?.contains("Targeted correction for the finishing plan") == true)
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
