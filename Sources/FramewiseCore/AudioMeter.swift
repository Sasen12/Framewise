import Foundation

public struct AudioMeterReading: Sendable, Equatable {
    public let leftPeakDBFS: Double
    public let rightPeakDBFS: Double
    public let leftRMSDBFS: Double
    public let rightRMSDBFS: Double
    public let channelCount: Int

    /// True while the current peak window reaches or exceeds digital full scale.
    public var isClipping: Bool { leftPeakDBFS >= 0 || rightPeakDBFS >= 0 }

    public static let silence = AudioMeterReading(
        leftPeakDBFS: -60, rightPeakDBFS: -60,
        leftRMSDBFS: -60, rightRMSDBFS: -60,
        channelCount: 2
    )
}

/// A full-timeline sample-peak scan of the actual post-fader stereo mix.
/// This measures sample peak only; it is not a true-peak measurement and is not
/// a real-time meter reading.
public struct AudioMixSamplePeakAnalysis: Sendable, Equatable {
    public let leftPeakDBFS: Double
    public let rightPeakDBFS: Double
    public let measuredSampleFrames: Int64

    public var maximumPeakDBFS: Double { max(leftPeakDBFS, rightPeakDBFS) }
    public var isClipping: Bool { leftPeakDBFS >= 0 || rightPeakDBFS >= 0 }

    public init(leftPeakDBFS: Double, rightPeakDBFS: Double, measuredSampleFrames: Int64) {
        self.leftPeakDBFS = leftPeakDBFS
        self.rightPeakDBFS = rightPeakDBFS
        self.measuredSampleFrames = max(0, measuredSampleFrames)
    }
}

/// A short peak hold for playback meters. It changes only the meter display,
/// never the signal routed to preview or export.
public struct AudioMeterPeakHold: Sendable, Equatable {
    public private(set) var peakDBFS: Double?
    public private(set) var lastPeakTime: TimeInterval?
    public private(set) var lastClipTime: TimeInterval?

    public let holdDuration: TimeInterval
    public let fallRateDBPerSecond: Double

    public init(holdDuration: TimeInterval = 1.25, fallRateDBPerSecond: Double = 18) {
        self.holdDuration = max(0, holdDuration)
        self.fallRateDBPerSecond = max(0, fallRateDBPerSecond)
    }

    public mutating func observe(_ levelDBFS: Double, at time: TimeInterval) {
        guard levelDBFS.isFinite, time.isFinite else { return }
        let displayedPeakBeforeSample = displayedPeak(at: time) ?? -.infinity
        if peakDBFS == nil || levelDBFS >= displayedPeakBeforeSample {
            peakDBFS = levelDBFS
            lastPeakTime = time
        }
        if levelDBFS >= 0 {
            lastClipTime = time
        }
    }

    public func displayedPeak(at time: TimeInterval) -> Double? {
        guard let peakDBFS, let lastPeakTime, time.isFinite else { return nil }
        let elapsed = max(0, time - lastPeakTime)
        let shown = elapsed <= holdDuration
            ? peakDBFS
            : peakDBFS - ((elapsed - holdDuration) * fallRateDBPerSecond)
        return shown > -60 ? max(-60, shown) : nil
    }

    public func isClippingHeld(at time: TimeInterval) -> Bool {
        guard let lastClipTime, time.isFinite else { return false }
        let elapsed = time - lastClipTime
        return elapsed >= 0 && elapsed <= holdDuration
    }
}

/// Thread-safe readings from the preview mix. The audio callback only holds the lock
/// long enough to copy four scalar levels; UI work and formatting stay on the main actor.
public final class AudioMeterState: @unchecked Sendable {
    private let lock = NSLock()
    private var reading = AudioMeterReading.silence
    private var lastPublicationTime = 0.0

    public init() {}

    public func snapshot() -> AudioMeterReading {
        lock.lock()
        defer { lock.unlock() }
        return reading
    }

    func publish(
        leftPeak: Double, rightPeak: Double,
        leftRMS: Double, rightRMS: Double,
        channelCount: Int
    ) {
        lock.lock()
        let now = ProcessInfo.processInfo.systemUptime
        let previous = now - lastPublicationTime < 0.08 ? reading : .silence
        reading = AudioMeterReading(
            leftPeakDBFS: max(previous.leftPeakDBFS, leftPeak),
            rightPeakDBFS: max(previous.rightPeakDBFS, rightPeak),
            leftRMSDBFS: max(previous.leftRMSDBFS, leftRMS),
            rightRMSDBFS: max(previous.rightRMSDBFS, rightRMS),
            channelCount: channelCount
        )
        lastPublicationTime = now
        lock.unlock()
    }
}
