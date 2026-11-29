import FramewiseCore
import Testing

@Suite("Local transcription timeline mapping")
struct TranscriptionWorkflowTests {
    @Test
    func longClipsUseBoundedChunksWithDeterministicOverlapOwnership() throws {
        let chunks = TranscriptionChunkPlanner.make(durationSeconds: 245, maximumChunkSeconds: 120, overlapSeconds: 1.5)
        #expect(chunks.count == 3)
        #expect(chunks.allSatisfy { $0.durationSeconds <= 123 })
        #expect(chunks[0].sourceOffsetSeconds == 0)
        #expect(chunks[1].sourceOffsetSeconds == 118.5)
        #expect(chunks[2].sourceOffsetSeconds == 238.5)

        let boundarySpanInFirst = TranscriptionTimedSpan(startSeconds: 119.7, endSeconds: 120.1, text: " trust")
        let boundarySpanInSecond = TranscriptionTimedSpan(startSeconds: 1.2, endSeconds: 1.6, text: " trust")
        #expect(chunks[0].owns(boundarySpanInFirst))
        #expect(!chunks[1].owns(boundarySpanInSecond))

        let nextSpanInFirst = TranscriptionTimedSpan(startSeconds: 120.2, endSeconds: 120.5, text: " matters")
        let nextSpanInSecond = TranscriptionTimedSpan(startSeconds: 1.7, endSeconds: 2.0, text: " matters")
        #expect(!chunks[0].owns(nextSpanInFirst))
        #expect(chunks[1].owns(nextSpanInSecond))
        #expect(chunks[1].movingToSourceTime(boundarySpanInSecond).startSeconds == 119.7)
    }

    @Test
    func transcriptWordsBecomeEditableFrameAccurateCaptionDrafts() {
        let spans = [
            TranscriptionTimedSpan(startSeconds: 0.12, endSeconds: 0.40, text: " We", confidence: 0.8),
            TranscriptionTimedSpan(startSeconds: 0.45, endSeconds: 0.65, text: " listen.", confidence: 0.9),
            TranscriptionTimedSpan(startSeconds: 1.2, endSeconds: 1.5, text: " Every", confidence: 0.7),
            TranscriptionTimedSpan(startSeconds: 1.55, endSeconds: 1.9, text: " time.", confidence: 0.9)
        ]

        let cues = TranscriptCueBuilder.build(
            spans: spans,
            timelineStartFrame: 100,
            clipDurationFrames: 150,
            frameRate: .fps25
        )

        #expect(cues.count == 2)
        #expect(cues[0].text == "We listen.")
        #expect(cues[0].startFrame == 103)
        #expect(cues[0].endFrame == 116)
        #expect(abs((cues[0].confidence ?? 0) - 0.85) < 0.000_001)
        #expect(cues[1].text == "Every time.")
        #expect(cues[1].startFrame == 130)
        #expect(cues[1].endFrame == 148)
    }

    @Test
    func cueBuilderSplitsLongLinesAndClampsToSelectedClip() {
        let spans = [
            TranscriptionTimedSpan(startSeconds: 0, endSeconds: 0.4, text: " A"),
            TranscriptionTimedSpan(startSeconds: 0.4, endSeconds: 0.8, text: " careful"),
            TranscriptionTimedSpan(startSeconds: 0.8, endSeconds: 1.2, text: " customer"),
            TranscriptionTimedSpan(startSeconds: 1.2, endSeconds: 1.6, text: " trusts"),
            TranscriptionTimedSpan(startSeconds: 1.6, endSeconds: 2.0, text: " the"),
            TranscriptionTimedSpan(startSeconds: 2.0, endSeconds: 2.4, text: " process"),
            TranscriptionTimedSpan(startSeconds: 2.4, endSeconds: 2.8, text: " completely."),
            TranscriptionTimedSpan(startSeconds: 40, endSeconds: 40.2, text: " Outside range")
        ]

        let cues = TranscriptCueBuilder.build(
            spans: spans,
            timelineStartFrame: 20,
            clipDurationFrames: 75,
            frameRate: .fps25,
            maximumCharacters: 22
        )

        #expect(cues.count >= 2)
        #expect(cues.allSatisfy { $0.startFrame >= 20 && $0.endFrame <= 95 && $0.startFrame < $0.endFrame })
        #expect(cues.allSatisfy { $0.text.count <= 22 })
        #expect(!cues.contains(where: { $0.text.contains("Outside range") }))
    }

    @Test
    func invalidAndEmptyTranscriptionSpansAreIgnored() {
        let spans = [
            TranscriptionTimedSpan(startSeconds: .nan, endSeconds: 1, text: "invalid"),
            TranscriptionTimedSpan(startSeconds: 1, endSeconds: 1, text: "zero duration"),
            TranscriptionTimedSpan(startSeconds: 2, endSeconds: 3, text: "  ")
        ]
        #expect(TranscriptCueBuilder.build(
            spans: spans,
            timelineStartFrame: 0,
            clipDurationFrames: 100,
            frameRate: .fps25
        ).isEmpty)
    }

    @Test
    func fillerWordDetectionUsesExactIndividuallyTimedWordsOnly() {
        let spans = [
            TranscriptionTimedSpan(startSeconds: 0.10, endSeconds: 0.28, text: " Um,"),
            TranscriptionTimedSpan(startSeconds: 0.34, endSeconds: 0.51, text: "uh"),
            TranscriptionTimedSpan(startSeconds: 0.7, endSeconds: 0.95, text: "like"),
            TranscriptionTimedSpan(startSeconds: 1.0, endSeconds: 1.4, text: "um, I think"),
            TranscriptionTimedSpan(startSeconds: 1.6, endSeconds: 1.8, text: "Erm.")
        ]

        let matches = FillerWordDetector.find(in: spans, words: ["um", "uh", "erm", "you know"])

        #expect(matches.map(\.word) == ["um", "uh", "erm"])
        #expect(matches.map(\.span.startSeconds) == [0.10, 0.34, 1.6])
        #expect(!matches.contains(where: { $0.span.text.contains("I think") }))
    }

    @Test
    func timedWordRangeRoundsInwardAndStaysInsideTheSelectedClip() {
        let word = TranscriptionTimedSpan(startSeconds: 0.45, endSeconds: 0.65, text: " uh")
        #expect(word.timelineFrameRange(startingAt: 100, clipDurationFrames: 150, frameRate: .fps25) == 112..<116)

        let edgeWord = TranscriptionTimedSpan(startSeconds: 4.95, endSeconds: 5.2, text: " um")
        #expect(edgeWord.timelineFrameRange(startingAt: 100, clipDurationFrames: 125, frameRate: .fps25) == 224..<225)
        #expect(TranscriptionTimedSpan(startSeconds: 5.0, endSeconds: 5.2, text: " beyond")
            .timelineFrameRange(startingAt: 100, clipDurationFrames: 125, frameRate: .fps25) == nil)
    }

    @Test
    func fillerWordTextRemovalPreservesSurroundingPunctuationAndWords() {
        #expect(FillerWordDetector.removingFirstOccurrence(of: "um", from: "Um, I think so.") == "I think so.")
        #expect(FillerWordDetector.removingFirstOccurrence(of: "um", from: "I, um, actually think.") == "I, actually think.")
        #expect(FillerWordDetector.removingFirstOccurrence(of: "um", from: "I um. Next") == "I. Next")
        #expect(FillerWordDetector.removingFirstOccurrence(of: "um", from: "umbrella") == nil)
    }
}
