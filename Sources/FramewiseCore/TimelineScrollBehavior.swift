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
    /// The program playhead and status display are sampled at 25 Hz. Smooth
    /// viewport movement reads AVPlayer directly on the display refresh clock.
    public static let playheadUpdateInterval = 1.0 / 25.0

    /// Calculates the horizontal offset needed to keep a playhead at a stable
    /// viewport position. The AppKit display-link driver calls this at the
    /// display's refresh cadence, using AVPlayer's playback clock.
    public static func smoothFollowOffset(
        playheadSeconds: Double,
        pixelsPerSecond: Double,
        viewportWidth: Double,
        contentWidth: Double,
        anchorFraction: Double = 0.34
    ) -> Double {
        guard playheadSeconds.isFinite,
              pixelsPerSecond.isFinite,
              viewportWidth.isFinite,
              contentWidth.isFinite,
              anchorFraction.isFinite,
              pixelsPerSecond > 0,
              viewportWidth > 0,
              contentWidth > 0 else { return 0 }

        let anchor = min(1, max(0, anchorFraction))
        let proposedOffset = playheadSeconds * pixelsPerSecond - viewportWidth * anchor
        let maximumOffset = max(0, contentWidth - viewportWidth)
        return min(maximumOffset, max(0, proposedOffset))
    }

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
