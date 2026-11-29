import Foundation

/// Chooses stable timeline ruler intervals from the current zoom and sequence length.
public struct TimelineRulerScale: Equatable, Sendable {
    public let pixelsPerSecond: Double
    public let majorIntervalSeconds: Double
    public let minorIntervalSeconds: Double

    public init(
        pixelsPerSecond: Double,
        durationSeconds: Double,
        minimumLabelSpacing: Double = 60,
        maximumMajorLabels: Int = 600
    ) {
        let safePixelsPerSecond = pixelsPerSecond.isFinite ? max(0.01, pixelsPerSecond) : 18
        self.pixelsPerSecond = safePixelsPerSecond

        let spacingDrivenInterval = max(0.01, minimumLabelSpacing) / safePixelsPerSecond
        let densityDrivenInterval = durationSeconds.isFinite && durationSeconds > 0
            ? durationSeconds / Double(max(1, maximumMajorLabels - 1))
            : 0
        let majorInterval = Self.niceCeiling(max(spacingDrivenInterval, densityDrivenInterval))
        majorIntervalSeconds = majorInterval
        minorIntervalSeconds = majorInterval / 5
    }

    public func majorTickSeconds(through durationSeconds: Double) -> [Double] {
        guard durationSeconds.isFinite, durationSeconds >= 0 else { return [0] }
        let lastIndex = min(600, max(0, Int(floor(durationSeconds / majorIntervalSeconds + 1e-9))))
        return (0...lastIndex).map { Double($0) * majorIntervalSeconds }
    }

    public func minorTickSeconds(through durationSeconds: Double, minimumTickSpacing: Double = 12) -> [Double] {
        guard durationSeconds.isFinite, durationSeconds > 0,
              minorIntervalSeconds * pixelsPerSecond >= minimumTickSpacing else { return [] }

        let lastIndex = min(3_000, max(0, Int(floor(durationSeconds / minorIntervalSeconds + 1e-9))))
        guard lastIndex > 0 else { return [] }
        return (1...lastIndex).compactMap { index in
            let seconds = Double(index) * minorIntervalSeconds
            let nearestMajor = (seconds / majorIntervalSeconds).rounded()
            guard abs(seconds - nearestMajor * majorIntervalSeconds) > minorIntervalSeconds * 1e-7 else { return nil }
            return seconds
        }
    }

    public static func fittedPixelsPerSecond(
        availableWidth: Double,
        durationSeconds: Double,
        trailingBufferSeconds: Double = 10,
        minimum: Double = 1,
        maximum: Double = 72
    ) -> Double {
        guard availableWidth.isFinite, durationSeconds.isFinite, durationSeconds > 0 else { return minimum }
        let buffer = trailingBufferSeconds.isFinite ? max(0, trailingBufferSeconds) : 0
        let candidate = availableWidth / max(1, durationSeconds + buffer)
        return min(maximum, max(minimum, candidate))
    }

    private static func niceCeiling(_ value: Double) -> Double {
        guard value.isFinite, value > 0 else { return 1 }
        let magnitude = pow(10, floor(log10(value)))
        for multiplier in [1.0, 2.0, 2.5, 5.0, 10.0] {
            let interval = multiplier * magnitude
            if interval >= value { return interval }
        }
        return 10 * magnitude
    }
}
