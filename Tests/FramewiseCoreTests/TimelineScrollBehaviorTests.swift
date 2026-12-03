import FramewiseCore
import Testing

@Suite("Timeline playback scrolling")
struct TimelineScrollBehaviorTests {
    @Test
    func pageScrollIsDefaultAndMovesOnlyAtVisibleEdges() {
        let mode = TimelineScrollMode(rawValue: "invalid") ?? .pageScroll

        #expect(mode == .pageScroll)
        #expect(mode.followAction(playheadX: 640, viewportWidth: 1_000, isPlaybackAdvance: true) == .none)
        #expect(mode.followAction(playheadX: 972, viewportWidth: 1_000, isPlaybackAdvance: true) == .page)
        #expect(mode.followAction(playheadX: -1, viewportWidth: 1_000, isPlaybackAdvance: true) == .page)
    }

    @Test
    func smoothAndNoScrollModesRespectPlaybackOnly() {
        #expect(TimelineScrollMode.smoothScroll.followAction(
            playheadX: 100,
            viewportWidth: 1_000,
            isPlaybackAdvance: true
        ) == .smooth)
        #expect(TimelineScrollMode.noScroll.followAction(
            playheadX: 1_200,
            viewportWidth: 1_000,
            isPlaybackAdvance: true
        ) == .none)
        #expect(TimelineScrollMode.smoothScroll.followAction(
            playheadX: 1_200,
            viewportWidth: 1_000,
            isPlaybackAdvance: false
        ) == .none)
    }

    @Test
    func invalidGeometryNeverRequestsScrolling() {
        #expect(TimelineScrollMode.pageScroll.followAction(
            playheadX: .nan,
            viewportWidth: 1_000,
            isPlaybackAdvance: true
        ) == .none)
        #expect(TimelineScrollMode.pageScroll.followAction(
            playheadX: 10,
            viewportWidth: 0,
            isPlaybackAdvance: true
        ) == .none)
    }

    @Test
    func playbackDetectionToleratesCoalescedFramesButRejectsScrubbingAndSeeks() {
        #expect(TimelinePlaybackFollowPolicy.isContinuousPlayback(
            frame: 101,
            previousFrame: 100,
            framesPerSecond: 25,
            isPlaying: true,
            isScrubbing: false
        ))
        #expect(TimelinePlaybackFollowPolicy.isContinuousPlayback(
            frame: 150,
            previousFrame: 100,
            framesPerSecond: 25,
            isPlaying: true,
            isScrubbing: false
        ))
        #expect(!TimelinePlaybackFollowPolicy.isContinuousPlayback(
            frame: 151,
            previousFrame: 100,
            framesPerSecond: 25,
            isPlaying: true,
            isScrubbing: false
        ))
        #expect(!TimelinePlaybackFollowPolicy.isContinuousPlayback(
            frame: 101,
            previousFrame: 100,
            framesPerSecond: 25,
            isPlaying: true,
            isScrubbing: true
        ))
        #expect(!TimelinePlaybackFollowPolicy.isContinuousPlayback(
            frame: 101,
            previousFrame: 100,
            framesPerSecond: 25,
            isPlaying: false,
            isScrubbing: false
        ))
    }
}
