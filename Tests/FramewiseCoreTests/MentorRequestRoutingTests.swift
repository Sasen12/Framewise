import Foundation
import Testing
@testable import FramewiseCore

struct MentorRequestRoutingTests {
    @Test
    func clearAudioGainCommandRoutesToSelectedClipProposal() {
        #expect(MentorRequestRouting.route(
            "Set this clip's audio gain to −3 dB",
            hasSelectedClip: true
        ) == .edit(.selectedClip))
    }

    @Test
    func selectedClipCommandMayRelyOnSelectionWithoutModeControls() {
        #expect(MentorRequestRouting.route("Set the audio gain to −3 dB", hasSelectedClip: true) == .edit(.selectedClip))
    }

    @Test(arguments: [
        "Suggest B-roll for this selected passage.",
        "Find a cutaway that could support this dialogue.",
        "Can you recommend supporting footage for the caption?"
    ])
    func experimentalSupportingFootageShortlistIsNotExposedInBetaCandidate(_ prompt: String) {
        #expect(MentorRequestRouting.route(prompt, hasSelectedClip: false) == .advice(.project))
    }

    @Test
    func generalBrollQuestionsRemainReadOnlyAdvice() {
        #expect(MentorRequestRouting.route("How do I add B-roll?", hasSelectedClip: false) == .advice(.project))
    }

    @Test(arguments: [
        "What happens if I reduce the audio to −3 dB?",
        "How does audio gain work?",
        "Should I lower the selected clip's gain?",
        "Can you explain how to set the gain?",
        "Does this change sound right?"
    ])
    func questionsRemainReadOnly(_ prompt: String) {
        #expect(MentorRequestRouting.route(prompt, hasSelectedClip: true) == .advice(.selectedClip))
    }

    @Test
    func projectAdviceUsesProjectContextEvenWhenClipIsSelected() {
        #expect(MentorRequestRouting.route("What do you think of this in the project?", hasSelectedClip: true) == .advice(.project))
    }

    @Test
    func explicitProjectEditIsNotScopedToTheSelectedClip() {
        #expect(MentorRequestRouting.route("Trim all clips in the project to remove long pauses", hasSelectedClip: true) == .edit(.project))
        #expect(MentorRequestRouting.route(
            "Set the gain of every audio clip in the project to −3 dB. Don’t change anything else.",
            hasSelectedClip: true
        ) == .edit(.project))
    }

    @Test
    func projectScopeMayPrecedeAReviewableEditCommand() {
        #expect(MentorRequestRouting.route(
            "In this project, create a 30-second rough cut using all imported footage in the project media pool. Use true dialogue about workshop customer updates.",
            hasSelectedClip: false
        ) == .edit(.project))
        #expect(MentorRequestRouting.route(
            "For this project, can you please create a 30-second rough cut",
            hasSelectedClip: false
        ) == .edit(.project))
    }

    @Test
    func projectAudioGainQuestionRemainsAdvice() {
        #expect(MentorRequestRouting.route(
            "What happens if I reduce every audio clip in the project to −3 dB?",
            hasSelectedClip: true
        ) == .advice(.project))
    }

    @Test
    func conflictingProjectAndClipCommandsAskForClarification() {
        #expect(MentorRequestRouting.route("Reduce this clip and the whole project by 3 dB", hasSelectedClip: true) == .clarifyScope)
    }

    @Test
    func clipCommandWithoutSelectionAsksForTarget() {
        #expect(MentorRequestRouting.route("Set this clip's audio gain to −3 dB", hasSelectedClip: false) == .selectClipFirst)
    }

    @Test
    func bareCommandWithoutSelectionDoesNotEscalateToProjectEdit() {
        #expect(MentorRequestRouting.route("Set the audio gain to −3 dB", hasSelectedClip: false) == .clarifyScope)
    }

    @Test
    func suggestionsRemainAdvice() {
        #expect(MentorRequestRouting.route("Tell me what to change in this clip.", hasSelectedClip: true) == .advice(.selectedClip))
    }
}

