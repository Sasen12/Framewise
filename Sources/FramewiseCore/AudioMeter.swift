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
