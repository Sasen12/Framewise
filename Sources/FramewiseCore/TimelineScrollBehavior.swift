import Foundation

/// Playback-follow behavior for the timeline. This setting affects only
/// automatic following; the user can still scroll, zoom, and scrub normally.
public enum TimelineScrollMode: String, CaseIterable, Codable, Equatable, Identifiable, Sendable {
    case noScroll
    case pageScroll
    case smoothScroll

    public var id: String { rawValue }

    public var title: String {
        return switch self {
        case .noScroll: "No Scroll"
        case .pageScroll: "Page Scroll"
        case .smoothScroll: "Smooth Scroll"
        }
    }

    /// Chooses a presentation action from the playhead's viewport position.
    /// `isPlaybackAdvance` must be false for manual seeks and scrubbing.
    public func followAction(
        playheadX: Double,
        viewportWidth: Double,
        isPlaybackAdvance: Bool
    ) -> TimelineFollowAction {
        guard isPlaybackAdvance,
              playheadX.isFinite,
              viewportWidth.isFinite,
              viewportWidth > 0 else { return .none }

        return switch self {
        case .noScroll:
            .none
        case .pageScroll:
            playheadX >= viewportWidth - 28 || playheadX < 0 ? .page : .none
        case .smoothScroll:
            .smooth
        }
    }
}

public enum TimelineFollowAction: Equatable, Sendable {
    case none
    case page
    case smooth
}

/// Filters playhead changes so a seek is not mistaken for playback. A short
/// two-second allowance accommodates UI updates coalesced during high-resolution
/// preview playback; active user scrubbing remains an explicit disqualifier.
public enum TimelinePlaybackFollowPolicy {
    public static func isContinuousPlayback(
        frame: Int64,
        previousFrame: Int64?,
        framesPerSecond: Double,
        isPlaying: Bool,
        isScrubbing: Bool
    ) -> Bool {
        guard isPlaying,
              !isScrubbing,
              let previousFrame,
              framesPerSecond.isFinite,
              framesPerSecond > 0 else { return false }
        let delta = frame - previousFrame
        let maximumNormalStep = max(3, Int64((framesPerSecond * 2).rounded()))
        return delta > 0 && delta <= maximumNormalStep
    }
}
