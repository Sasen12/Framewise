import Foundation
import AppKit
@testable import FramewiseCore
import Testing

@Suite("Constrained local creative planning", .serialized)
struct CreativePlanningTests {
    @Test
    func mentorVisualIntentSelectsPairedFramesForImageComparisonsOnly() {
        #expect(EditingMentorVisualRequest.needsSourceProgramComparison(for: "Compare the source and finished grade."))
        #expect(EditingMentorVisualRequest.needsSourceProgramComparison(for: "Does this crop look better?"))
        #expect(EditingMentorVisualRequest.needsSourceProgramComparison(for: "Is the image too cool?"))
        #expect(!EditingMentorVisualRequest.needsSourceProgramComparison(for: "What are the people doing?"))
        #expect(!EditingMentorVisualRequest.needsSourceProgramComparison(for: "How do I improve the pacing?"))
    }

    @Test
    func mentorFrameIntentSeparatesVisualInspectionFromTextAndAudioQuestions() {
        #expect(EditingMentorVisualRequest.needsFrameGroundedContext(for: "What is happening in this shot?"))
        #expect(EditingMentorVisualRequest.needsFrameGroundedContext(for: "Is this framing good?"))
        #expect(EditingMentorVisualRequest.needsFrameGroundedContext(for: "Does my caption appear on screen?"))
        #expect(EditingMentorVisualRequest.needsFrameGroundedContext(for: "Compare the source and finished grade."))
        #expect(EditingMentorVisualRequest.asksAboutTextOverlays(for: "Does my caption appear on screen?"))
        #expect(!EditingMentorVisualRequest.asksAboutTextOverlays(for: "What is happening in this shot?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "How do I fade dialogue audio?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "What does he say in this clip?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "Which exact Framewise keyboard shortcut splits a clip?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "What does this caption say?"))
        #expect(!EditingMentorVisualRequest.asksAboutTextOverlays(for: "What does this caption say?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "Does the caption transcript match what was said?"))
        #expect(EditingMentorVisualRequest.needsFrameGroundedContext(for: "Do my captions appear on screen?"))
    }

    @Test
    func mentorCutQuestionsUseBoundaryInspectionWithoutOverclassifyingShorteningRequests() {
        #expect(EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Does this transition feel smooth?"))
        #expect(EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Is this cut between the shots abrupt?"))
        #expect(EditingMentorVisualRequest.needsFrameGroundedContext(for: "How is the continuity at this edit point?"))
        #expect(!EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Can you cut two seconds from the end?"))
        #expect(!EditingMentorVisualRequest.needsCutBoundaryInspection(for: "How do I fade dialogue audio?"))
        #expect(!EditingMentorVisualRequest.needsCutBoundaryInspection(for: "How do I smooth an audio transition between songs?"))
        #expect(!EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Does this cut sound smooth?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "Does this cut sound smooth?"))
        #expect(EditingMentorAudioRequest.needsGroundedAudioContext(for: "Does this cut sound smooth?"))
        #expect(EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Does the audio transition between these shots feel smooth?"))
    }

    @Test
    func mentorAudioIntentSelectsSavedAudioEvidenceWithoutTreatingTranscriptQuestionsAsListening() {
        #expect(EditingMentorAudioRequest.needsGroundedAudioContext(for: "Is the dialogue too quiet compared with the music?"))
        #expect(EditingMentorAudioRequest.needsGroundedAudioContext(for: "Should I normalize this clip to -16 LUFS?"))
        #expect(EditingMentorAudioRequest.needsGroundedAudioContext(for: "Are the audio levels clipping?"))
        #expect(EditingMentorAudioRequest.needsGroundedAudioContext(for: "Can you make this voice clearer?"))
        #expect(EditingMentorAudioRequest.needsGroundedAudioContext(for: "Is there room echo or background hiss?"))
        #expect(!EditingMentorAudioRequest.needsGroundedAudioContext(for: "What does he say in this clip?"))
        #expect(!EditingMentorAudioRequest.needsGroundedAudioContext(for: "What is happening in this shot?"))
    }