@Suite("Mentor project fact grounding")
struct MentorProjectFactTests {
    @Test
    func inventoryAndDurationAreDeterministicDecimalSeconds() throws {
        let project = makeProject()
        let answer = try #require(EditingMentorProjectFactResponder.answerIfSupported(
            for: "How many video clips are in this project, and how long is the current timeline?",
            project: project
        ))

        #expect(answer.contains("Media Pool: 24 imported items."))
        #expect(answer.contains("Timeline media clips: 4 total (2 video, 2 audio)."))
        #expect(answer.contains("Timeline duration: 10.680 seconds (267 frames"))
        #expect(answer.contains("0.000–5.200 seconds"))
        #expect(answer.contains("5.200–10.680 seconds"))
    }

    @Test
    func clipGainScopeSeparatesSelectedClipFromTrackExtent() throws {
        let project = makeProject()
        let selectedAudioID = project.clips[1].id
        let answer = try #require(EditingMentorProjectFactResponder.answerIfSupported(
            for: "Does reducing the selected clip gain by -3 dB affect the whole track?",
            project: project,
            selectedClipID: selectedAudioID
        ))

        #expect(answer.contains("Selected clip: source-0.mp4 on A1, 0.000–5.200 seconds."))
        #expect(answer.contains("Selected track extent: A1 has 2 clips spanning 0.000–10.680 seconds"))
        #expect(answer.contains("A clip-level gain change affects only the selected clip."))
    }

    @Test
    func cutTimestampComesFromTheTimelineWithoutVisualInspection() throws {
        let answer = try #require(EditingMentorProjectFactResponder.answerIfSupported(
            for: "What is the cut timestamp?",
            project: makeProject()
        ))
        #expect(answer.contains("V1 at 5.200 seconds (frame 130)"))
    }

    @Test
    func plainLanguageListsRecordedCutsButNotEditingAdvice() throws {
        let project = makeProject()
        for question in ["Where are the cuts?", "List the edit points in this sequence.", "Show me all cuts on the timeline."] {
            let answer = try #require(EditingMentorProjectFactResponder.answerIfSupported(for: question, project: project))
            #expect(answer.contains("V1 at 5.200 seconds (frame 130)"))
        }
        #expect(EditingMentorProjectFactResponder.answerIfSupported(for: "Where are the cuts too abrupt?", project: project) == nil)
    }

    @Test
    func clipGainScopeIdentifiesTheSelectedVideosLinkedAudio() throws {
        let project = makeProject()
        let answer = try #require(EditingMentorProjectFactResponder.answerIfSupported(
            for: "Does lowering the selected clip's gain affect the whole A1 track?",
            project: project,
            selectedClipID: project.clips[0].id
        ))
        #expect(answer.contains("Audio linked to the selected video clip: source-0.mp4 on A1"))
        #expect(answer.contains("A1 has 2 clips spanning 0.000–10.680 seconds"))
    }

    @Test
    func metadataAboutCutTimesDoesNotRequestVisualEvidence() {
        #expect(!EditingMentorVisualRequest.needsCutBoundaryInspection(for: "What timestamp is the cut?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "What frame does the cut happen on?"))
        #expect(!EditingMentorVisualRequest.needsFrameGroundedContext(for: "How many clips are before the cut and how long is the timeline?"))
        #expect(EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Is this cut between the shots abrupt?"))
        #expect(EditingMentorVisualRequest.needsCutBoundaryInspection(for: "Inspect this cut at the playhead. What visibly changes on either side?"))
    }

    @Test
    func subjectiveRecommendationsContinueToUseMentorReasoning() {
        let project = makeProject()
        #expect(EditingMentorProjectFactResponder.answerIfSupported(
            for: "Does the pacing feel too fast?",
            project: project
        ) == nil)
        #expect(EditingMentorProjectFactResponder.answerIfSupported(
            for: "How many clips should I use in this project?",
            project: project
        ) == nil)
        #expect(EditingMentorProjectFactResponder.answerIfSupported(
            for: "How long should this timeline be?",
            project: project
        ) == nil)
    }

    private func makeProject() -> ProjectDocument {
        var project = ProjectDocument(name: "Mentor facts", frameRate: .fps25)
        let assets = (0..<24).map { index in
            MediaAsset(
                name: "source-\(index).mp4",
                path: "/private/source/source-\(index).mp4",
                duration: RationalTime(value: 20, timescale: 1)
            )
        }
        project.mediaAssets = assets
        let videoTrackID = project.videoTrack!.id
        let audioTrackID = project.audioTrack!.id
        let openingGroup = UUID()
        let closingGroup = UUID()
        project.clips = [
            TimelineClip(assetID: assets[0].id, trackID: videoTrackID, timelineStartFrame: 0, durationFrames: 130, linkedGroupID: openingGroup),
            TimelineClip(assetID: assets[0].id, trackID: audioTrackID, timelineStartFrame: 0, durationFrames: 130, linkedGroupID: openingGroup),
            TimelineClip(assetID: assets[1].id, trackID: videoTrackID, timelineStartFrame: 130, durationFrames: 137, linkedGroupID: closingGroup),
            TimelineClip(assetID: assets[1].id, trackID: audioTrackID, timelineStartFrame: 130, durationFrames: 137, linkedGroupID: closingGroup)
        ]
        return project
    }
}
