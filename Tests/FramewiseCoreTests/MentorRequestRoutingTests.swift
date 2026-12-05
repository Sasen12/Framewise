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