    @Test
    func mentorBoundaryAnalyzerFindsNearbyHardCutsAndRejectsDistantEdits() throws {
        var fixture = makeFixture()
        fixture.project.clips[0].durationFrames = 100
        let incoming = TimelineClip(
            assetID: fixture.assetID,
            trackID: fixture.project.videoTrack!.id,
            timelineStartFrame: 100,
            durationFrames: 100
        )
        fixture.project.clips.append(incoming)

        let boundary = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: fixture.project,
            selectedClipID: fixture.videoID,
            focusFrame: 99,
            toleranceFrames: 2
        ))
        #expect(boundary.kind == .hardCut)
        #expect(boundary.startFrame == 100)
        #expect(boundary.endFrame == 100)
        #expect(boundary.beforeClipID == fixture.videoID)
        #expect(boundary.afterClipID == incoming.id)
        #expect(boundary.sampleFrames(projectDurationFrames: fixture.project.durationFrames) == [99, 100])
        #expect(MentorCutBoundaryAnalyzer.nearest(
            in: fixture.project,
            selectedClipID: fixture.videoID,
            focusFrame: 150,
            toleranceFrames: 2
        ) == nil)

        var overlayFixture = makeFixture()
        let brollTrack = TimelineTrack(name: "V2", kind: .video)
        overlayFixture.project.tracks.insert(brollTrack, at: 1)
        let broll = TimelineClip(
            assetID: overlayFixture.assetID,
            trackID: brollTrack.id,
            timelineStartFrame: 100,
            durationFrames: 50
        )
        overlayFixture.project.clips.append(broll)
        let overlayBoundary = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: overlayFixture.project,
            selectedClipID: overlayFixture.videoID,
            focusFrame: 100
        ))
        #expect(overlayBoundary.kind == .pictureLayerChange)
        #expect(overlayBoundary.beforeClipID == overlayFixture.videoID)
        #expect(overlayBoundary.afterClipID == broll.id)
    }

    @Test
    func mentorBoundaryAnalyzerFindsDissolvesAndStandaloneFades() throws {
        var fixture = makeFixture()
        let upperTrack = TimelineTrack(name: "V2", kind: .video)
        fixture.project.tracks.insert(upperTrack, at: 1)
        fixture.project.clips[0].durationFrames = 106
        fixture.project.clips[0].videoFadeOutFrames = 12
        let incoming = TimelineClip(
            assetID: fixture.assetID,
            trackID: upperTrack.id,
            timelineStartFrame: 94,
            durationFrames: 106,
            videoFadeInFrames: 12
        )
        fixture.project.clips.append(incoming)

        let dissolve = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: fixture.project,
            selectedClipID: fixture.videoID,
            focusFrame: 100
        ))
        #expect(dissolve.kind == .dissolve)
        #expect(dissolve.startFrame == 94)
        #expect(dissolve.endFrame == 106)
        #expect(dissolve.sampleFrames(projectDurationFrames: fixture.project.durationFrames) == [93, 100, 106])

        var overlayFadeFixture = makeFixture()
        let overlayTrack = TimelineTrack(name: "V2", kind: .video)
        overlayFadeFixture.project.tracks.insert(overlayTrack, at: 1)
        overlayFadeFixture.project.clips.append(TimelineClip(
            assetID: overlayFadeFixture.assetID,
            trackID: overlayTrack.id,
            timelineStartFrame: 100,
            durationFrames: 50,
            videoFadeInFrames: 10
        ))
        let overlayFade = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: overlayFadeFixture.project,
            selectedClipID: overlayFadeFixture.videoID,
            focusFrame: 105
        ))
        #expect(overlayFade.kind == .dissolve)
        #expect(overlayFade.durationFrames == 10)
        #expect(overlayFade.sampleFrames(projectDurationFrames: overlayFadeFixture.project.durationFrames) == [99, 105, 110])

        var fadeFixture = makeFixture()
        fadeFixture.project.clips[0].timelineStartFrame = 50
        fadeFixture.project.clips[0].durationFrames = 100
        fadeFixture.project.clips[0].videoFadeInFrames = 10
        let fade = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: fadeFixture.project,
            selectedClipID: fadeFixture.videoID,
            focusFrame: 55
        ))
        #expect(fade.kind == .fadeIn)
        #expect(fade.sampleFrames(projectDurationFrames: fadeFixture.project.durationFrames) == [49, 55, 60])
        #expect(MentorCutBoundaryAnalyzer.nearest(
            in: fadeFixture.project,
            selectedClipID: fadeFixture.videoID,
            focusFrame: 90
        ) == nil)

        fadeFixture.project.clips[0].videoFadeInFrames = nil
        fadeFixture.project.clips[0].videoFadeOutFrames = 10
        let fadeOut = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: fadeFixture.project,
            selectedClipID: fadeFixture.videoID,
            focusFrame: 145
        ))
        #expect(fadeOut.kind == .fadeOut)
        #expect(fadeOut.sampleFrames(projectDurationFrames: fadeFixture.project.durationFrames) == [139, 145, 150])
    }

    @Test
    func cutInspectionContextLabelsCaptionAndAudioEvidenceHonestly() throws {
        var fixture = makeFixture()
        fixture.project.clips[0].durationFrames = 100
        let incoming = TimelineClip(
            assetID: fixture.assetID,
            trackID: fixture.project.videoTrack!.id,
            timelineStartFrame: 100,
            durationFrames: 100
        )
        fixture.project.clips.append(incoming)
        fixture.project.captions = [Caption(
            trackID: fixture.project.captionTrack!.id,
            startFrame: 95,
            endFrame: 125,
            text: "We launched the next version."
        )]
        let boundary = try #require(MentorCutBoundaryAnalyzer.nearest(
            in: fixture.project,
            selectedClipID: fixture.videoID,
            focusFrame: 100
        ))
        let frame = ProjectVisualFrameSample(jpegData: Data([1]), timelineTime: RationalTime(value: 100, timescale: 25))
        let audioTrackID = try #require(fixture.project.audioTrack?.id)
        let meter = AudioMeterReading(
            leftPeakDBFS: -3, rightPeakDBFS: -4,
            leftRMSDBFS: -12, rightRMSDBFS: -13,
            channelCount: 2
        )
        let context = EditingMentorContextBuilder.cutBoundaryInspectionSummary(
            project: fixture.project,
            focusFrame: 100,
            selectedClipID: fixture.videoID,
            boundary: boundary,
            visualFrameSamples: [frame],
            audioTrackMeterReadings: [audioTrackID: meter],
            audioMetersCapturedDuringPlayback: true
        )
        #expect(context.contains("Hard cut"))
        #expect(context.contains("after cut"))
        #expect(context.contains("We launched the next version."))
        #expect(context.contains("automatic text may be inaccurate"))
        #expect(context.contains("no raw audio is attached"))
        #expect(context.contains("Live preview meter snapshots captured during playback"))
        #expect(context.contains("-3.0 / -4.0 dBFS"))
        #expect(context.contains("not isolated to this cut"))
    }

    @Test
    func audioInspectionContextUsesSavedLoudnessAndMixerEvidenceWithExplicitLimits() throws {
        var fixture = makeFixture()
        let audioIndex = try #require(fixture.project.clips.firstIndex(where: { $0.id == fixture.audioID }))
        fixture.project.clips[audioIndex].audioGain = pow(10, -6.0 / 20)
        fixture.project.clips[audioIndex].integratedLoudnessLUFS = -20.4
        fixture.project.clips[audioIndex].audioNormalizationGainDB = 1.5
        fixture.project.clips[audioIndex].normalizationTargetLUFS = -16
        fixture.project.clips[audioIndex].audioFadeOutFrames = 25
        let audioTrack = try #require(fixture.project.tracks.first(where: { $0.id == fixture.project.clips[audioIndex].trackID }))
        let trackIndex = try #require(fixture.project.tracks.firstIndex(where: { $0.id == audioTrack.id }))
        fixture.project.tracks[trackIndex].audioGainDB = -2
        fixture.project.tracks[trackIndex].audioPan = -0.25
        fixture.project.tracks[trackIndex].audioLowEQDB = 1
        fixture.project.tracks[trackIndex].audioMidEQDB = -2
        fixture.project.tracks[trackIndex].audioHighEQDB = 0.5
        fixture.project.tracks[trackIndex].audioCompressorRatio = 3
        fixture.project.tracks[trackIndex].audioCompressorThresholdDB = -18
        fixture.project.tracks[trackIndex].isSoloed = true
        let meter = AudioMeterReading(
            leftPeakDBFS: -1.2, rightPeakDBFS: -2.1,
            leftRMSDBFS: -14.0, rightRMSDBFS: -15.0,
            channelCount: 2
        )

        let context = EditingMentorContextBuilder.audioInspectionSummary(
            project: fixture.project,
            focusFrame: 20,
            selectedClipID: fixture.videoID,
            audioTrackMeterReadings: [audioTrack.id: meter],
            audioMetersCapturedDuringPlayback: true
        )

        #expect(context.contains("Audio-grounded context only"))
        #expect(context.contains("No raw audio"))
        #expect(context.contains("source-range LUFS -20.4"))
        #expect(context.contains("before clip and track processing"))
        #expect(context.contains("value may be stale after trimming"))
        #expect(context.contains("normalization gain 1.5 dB, target -16.0 LUFS"))
        #expect(context.contains("clip gain -6.0 dB"))
        #expect(context.contains("track gain -2.0 dB"))
        #expect(context.contains("pan L25%"))
        #expect(context.contains("EQ low/mid/high 1.0/-2.0/0.5 dB"))
        #expect(context.contains("compressor 3.0:1 at -18.0 dB"))
        #expect(context.contains("fade out 00:01.00"))
        #expect(context.contains("Live per-track preview meters captured when the question was sent"))
        #expect(context.contains("not isolated clip levels or export true peak"))
        #expect(context.contains("No waveform-derived quiet regions, frequency distribution, or continuous audio review"))
        #expect(!context.contains("/private/source/"))
        #expect(context.count <= 3_500)

        var crowdedFixture = fixture
        let extraAudio = (0..<13).map { _ in
            TimelineClip(
                assetID: crowdedFixture.assetID,
                trackID: audioTrack.id,
                timelineStartFrame: 0,
                durationFrames: 250
            )
        }
        crowdedFixture.project.clips.insert(contentsOf: extraAudio, at: 0)
        let crowdedContext = EditingMentorContextBuilder.audioInspectionSummary(
            project: crowdedFixture.project,
            focusFrame: 20,
            selectedClipID: crowdedFixture.videoID
        )
        #expect(crowdedContext.contains("source-range LUFS -20.4"))
    }

    @Test
    func visualMentorContextOmitsTranscriptAndScopesOverlayMetadataToSampledProgramTime() {
        var fixture = makeFixture()
        fixture.project.captions.append(Caption(
            trackID: fixture.project.captionTrack!.id,
            startFrame: 1_000,
            endFrame: 1_060,
            text: "A later unrelated weekend caption."
        ))
        let sample = ProjectVisualFrameSample(
            jpegData: Data([1, 2]),
            timelineTime: RationalTime(value: 20, timescale: 25)
        )

        let sceneContext = EditingMentorContextBuilder.visualInspectionSummary(
            project: fixture.project,
            focusFrame: 20,
            selectedClipID: fixture.videoID,
            visualFrameSamples: [sample],
            includeOverlayMetadata: false
        )
        #expect(sceneContext.contains("rendered Program at timeline time 00:00.80"))
        #expect(sceneContext.contains("Selected timeline clip: interview.mov"))
        #expect(!sceneContext.contains("We keep the story simple."))
        #expect(!sceneContext.contains("A later unrelated weekend caption."))

        let overlayContext = EditingMentorContextBuilder.visualInspectionSummary(
            project: fixture.project,
            focusFrame: 20,
            selectedClipID: fixture.videoID,
            visualFrameSamples: [sample],
            includeOverlayMetadata: true
        )
        #expect(overlayContext.contains("Caption at 00:00.40: “We keep the story simple.”"))
        #expect(!overlayContext.contains("A later unrelated weekend caption."))
        #expect(overlayContext.contains("metadata only; this does not prove the pixels render them"))
    }

    @Test
    func mentorComparisonPreflightKeepsTextOnlyRequestsFromPretendingToSeeFrames() {
        let comparisonQuestion = "Compare the original source with the rendered Program."
        let notice = EditingMentorVisualRequest.sourceProgramComparisonPreflightNotice(
            for: comparisonQuestion,
            hasSelectedVideoClip: false
        )
        #expect(notice?.contains("Select a video clip on the timeline") == true)
        #expect(notice?.contains("Your question is still here") == true)
        #expect(EditingMentorVisualRequest.sourceProgramComparisonPreflightNotice(
            for: comparisonQuestion,
            hasSelectedVideoClip: true
        ) == nil)
        #expect(EditingMentorVisualRequest.sourceProgramComparisonPreflightNotice(
            for: "How can I improve the pacing?",
            hasSelectedVideoClip: false
        ) == nil)
    }

    @Test
    func frameInspectionPreflightRequiresASelectedVideoClipForVisualQuestions() {
        let notice = EditingMentorVisualRequest.frameInspectionPreflightNotice(
            for: "What is happening in this shot?",
            hasSelectedVideoClip: false
        )
        #expect(notice?.contains("inspect its rendered Program frame") == true)
        #expect(notice?.contains("Your question is still here") == true)
        #expect(EditingMentorVisualRequest.frameInspectionPreflightNotice(
            for: "What is happening in this shot?",
            hasSelectedVideoClip: true
        ) == nil)
        #expect(EditingMentorVisualRequest.frameInspectionPreflightNotice(
            for: "How can I improve the pacing?",
            hasSelectedVideoClip: false
        ) == nil)
    }

    @Test
    func mentorPairedLumaEvidenceUsesSignedDeltasAndDistinctMetricLabels() {
        let source = ProjectVisualLuminanceStatistics(
            mean: 0.40, fifthPercentile: 0.10, ninetyFifthPercentile: 0.80,
            nearBlackPercent: 0.05, nearWhitePercent: 0.02,
            nearBlackThreshold: 2.0 / 64, nearWhiteThreshold: 62.0 / 64
        )
        let program = ProjectVisualLuminanceStatistics(
            mean: 0.50, fifthPercentile: 0.12, ninetyFifthPercentile: 0.75,
            nearBlackPercent: 0.08, nearWhitePercent: 0.03,
            nearBlackThreshold: 2.0 / 64, nearWhiteThreshold: 62.0 / 64
        )

        #expect(source.mentorDescription.contains("p05 luma 10.0%"))
        #expect(source.mentorDescription.contains("near-black pixel share below approximately 3.1% luma 5.0%"))
        let comparison = ProjectVisualLuminanceStatistics.pairedComparisonDescription(source: source, program: program)
        #expect(comparison.contains("mean luma +10.0 percentage points"))
        #expect(comparison.contains("p95 luma level -5.0 percentage points"))
        #expect(comparison.contains("near-black pixel share +3.0 percentage points"))
    }

    @Test
    func mockProviderPlanCompilesToOneDeterministicProjectEdit() async throws {
        let fixture = makeFixture()
        let request = makeRequest(fixture: fixture)
        let requestJSON = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let plan = CreativeEditPlan(
            intent: "Give the selected interview clip a restrained finishing pass.",
            summary: "Slightly lift exposure, lower music on the linked audio, and add a short opening title.",
            operations: [
                CreativeEditOperation(action: "setColor", clipID: fixture.videoID, exposureEV: 0.5, contrast: 1.1, saturation: 0.9),
                CreativeEditOperation(action: "setAudioGain", clipID: fixture.videoID, gainDB: -3),
                CreativeEditOperation(action: "setVideoFade", clipID: fixture.videoID, edge: "in", durationSeconds: 0.5),
                CreativeEditOperation(action: "setAudioFade", clipID: fixture.audioID, edge: "out", durationSeconds: 1),
                CreativeEditOperation(action: "addTitle", durationSeconds: 2, startSeconds: 0.5, text: "A considered title")
            ]
        )
        let provider = FixedCreativePlanProvider(
            models: [LocalAIModel(name: "mock-small", sizeBytes: 12)],
            plan: plan
        )

        let models = try await provider.availableModels()
        let generated = try await provider.generatePlan(for: request, model: models[0].name)
        let compiled = try CreativeEditPlanCompiler.compile(
            generated,
            in: fixture.project,
            permittedClipIDs: request.permittedClipIDs
        )

        #expect(generated == plan)
        #expect(!requestJSON.contains("/private/source/interview.mov"))
        #expect(requestJSON.contains("We keep the story simple."))
        #expect(requestJSON.contains("\"isImportant\":true"))
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID })?.colorAdjustment == ColorAdjustment(exposureEV: 0.5, contrast: 1.1, saturation: 0.9))
        #expect(abs((compiled.clips.first(where: { $0.id == fixture.audioID })?.audioGain ?? 0) - pow(10, -3.0 / 20)) < 0.000_001)
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID })?.videoFadeInFrames == 13)
        #expect(compiled.clips.first(where: { $0.id == fixture.audioID })?.audioFadeOutFrames == 25)
        #expect(compiled.titles?.first?.text == "A considered title")
        #expect(compiled.durationFrames == fixture.project.durationFrames)
        #expect(fixture.project.clips.allSatisfy { $0.colorAdjustment == nil && $0.audioGain == nil })
    }

    @Test
    func compilerDistinguishesAbsoluteAudioGainFromRelativeAdjustment() throws {
        var fixture = makeFixture()
        let audioIndex = try #require(fixture.project.clips.firstIndex(where: { $0.id == fixture.audioID }))
        fixture.project.clips[audioIndex].audioGain = pow(10, -6.0 / 20.0)
        let original = fixture.project

        let absolute = CreativeEditPlan(
            intent: "Set the clip gain",
            summary: "Set the selected audio to an absolute −3 dB.",
            operations: [CreativeEditOperation(action: "setAudioGain", clipID: fixture.audioID, gainDB: -3)]
        )
        let absoluteResult = try CreativeEditPlanCompiler.compile(
            absolute,
            in: fixture.project,
            permittedClipIDs: [fixture.audioID]
        )
        let absoluteGain = try #require(absoluteResult.clips.first(where: { $0.id == fixture.audioID })?.audioGain)
        #expect(abs(20 * log10(absoluteGain) - (-3)) < 0.000_001)

        let relative = CreativeEditPlan(
            intent: "Lower the linked clip",
            summary: "Reduce the existing linked audio gain by 3 dB.",
            operations: [CreativeEditOperation(action: "adjustAudioGain", clipID: fixture.videoID, gainDB: -3)]
        )
        let relativeResult = try CreativeEditPlanCompiler.compile(
            relative,
            in: fixture.project,
            permittedClipIDs: [fixture.videoID, fixture.audioID]
        )
        let relativeGain = try #require(relativeResult.clips.first(where: { $0.id == fixture.audioID })?.audioGain)
        #expect(abs(20 * log10(relativeGain) - (-9)) < 0.000_001)
        #expect(relativeResult.clips.first(where: { $0.id == fixture.videoID }) == fixture.project.clips.first(where: { $0.id == fixture.videoID }))
        #expect(relativeResult.durationFrames == fixture.project.durationFrames)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(fixture.project) == encoder.encode(original))
    }

    @Test
    func explicitProjectWideAudioGainCommandIsSeparatedFromAdvice() {
        #expect(ProjectAudioGainCommand.parse(
            "Set the gain of every audio clip in the project to −3 dB. Don’t change anything else."
        ) == ProjectAudioGainCommand(action: .set, gainDB: -3))
        #expect(ProjectAudioGainCommand.parse(
            "Reduce all audio clip gain in this project by 2.5 dB."
        ) == ProjectAudioGainCommand(action: .adjust, gainDB: -2.5))
        #expect(ProjectAudioGainCommand.parse(
            "What happens if I reduce every audio clip in the project to −3 dB?"
        ) == nil)
        #expect(ProjectAudioGainCommand.parse("Set every audio clip to −3 dB.") == nil)
    }

    @Test
    func projectAudioGainBatchChangesOnlyAudioClipsAndRequiresProjectAuthorization() throws {
        var fixture = makeFixture()
        let secondAudioTrack = TimelineTrack(name: "A2", kind: .audio)
        fixture.project.tracks.append(secondAudioTrack)
        let secondAudio = TimelineClip(
            assetID: fixture.assetID,
            trackID: secondAudioTrack.id,
            timelineStartFrame: 250,
            durationFrames: 250
        )
        fixture.project.clips.append(secondAudio)

        let audioContexts = [fixture.audioID, secondAudio.id].map { clipID in
            CreativePlanClipContext(
                clipID: clipID,
                assetID: fixture.assetID,
                assetName: "interview.mov",
                trackKind: "audio",
                startSeconds: clipID == fixture.audioID ? 0 : 10,
                durationSeconds: 10,
                sourceInSeconds: 0
            )
        }
        let request = CreativePlanRequest(
            creativeBrief: "Set the gain of every audio clip in the project to −3 dB. Don’t change anything else.",
            frameRate: fixture.project.frameRate,
            projectDurationSeconds: 20,
            selectedClip: audioContexts[0],
            isProjectScoped: true,
            projectAudioClips: audioContexts,
            projectSnapshotToken: "snapshot-token"
        )
        let plan = CreativeEditPlan(
            intent: "Set project audio gain",
            summary: "Set all project audio clips to −3 dB.",
            operations: [CreativeEditOperation(action: "setProjectAudioGain", gainDB: -3)]
        )
        let compiled = try CreativeEditPlanCompiler.compile(
            plan,
            in: fixture.project,
            permittedClipIDs: request.permittedClipIDs,
            allowProjectScope: true
        )

        let expectedLinearGain = pow(10, -3.0 / 20.0)
        for id in [fixture.audioID, secondAudio.id] {
            #expect(abs((compiled.clips.first(where: { $0.id == id })?.audioGain ?? 0) - expectedLinearGain) < 0.000_001)
        }
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID }) == fixture.project.clips.first(where: { $0.id == fixture.videoID }))
        #expect(compiled.clips.first(where: { $0.id == secondAudio.id })?.timelineStartFrame == 250)
        #expect(throws: CreativePlanValidationError.projectScopeNotAllowed) {
            try CreativeEditPlanCompiler.compile(plan, in: fixture.project, permittedClipIDs: request.permittedClipIDs)
        }
    }

    @Test
    func compilerRejectsRelativeAudioGainForMutedClipWithoutMutation() throws {
        let fixture = makeFixture()
        var project = fixture.project
        let audioIndex = try #require(project.clips.firstIndex(where: { $0.id == fixture.audioID }))
        project.clips[audioIndex].audioGain = 0
        let original = project
        let plan = CreativeEditPlan(
            intent: "Reduce gain",
            summary: "Lower the current clip gain by 3 dB.",
            operations: [CreativeEditOperation(action: "adjustAudioGain", clipID: fixture.audioID, gainDB: -3)]
        )

        #expect(throws: CreativePlanValidationError.self) {
            try CreativeEditPlanCompiler.compile(plan, in: project, permittedClipIDs: [fixture.audioID])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(project) == encoder.encode(original))
    }

    @Test
    func compilerRejectsGainPlanWithExtraneousTextWithoutMutation() throws {
        let fixture = makeFixture()
        let original = fixture.project
        let plan = CreativeEditPlan(
            intent: "Set clip gain",
            summary: "Set the selected clip to −3 dB.",
            operations: [CreativeEditOperation(
                action: "setAudioGain",
                clipID: fixture.audioID,
                text: "Set audio gain to -3 dB",
                gainDB: -3
            )]
        )

        #expect(throws: CreativePlanValidationError.self) {
            try CreativeEditPlanCompiler.compile(plan, in: fixture.project, permittedClipIDs: [fixture.audioID])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try encoder.encode(fixture.project) == encoder.encode(original))
    }

    @Test
    func mentorProvidesVerifiedShortcutAndAudioFactsWithoutModelInference() async throws {
        let provider = OllamaCreativePlanProvider()
        let shortcut = try await provider.answerEditingMentorQuestion(
            "Which exact Framewise keyboard shortcut splits the selected clip, and how do I undo?",
            projectContext: "",
            model: ""
        )
        #expect(shortcut.contains("Command+B"))
        #expect(shortcut.contains("Command+Z"))

        let audio = try await provider.answerEditingMentorQuestion(
            "Can you hear workshop noise or clipping? Is dialogue peaking around -6 dBFS, and is compression needed?",
            projectContext: "No live meter snapshot was captured.",
            model: ""
        )
        #expect(audio.contains("can't hear"))
        #expect(audio.contains("No live playback-meter snapshot"))
        #expect(audio.contains("12 dB above"))
        #expect(audio.contains("1:1 compressor ratio applies no gain reduction"))
        #expect(audio.contains("Analyze & Normalize"))

        let meters = try await provider.answerEditingMentorQuestion(
            "Where is the Meters button?",
            projectContext: "",
            model: ""
        )
        #expect(meters.contains("Audio workspace"))
        #expect(meters.contains("does not have a separate Meters button"))
        #expect(!meters.contains("can't hear"))

        let noImage = try await provider.answerEditingMentorQuestion(
            "What can you see at this playhead?",
            projectContext: "",
            model: ""
        )
        #expect(noImage.contains("No frame image was attached"))
        #expect(noImage.contains("did not change the timeline"))
    }

    @Test
    @MainActor
    func mentorCutEvidenceLabelsBeforeAndAfterAndStopsOnMeasuredBlack() throws {
        let before = ProjectVisualFrameSample(
            jpegData: makeJPEG(color: .systemBlue),
            timelineTime: RationalTime(value: 248, timescale: 25)
        )
        let after = ProjectVisualFrameSample(
            jpegData: makeJPEG(color: .black),
            timelineTime: RationalTime(value: 249, timescale: 25)
        )
        let question = "Inspect this cut at the playhead. What visibly changes on either side?"

        let beforeStats = try #require(ProjectVisualFrameStatisticsAnalyzer.luminance(for: before))
        let afterStats = try #require(ProjectVisualFrameStatisticsAnalyzer.luminance(for: after))
        #expect(!beforeStats.isVisuallyBlack)
        #expect(afterStats.isVisuallyBlack)

        let note = EditingMentorVisualEvidence.frameNote(for: [before, after], question: question)
        #expect(note.contains("image 1 (before cut, timeline time 9.92 s)"))
        #expect(note.contains("image 2 (after cut, timeline time 9.96 s)"))
        #expect(note.contains("measured near-black"))
        #expect(note.contains("Do not infer motion, continuity, or sound"))

        let answer = try #require(EditingMentorVisualEvidence.deterministicCutReview(for: [before, after], question: question))
        #expect(answer.contains("after-cut still at 9.96 s is measured near-black"))
        #expect(answer.contains("cannot establish motion, continuity, or sound"))
        #expect(!answer.localizedCaseInsensitiveContains("blue"))
    }

    @Test
    @MainActor
    func mentorLabelsThreeOrderedCutSamplesAndDoesNotInferMotionFromBlackFrame() throws {
        let samples = [
            ProjectVisualFrameSample(jpegData: makeJPEG(color: .systemBlue), timelineTime: RationalTime(value: 248, timescale: 25)),
            ProjectVisualFrameSample(jpegData: makeJPEG(color: .black), timelineTime: RationalTime(value: 249, timescale: 25)),
            ProjectVisualFrameSample(jpegData: makeJPEG(color: .systemGreen), timelineTime: RationalTime(value: 250, timescale: 25))
        ]
        let note = EditingMentorVisualEvidence.frameNote(
            for: samples,
            question: "Inspect the transition between these shots."
        )
        #expect(note.contains("image 1 (earlier cut sample, timeline time 9.92 s)"))
        #expect(note.contains("image 2 (middle cut sample, timeline time 9.96 s)"))
        #expect(note.contains("image 3 (later cut sample, timeline time 10.00 s)"))

        let answer = try #require(EditingMentorVisualEvidence.deterministicBlackFrameAnswer(
            for: samples,
            question: "Inspect the transition between these shots."
        ))
        #expect(answer.contains("middle cut sample at 9.96 s is measured near-black"))
        #expect(answer.contains("cannot establish motion, continuity, or sound"))
        #expect(!answer.localizedCaseInsensitiveContains("phone"))
    }

    @Test
    @MainActor
    func mentorSingleBlackFrameGetsDeterministicUnavailableContentAnswer() async throws {
        let black = ProjectVisualFrameSample(
            jpegData: makeJPEG(color: .black),
            timelineTime: RationalTime(value: 75, timescale: 25)
        )
        let provider = OllamaCreativePlanProvider()
        let answer = try await provider.answerEditingMentorQuestion(
            "What can you see in this frame?",
            projectContext: "",
            model: "",
            visualFrames: [black]
        )
        #expect(answer.contains("Program still at 3.00 s"))
        #expect(answer.contains("no reliable subject or action detail"))
        #expect(answer.contains("Ask did not change the timeline"))
    }

    @Test
    func compilerRejectsExistingClipOutsideSelectedContextWithoutMutatingSource() throws {
        var fixture = makeFixture()
        let otherVideoTrack = TimelineTrack(name: "V2", kind: .video)
        fixture.project.tracks.append(otherVideoTrack)
        let outsideClip = TimelineClip(
            assetID: fixture.assetID,
            trackID: otherVideoTrack.id,
            timelineStartFrame: 0,
            durationFrames: 100
        )
        fixture.project.clips.append(outsideClip)
        let operation = CreativeEditOperation(
            action: "setColor",
            clipID: outsideClip.id,
            exposureEV: 0.25,
            contrast: 1,
            saturation: 1
        )
        let plan = CreativeEditPlan(intent: "Adjust one clip", summary: "A scoped edit", operations: [operation])

        #expect(throws: CreativePlanValidationError.clipNotAllowed(outsideClip.id)) {
            try CreativeEditPlanCompiler.compile(plan, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
        #expect(fixture.project.clips.first(where: { $0.id == outsideClip.id })?.colorAdjustment == nil)
    }

    @Test(arguments: ["deleteSource", "moveClip", "runShell", "addCaption"])
    func compilerRejectsUnsupportedOperations(action: String) throws {
        let fixture = makeFixture()
        let plan = CreativeEditPlan(
            intent: "Try unsupported work",
            summary: "This action is not in the editor plan contract.",
            operations: [CreativeEditOperation(action: action, clipID: fixture.videoID)]
        )

        #expect(throws: CreativePlanValidationError.unsupportedAction(action)) {
            try CreativeEditPlanCompiler.compile(plan, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
    }

    @Test
    func compilerRejectsMalformedValuesAndTitlesOutsideProjectDuration() throws {
        let fixture = makeFixture()
        let badColor = CreativeEditPlan(
            intent: "Adjust color",
            summary: "The value is beyond the supported range.",
            operations: [CreativeEditOperation(action: "setColor", clipID: fixture.videoID, exposureEV: 2.1, contrast: 1, saturation: 1)]
        )
        let lateTitle = CreativeEditPlan(
            intent: "Add a title",
            summary: "This title would extend the existing documentary.",
            operations: [CreativeEditOperation(action: "addTitle", durationSeconds: 2, startSeconds: 9.9, text: "Too late")]
        )

        #expect(throws: CreativePlanValidationError.self) {
            try CreativeEditPlanCompiler.compile(badColor, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
        #expect(throws: CreativePlanValidationError.self) {
            try CreativeEditPlanCompiler.compile(lateTitle, in: fixture.project, permittedClipIDs: [fixture.videoID, fixture.audioID])
        }
        #expect(fixture.project.titles?.isEmpty == true)
    }

    @Test
    func modelTagsDecodeOllamaNamesAndSizes() throws {
        let data = Data(#"{"models":[{"name":"qwen2:7b","size":4400000000}]}"#.utf8)
        let response = try JSONDecoder().decode(ModelList.self, from: data)

        #expect(response.models == [LocalAIModel(name: "qwen2:7b", sizeBytes: 4_400_000_000)])
    }

    @Test
    func creativePlanCaptionContextDefaultsImportanceForOlderRequests() throws {
        let data = Data(#"{"captionID":"11111111-1111-1111-1111-111111111111","startSeconds":0.4,"endSeconds":1.6,"text":"Earlier project quote"}"#.utf8)
        let decoded = try JSONDecoder().decode(CreativePlanCaptionContext.self, from: data)
        #expect(!decoded.isImportant)
    }

    @Test
    func contextBuilderPreservesImportantQuotesWithinLimitAndRestoresTimelineOrder() {
        let trackID = UUID()
        let captions = (0..<45).map { index in
            let line = "Line " + String(index)
            let isImportant = index == 40 || index == 44
            return Caption(
                trackID: trackID,
                startFrame: Int64(index * 10),
                endFrame: Int64(index * 10 + 5),
                text: line,
                isImportant: isImportant
            )
        }

        let context = CreativePlanContextBuilder.captions(
            from: captions,
            overlapping: 0..<450,
            frameRate: .fps25,
            maximumCount: 10
        )

        #expect(context.count == 10)
        let importantLines = context.filter { $0.isImportant }.map { $0.text }
        let selectedLines = context.map { $0.text }
        let starts = context.map { $0.startSeconds }
        #expect(importantLines == ["Line 40", "Line 44"])
        #expect(selectedLines == ["Line 0", "Line 1", "Line 2", "Line 3", "Line 4", "Line 5", "Line 6", "Line 7", "Line 40", "Line 44"])
        #expect(starts == starts.sorted())
    }

    @Test
    func ollamaHTTPProviderRoundTripsAgainstLocalMockBackend() async throws {
        let fixture = makeFixture()
        let requestContext = makeRequest(fixture: fixture)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockOllamaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(
            baseURL: URL(string: "http://127.0.0.1:11434")!,
            session: session
        )

        let models = try await provider.availableModels()
        let plan = try await provider.generatePlan(for: requestContext, model: models[0].name)
        let compiled = try CreativeEditPlanCompiler.compile(
            plan,
            in: fixture.project,
            permittedClipIDs: requestContext.permittedClipIDs
        )

        #expect(models.map(\.name) == ["mock-small", "mock-large"])
        #expect(plan.operations.first?.clipID == fixture.videoID)
        #expect(compiled.clips.first(where: { $0.id == fixture.videoID })?.colorAdjustment == ColorAdjustment(exposureEV: 0.25, contrast: 1.05, saturation: 1.1))
    }

    @Test
    func ollamaConstrainsExplicitAudioGainRequestsToOneReviewedOperation() async throws {
        let fixture = makeFixture()
        let base = makeRequest(fixture: fixture)
        var relativeRequest = base
        relativeRequest.creativeBrief = "Prepare a reviewable edit for only the selected clip: reduce its linked audio gain by 3 dB, and leave picture, duration and other clips unchanged. Do not apply it automatically."
        let directRequest = CreativePlanRequest(
            creativeBrief: "Set the selected audio clip gain to -3 dB. No other edits.",
            frameRate: base.frameRate,
            projectDurationSeconds: base.projectDurationSeconds,
            selectedClip: try #require(base.linkedClip),
            linkedClip: base.selectedClip,
            captions: base.captions
        )

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockOllamaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://127.0.0.1:11434")!, session: session)

        let relative = try await provider.generatePlan(for: relativeRequest, model: "mock-small")
        let direct = try await provider.generatePlan(for: directRequest, model: "mock-small")
        #expect(relative.operations == [CreativeEditOperation(action: "adjustAudioGain", clipID: fixture.audioID, gainDB: -3)])
        #expect(direct.operations == [CreativeEditOperation(action: "setAudioGain", clipID: fixture.audioID, gainDB: -3)])

        let relativeProject = try CreativeEditPlanCompiler.compile(relative, in: fixture.project, permittedClipIDs: relativeRequest.permittedClipIDs)
        let directProject = try CreativeEditPlanCompiler.compile(direct, in: fixture.project, permittedClipIDs: directRequest.permittedClipIDs)
        let relativeGain = try #require(relativeProject.clips.first(where: { $0.id == fixture.audioID })?.audioGain)
        let directGain = try #require(directProject.clips.first(where: { $0.id == fixture.audioID })?.audioGain)
        #expect(abs(20 * log10(relativeGain) - (-3)) < 0.000_001)
        #expect(abs(20 * log10(directGain) - (-3)) < 0.000_001)
        #expect(relativeProject.clips.first(where: { $0.id == fixture.videoID }) == fixture.project.clips.first(where: { $0.id == fixture.videoID }))
        #expect(directProject.clips.first(where: { $0.id == fixture.videoID }) == fixture.project.clips.first(where: { $0.id == fixture.videoID }))
        #expect(relativeProject.durationFrames == fixture.project.durationFrames)
        #expect(directProject.durationFrames == fixture.project.durationFrames)
    }

    @Test
    func mentorAnswerStreamsLocalChunksAndReturnsTheCompleteResponse() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockOllamaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(
            baseURL: URL(string: "http://127.0.0.1:11434")!,
            session: session
        )
        let recorder = MentorStreamChunkRecorder()
        let frames = [
            ProjectVisualFrameSample(jpegData: Data([1, 2]), sourceTime: RationalTime(value: 30, timescale: 25)),
            ProjectVisualFrameSample(jpegData: Data([3, 4]), sourceTime: RationalTime(value: 60, timescale: 25)),
            ProjectVisualFrameSample(jpegData: Data([5, 6]), sourceTime: RationalTime(value: 90, timescale: 25))
        ]

        let answer = try await provider.answerEditingMentorQuestion(
            "How do I split a clip?",
            projectContext: "A path-free project snapshot.",
            model: "mock-small",
            contextTokens: 4_096,
            responseStyle: .professional,
            visualFrames: frames,
            onPartialResponse: { chunk in await recorder.append(chunk) }
        )

        #expect(answer == "Use Command+B at the playhead.")
        #expect(await recorder.chunks == ["Use Command+B ", "at the playhead."])

        let truncatedRecorder = MentorStreamChunkRecorder()
        let truncated = try await provider.answerEditingMentorQuestion(
            "Give me a brief comment on framing.",
            projectContext: "A path-free project snapshot. Selected clip duration 1.40 seconds; available source range 0.00–1.40 seconds.",
            model: "mock-small",
            contextTokens: 4_096,
            responseStyle: .professional,
            visualFrames: frames,
            onPartialResponse: { chunk in await truncatedRecorder.append(chunk) }
        )
        #expect(truncated.contains("reached its response limit"))
        #expect(await truncatedRecorder.chunks.joined() == truncated)
    }

    @Test
    func mentorRequestLabelsPairedSourceAndProgramFramesAndDropsStaleVisualHistory() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockOllamaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = OllamaCreativePlanProvider(
            baseURL: URL(string: "http://127.0.0.1:11434")!,
            session: session
        )
        let frames = [
            ProjectVisualFrameSample(jpegData: Data([1, 2]), sourceTime: RationalTime(value: 30, timescale: 25)),
            ProjectVisualFrameSample(jpegData: Data([3, 4]), timelineTime: RationalTime(value: 60, timescale: 25))
        ]

        let answer = try await provider.answerEditingMentorQuestion(
            "Did this grade improve the image?",
            projectContext: "A path-free project snapshot.\n\nFramewise paired-scope note: original source mean luma 40%; Program mean luma 50%; signed Program-minus-source mean delta +10 percentage points.",
            conversation: [
                LocalAIConversationMessage(role: .user, text: "What did the original source look like?"),
                LocalAIConversationMessage(role: .assistant, text: "Based on three representative source frames provided, the man on the right is listening.")
            ],
            model: "mock-small",
            contextTokens: 8_192,
            responseStyle: .professional,
            visualFrames: frames,
            onPartialResponse: { _ in }
        )

        #expect(answer == "Use Command+B at the playhead.")

        let programOnlyFrames = [
            ProjectVisualFrameSample(jpegData: Data([1, 2]), timelineTime: RationalTime(value: 30, timescale: 25)),
            ProjectVisualFrameSample(jpegData: Data([3, 4]), timelineTime: RationalTime(value: 60, timescale: 25)),
            ProjectVisualFrameSample(jpegData: Data([5, 6]), timelineTime: RationalTime(value: 90, timescale: 25))
        ]
        let programAnswer = try await provider.answerEditingMentorQuestion(
            "Does the Program frame include my caption?",
            projectContext: "A path-free project snapshot.",
            conversation: [
                LocalAIConversationMessage(role: .user, text: "An older question mentions an unrelated weekend caption."),
                LocalAIConversationMessage(role: .assistant, text: "A stale visual answer from another frame.")
            ],
            model: "mock-small",
            contextTokens: 8_192,
            responseStyle: .professional,
            visualFrames: programOnlyFrames,
            onPartialResponse: { _ in }
        )
        #expect(programAnswer == "Use Command+B at the playhead.")
    }

    @Test
    func mentorHelpRetrievesRelevantVerifiedControlsAndKnownLimits() {
        let splitHelp = EditingMentorKnowledge.verifiedHelp(for: "How do I split a clip?") ?? ""
        #expect(splitHelp.contains("Command+B splits the selected clip at the playhead"))
        #expect(!splitHelp.contains("Color workspace"))

        let audioHelp = EditingMentorKnowledge.verifiedHelp(for: "Can I trust the master audio meter?") ?? ""
        #expect(audioHelp.contains("not a summed master-bus or true-peak measurement"))
        #expect(EditingMentorKnowledge.verifiedHelp(for: "How do I make dialogue louder?")?.contains("raise the selected audio clip's gain or its track fader") == true)

        let rippleHelp = EditingMentorKnowledge.verifiedHelp(for: "What is ripple trimming?") ?? ""
        #expect(rippleHelp.contains("does not currently provide a general-purpose ripple-trim tool"))

        let dissolveHelp = EditingMentorKnowledge.verifiedHelp(for: "When should I use a cross dissolve?") ?? ""
        #expect(dissolveHelp.contains("can feel distracting during continuous dialogue"))

        let colorHelp = EditingMentorKnowledge.verifiedHelp(for: "What is the difference between exposure and gain?") ?? ""
        #expect(colorHelp.contains("Exposure is a global EV adjustment, while the Gain wheel targets brighter tones"))

        #expect(EditingMentorKnowledge.verifiedHelp(for: "Why do films use a three-act structure?") == nil)
    }

    @Test
    func ollamaProviderRejectsRemoteHostsBeforeMakingARequest() async throws {
        let provider = OllamaCreativePlanProvider(baseURL: URL(string: "http://example.com")!)

        do {
            _ = try await provider.availableModels()
            Issue.record("The Ollama provider accepted a non-loopback host.")
        } catch {
            #expect(error.localizedDescription.contains("only to Ollama on this Mac"))
        }
    }

    @Test
    func nonProductionBundleRecoveryPathsAreIsolated() throws {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              bundleIdentifier != "com.framewise.editor" else { return }

        let checkpointURL = try ProjectRecoveryRepository.defaultURL()
        #expect(checkpointURL.lastPathComponent == "Recovery.frameproj")
        #expect(checkpointURL.path.contains("/Profiles/\(bundleIdentifier)/"))
    }

    @Test
    func mentorContextDescribesStoredEditSettingsWithoutLeakingMediaPaths() {
        var fixture = makeFixture()
        let videoIndex = fixture.project.clips.firstIndex(where: { $0.id == fixture.videoID })!
        fixture.project.clips[videoIndex].videoAdjustment = VideoAdjustment(
            scale: 1.25, offsetX: 0.1, offsetY: -0.05, opacity: 0.8,
            cropLeft: 0.02, cropTop: 0, cropRight: 0.03, cropBottom: 0
        )
        fixture.project.clips[videoIndex].colorAdjustment = ColorAdjustment(exposureEV: 0.4, contrast: 1.1, saturation: 0.9)
        fixture.project.clips[videoIndex].videoFadeInFrames = 12
        fixture.project.clips[videoIndex].linkedGroupID = fixture.project.clips.first(where: { $0.id == fixture.audioID })?.linkedGroupID
        let audioIndex = fixture.project.clips.firstIndex(where: { $0.id == fixture.audioID })!
        fixture.project.clips[audioIndex].audioGain = pow(10, -6.0 / 20)
        fixture.project.clips[audioIndex].audioNormalizationGainDB = 1.5
        fixture.project.clips[audioIndex].integratedLoudnessLUFS = -20
        fixture.project.clips[audioIndex].normalizationTargetLUFS = -16
        fixture.project.clips[audioIndex].audioFadeOutFrames = 25

        let title = TitleOverlay(
            trackID: fixture.project.titleTrack!.id,
            startFrame: 0,
            endFrame: 50,
            text: "A considered title",
            fontScale: 0.06,
            background: RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.25)
        )
        fixture.project.titles = [title]
        fixture.project.markers = [TimelineMarker(frame: 12, name: "Opening thought")]
        fixture.project.captions[0].transcriptionConfidence = 0.42
        fixture.project.captions[0].minimumTranscriptionConfidence = 0.7
        fixture.project.captionStyle = CaptionStyle(fontScale: 0.05, background: RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.2))

        let summary = EditingMentorContextBuilder.summary(
            project: fixture.project,
            focusFrame: 20,
            contextMode: "Clip",
            selectedClipID: fixture.videoID,
            selectedAssetID: fixture.assetID,
            selectedTitleID: title.id,
            selectedCaptionID: fixture.captionID,
            visualProfiles: [ProjectMediaVisualProfile(
                assetID: fixture.assetID,
                sampledFrameCount: 3,
                labels: [ProjectVisualLabel(name: "workshop", confidence: 0.72)]
            )]
        )

        #expect(summary.contains("Selected clip settings: framing:"))
        #expect(summary.contains("scale 1.25×"))
        #expect(summary.contains("opacity 80%"))
        #expect(summary.contains("color: exposure 0.40 EV"))
        #expect(summary.contains("picture fade in"))
        #expect(summary.contains("Linked audio clip"))
        #expect(summary.contains("volume -6.0 dB"))
        #expect(summary.contains("normalization gain 1.5 dB"))
        #expect(summary.contains("audio fade out"))
        #expect(summary.contains("Selected title: A considered title"))
        #expect(summary.contains("text #FFFFFF / 100% opacity"))
        #expect(summary.contains("Selected caption:"))
        #expect(summary.contains("low transcription confidence 42%"))
        #expect(summary.contains("Caption style:"))
        #expect(summary.contains("Opening thought"))
        #expect(summary.contains("Cached Apple Vision labels"))
        #expect(summary.contains("workshop (72%)"))
        #expect(summary.contains("No frame images are attached"))
        #expect(summary.count <= 18_000)
        #expect(!summary.contains("/private/source/"))
    }

    private func makeFixture() -> PlanFixture {
        var project = ProjectDocument(name: "Creative plan fixture", frameRate: .fps25)
        let asset = MediaAsset(name: "interview.mov", path: "/private/source/interview.mov", duration: RationalTime(value: 20, timescale: 1))
        project.mediaAssets.append(asset)
        let groupID = UUID()
        let video = TimelineClip(assetID: asset.id, trackID: project.videoTrack!.id, timelineStartFrame: 0, durationFrames: 250, linkedGroupID: groupID)
        let audio = TimelineClip(assetID: asset.id, trackID: project.audioTrack!.id, timelineStartFrame: 0, durationFrames: 250, linkedGroupID: groupID)
        project.clips = [video, audio]
        let caption = Caption(trackID: project.captionTrack!.id, startFrame: 10, endFrame: 40, text: "We keep the story simple.", isImportant: true)
        project.captions = [caption]
        return PlanFixture(project: project, assetID: asset.id, videoID: video.id, audioID: audio.id, captionID: caption.id)
    }

    @MainActor
    private func makeJPEG(color: NSColor) -> Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 32,
            pixelsHigh: 32,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        color.setFill()
        NSRect(x: 0, y: 0, width: 32, height: 32).fill()
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 1])!
    }

    private func makeRequest(fixture: PlanFixture) -> CreativePlanRequest {
        CreativePlanRequest(
            creativeBrief: "Give this interview a natural finish.",
            frameRate: fixture.project.frameRate,
            projectDurationSeconds: Double(fixture.project.durationFrames) / fixture.project.frameRate.framesPerSecond,
            selectedClip: CreativePlanClipContext(
                clipID: fixture.videoID,
                assetID: fixture.assetID,
                assetName: "interview.mov",
                trackKind: "video",
                startSeconds: 0,
                durationSeconds: 10,
                sourceInSeconds: 0
            ),
            linkedClip: CreativePlanClipContext(
                clipID: fixture.audioID,
                assetID: fixture.assetID,
                assetName: "interview.mov",
                trackKind: "audio",
                startSeconds: 0,
                durationSeconds: 10,
                sourceInSeconds: 0
            ),
            captions: [CreativePlanCaptionContext(
                captionID: fixture.captionID,
                startSeconds: 0.4,
                endSeconds: 1.6,
                text: "We keep the story simple.",
                isImportant: true
            )]
        )
    }
}

