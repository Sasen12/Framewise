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

    @Test
    func smoothFollowKeepsThePlayheadAnchoredAndClampsAtTimelineEdges() {
        #expect(TimelinePlaybackFollowPolicy.playheadUpdateInterval == 0.04)
        #expect(TimelinePlaybackFollowPolicy.smoothFollowOffset(
            playheadSeconds: 20,
            pixelsPerSecond: 100,
            viewportWidth: 1_000,
            contentWidth: 3_000
        ) == 1_660)
        #expect(TimelinePlaybackFollowPolicy.smoothFollowOffset(
            playheadSeconds: 1,
            pixelsPerSecond: 18,
            viewportWidth: 1_000,
            contentWidth: 3_000
        ) == 0)
        #expect(TimelinePlaybackFollowPolicy.smoothFollowOffset(
            playheadSeconds: 300,
            pixelsPerSecond: 18,
            viewportWidth: 1_000,
            contentWidth: 3_000
        ) == 2_000)
        #expect(TimelinePlaybackFollowPolicy.smoothFollowOffset(
            playheadSeconds: .nan,
            pixelsPerSecond: 18,
            viewportWidth: 1_000,
            contentWidth: 3_000
        ) == 0)
    }

    @Test
    func smoothFollowAdvancesByThePlaybackDistanceBetweenRefreshes() {
        let first = TimelinePlaybackFollowPolicy.smoothFollowOffset(
            playheadSeconds: 20,
            pixelsPerSecond: 90,
            viewportWidth: 1_200,
            contentWidth: 5_000
        )
        let next = TimelinePlaybackFollowPolicy.smoothFollowOffset(
            playheadSeconds: 20 + 1.0 / 60.0,
            pixelsPerSecond: 90,
            viewportWidth: 1_200,
            contentWidth: 5_000
        )

        #expect(abs((next - first) - 1.5) < 0.001)
    }
}