private struct PlanFixture {
    var project: ProjectDocument
    var assetID: UUID
    var videoID: UUID
    var audioID: UUID
    var captionID: UUID
}

private struct FixedCreativePlanProvider: CreativePlanProvider {
    let models: [LocalAIModel]
    let plan: CreativeEditPlan

    func availableModels() async throws -> [LocalAIModel] { models }

    func generatePlan(for request: CreativePlanRequest, model: String) async throws -> CreativeEditPlan {
        guard model == models.first?.name, request.permittedClipIDs.contains(plan.operations.first?.clipID ?? UUID()) else {
            throw CreativePlanValidationError.invalidIntent
        }
        return plan
    }
}

private struct ModelList: Decodable {
    var models: [LocalAIModel]
}

private final class MockOllamaURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "127.0.0.1"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url else { throw MockOllamaError.invalidRequest("missing request URL") }
            let body: Data
            if url.path == "/api/tags" {
                body = Data(#"{"models":[{"name":"mock-large","size":200},{"name":"mock-small","size":100}]}"#.utf8)
            } else if url.path == "/api/chat" {
                body = try chatResponse(for: request)
            } else {
                throw MockOllamaError.unexpectedEndpoint(url.path)
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: 400, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]),
                  let body = try? JSONSerialization.data(withJSONObject: ["error": error.localizedDescription]) else {
                client?.urlProtocol(self, didFailWithError: error)
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}

    private func chatResponse(for request: URLRequest) throws -> Data {
        guard let requestBody = bodyData(for: request),
              let body = try JSONSerialization.jsonObject(with: requestBody) as? [String: Any] else {
            throw MockOllamaError.invalidRequest("missing request body")
        }
        guard body["model"] as? String == "mock-small" else { throw MockOllamaError.invalidRequest("unexpected model") }
        if body["stream"] as? Bool == true {
            guard body["keep_alive"] as? String == "2m",
                  let messages = body["messages"] as? [[String: Any]], messages.count >= 2,
                  let systemMessage = messages[0]["content"] as? String,
                  systemMessage.contains("Use standard post-production vocabulary"),
                  systemMessage.contains("Verified Framewise help"),
                  systemMessage.contains("keep every suggested in/out point within that range"),
                  let userMessage = messages.last?["content"] as? String,
                  userMessage.contains("A path-free project snapshot."),
                  (!userMessage.contains("User's question:\nHow do I split a clip?")
                    || systemMessage.contains("Command+B splits the selected clip at the playhead")),
                  (userMessage.contains("image 1 (original source, source time 1.20 s)")
                    && userMessage.contains("image 3 (original source, source time 3.60 s)")
                    || userMessage.contains("image 1 (rendered Program output, timeline time 1.20 s)")
                    && userMessage.contains("image 3 (rendered Program output, timeline time 3.60 s)")
                    || userMessage.contains("image 1 (original source, source time 1.20 s)")
                    && userMessage.contains("image 2 (rendered Program output, timeline time 2.40 s)")),
                  let images = messages.last?["images"] as? [String],
                  images.count == (userMessage.contains("image 1 (original source, source time 1.20 s)")
                    && userMessage.contains("image 2 (rendered Program output, timeline time 2.40 s)") ? 2 : 3),
                  images[0] == Data([1, 2]).base64EncodedString(),
                  images[1] == Data([3, 4]).base64EncodedString(),
                  images.count == 2 || images[2] == Data([5, 6]).base64EncodedString() else {
                throw MockOllamaError.invalidRequest("malformed local mentor request")
            }
            if userMessage.contains("image 1 (original source, source time 1.20 s)")
                && userMessage.contains("image 2 (rendered Program output, timeline time 2.40 s)") {
                guard messages.count == 2,
                      !messages.contains(where: { ($0["content"] as? String)?.contains("What did the original source look like?") == true }),
                      !messages.contains(where: { $0["role"] as? String == "assistant" }),
                      systemMessage.contains("do not repeat or rely on a prior assistant's frame description"),
                      systemMessage.contains("Never report text as visible unless you can read it in the attached pixels."),
                      systemMessage.contains("Visual comparison measurement guidance"),
                      userMessage.contains("signed Program-minus-source mean delta +10 percentage points") else {
                    throw MockOllamaError.invalidRequest("stale visual assistant history was included with current Program frames")
                }
            }
            if userMessage.contains("Does the Program frame include my caption?") {
                guard messages.count == 2,
                      !messages.contains(where: { ($0["content"] as? String)?.contains("unrelated weekend caption") == true }) else {
                    throw MockOllamaError.invalidRequest("prior conversation leaked into a frame-specific overlay question")
                }
            }
            if userMessage.contains("User's question:\nGive me a brief comment on framing.") {
                return Data([
                    #"{"message":{"role":"assistant","content":"The frame feels "},"done":false}"#,
                    #"{"message":{"role":"assistant","content":"balanced but I would"},"done":true,"done_reason":"length"}"#
                ].joined(separator: "\n").utf8)
            }
            return Data([
                #"{"message":{"role":"assistant","content":"Use Command+B "},"done":false}"#,
                #"{"message":{"role":"assistant","content":"at the playhead."},"done":false}"#,
                #"{"message":{"role":"assistant","content":""},"done":true,"done_reason":"stop"}"#
            ].joined(separator: "\n").utf8)
        }
        guard body["stream"] as? Bool == false,
              body["think"] as? Bool == false,
              body["keep_alive"] as? String == "2m",
              body["format"] is [String: Any] else {
            throw MockOllamaError.invalidRequest("missing constrained chat options")
        }
        guard let messages = body["messages"] as? [[String: Any]],
              messages.count == 2,
              let systemMessage = messages[0]["content"] as? String,
              let userMessage = messages[1]["content"] as? String,
              let contextStart = userMessage.firstIndex(of: "\n") else {
            throw MockOllamaError.invalidRequest("malformed messages")
        }
        guard systemMessage.contains("Use only the fields allowed for an action") else {
            throw MockOllamaError.invalidRequest("missing action-specific field guidance")
        }
        let contextJSON = String(userMessage[userMessage.index(after: contextStart)...])
        guard !contextJSON.contains("/private/source"),
              let contextData = contextJSON.data(using: .utf8),
              let context = try JSONSerialization.jsonObject(with: contextData) as? [String: Any],
              let selectedClip = context["selectedClip"] as? [String: Any],
              let selectedClipIDString = selectedClip["clipID"] as? String,
              let selectedClipID = UUID(uuidString: selectedClipIDString) else {
            throw MockOllamaError.invalidRequest("selected clip context is missing or includes a local path")
        }
        if let brief = context["creativeBrief"] as? String,
           brief.localizedCaseInsensitiveContains("gain") && brief.localizedCaseInsensitiveContains("dB") {
            guard let format = body["format"] as? [String: Any],
                  let properties = format["properties"] as? [String: Any],
                  let operations = properties["operations"] as? [String: Any],
                  (operations["minItems"] as? NSNumber)?.intValue == 1,
                  (operations["maxItems"] as? NSNumber)?.intValue == 1,
                  let item = operations["items"] as? [String: Any],
                  item["additionalProperties"] as? Bool == false,
                  let itemProperties = item["properties"] as? [String: Any],
                  Set(itemProperties.keys) == Set(["action", "clipID", "gainDB"]),
                  let actionSchema = itemProperties["action"] as? [String: Any],
                  let actions = actionSchema["enum"] as? [String], actions.count == 1,
                  let clipSchema = itemProperties["clipID"] as? [String: Any],
                  let clipIDs = clipSchema["enum"] as? [String], clipIDs.count == 1,
                  let gainSchema = itemProperties["gainDB"] as? [String: Any],
                  let gains = gainSchema["enum"] as? [NSNumber], gains.count == 1,
                  gains[0].doubleValue == -3 else {
                throw MockOllamaError.invalidRequest("explicit gain request was not narrowed to its one action, clip, and value")
            }
            let isRelative = brief.localizedCaseInsensitiveContains("reduce its linked audio gain")
            let expectedAction = isRelative ? "adjustAudioGain" : "setAudioGain"
            let expectedClip = isRelative
                ? (context["linkedClip"] as? [String: Any]).flatMap { $0["clipID"] as? String }
                : selectedClipIDString
            guard actions == [expectedAction], clipIDs == [expectedClip ?? ""] else {
                throw MockOllamaError.invalidRequest("gain schema did not bind the requested action and audio clip")
            }
            let plan = CreativeEditPlan(
                intent: expectedAction,
                summary: "Set the requested clip gain to −3 dB.",
                operations: [CreativeEditOperation(action: expectedAction, clipID: UUID(uuidString: clipIDs[0]), gainDB: -3)]
            )
            let planText = String(decoding: try JSONEncoder().encode(plan), as: UTF8.self)
            return try JSONSerialization.data(withJSONObject: ["message": ["role": "assistant", "content": planText]])
        }
        guard let format = body["format"] as? [String: Any],
              let properties = format["properties"] as? [String: Any],
              let operations = properties["operations"] as? [String: Any],
              let items = operations["items"] as? [String: Any],
              items["additionalProperties"] as? Bool == false,
              let operationProperties = items["properties"] as? [String: Any],
              Set(operationProperties.keys) == Set(["action", "clipID", "edge", "durationSeconds", "startSeconds", "text", "exposureEV", "contrast", "saturation", "gainDB"]) else {
            throw MockOllamaError.invalidRequest("operation schema must stay closed to unrecognized fields")
        }
        let clipID = selectedClipID
        let plan = CreativeEditPlan(
            intent: "A mock local color pass",
            summary: "Adjust the selected image gently.",
            operations: [CreativeEditOperation(action: "setColor", clipID: clipID, exposureEV: 0.25, contrast: 1.05, saturation: 1.1)]
        )
        let planJSON = try JSONEncoder().encode(plan)
        let planText = String(decoding: planJSON, as: UTF8.self)
        return try JSONSerialization.data(withJSONObject: ["message": ["role": "assistant", "content": planText]])
    }

    private func bodyData(for request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        let capacity = 8_192
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        var body = Data()
        while true {
            let count = stream.read(buffer, maxLength: capacity)
            if count < 0 { return nil }
            if count == 0 { break }
            body.append(buffer, count: count)
        }
        return body
    }
}

private enum MockOllamaError: Error, LocalizedError {
    case invalidRequest(String)
    case unexpectedEndpoint(String)

    var errorDescription: String? {
        switch self {
        case let .invalidRequest(reason): "Mock Ollama rejected the request: \(reason)"
        case let .unexpectedEndpoint(path): "Mock Ollama received an unexpected path: \(path)"
        }
    }
}

private actor MentorStreamChunkRecorder {
    private(set) var chunks: [String] = []
    func append(_ chunk: String) { chunks.append(chunk) }
}
