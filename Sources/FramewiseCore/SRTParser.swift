import Foundation

public enum SRTError: Error, Equatable {
    case malformedBlock(Int)
    case invalidTimestamp(String)
    case invalidRange(Int)
}

public enum SRTParser {
    public static func parse(_ text: String, frameRate: FrameRate, trackID: UUID) throws -> [Caption] {
        let blocks = text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        return try blocks.enumerated().map { index, block in
            let lines = block.components(separatedBy: .newlines)
            guard lines.count >= 3, let timing = lines.dropFirst().first,
                  let arrow = timing.range(of: " --> ") else {
                throw SRTError.malformedBlock(index + 1)
            }
            let startText = String(timing[..<arrow.lowerBound])
            let endText = String(timing[arrow.upperBound...])
            let start = try parseTimestamp(startText)
            let end = try parseTimestamp(endText)
            let startFrame = frameRate.frame(for: start)
            let endFrame = frameRate.frame(for: end)
            guard endFrame > startFrame else { throw SRTError.invalidRange(index + 1) }
            let captionText = lines.dropFirst(2).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return Caption(trackID: trackID, startFrame: startFrame, endFrame: endFrame, text: captionText)
        }
    }

    public static func encode(_ captions: [Caption], frameRate: FrameRate) -> String {
        captions.sorted { $0.startFrame < $1.startFrame }.enumerated().map { index, caption in
            let start = format(frameRate.time(forFrame: caption.startFrame))
            let end = format(frameRate.time(forFrame: caption.endFrame))
            return "\(index + 1)\n\(start) --> \(end)\n\(caption.text)"
        }.joined(separator: "\n\n")
    }

    public static func clipped(_ captions: [Caption], to timelineDurationFrames: Int64) -> [Caption] {
        captions.compactMap { caption in
            let start = max(0, caption.startFrame)
            let end = min(timelineDurationFrames, caption.endFrame)
            guard start < end else { return nil }
            var result = caption
            result.startFrame = start
            result.endFrame = end
            return result
        }
    }

    private static func parseTimestamp(_ value: String) throws -> RationalTime {
        let normalized = value.replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let hours = Int64(parts[0]), let minutes = Int64(parts[1]),
              let seconds = Double(parts[2]), seconds.isFinite,
              hours >= 0, minutes >= 0, minutes < 60, seconds >= 0, seconds < 60 else {
            throw SRTError.invalidTimestamp(value)
        }
        let milliseconds = Int64((Double(hours * 3_600 + minutes * 60) + seconds) * 1_000)
        return RationalTime(value: milliseconds, timescale: 1_000)
    }

    private static func format(_ time: RationalTime) -> String {
        let totalMilliseconds = max(0, Int64((time.seconds * 1_000).rounded()))
        let hours = totalMilliseconds / 3_600_000
        let minutes = (totalMilliseconds / 60_000) % 60
        let seconds = (totalMilliseconds / 1_000) % 60
        let milliseconds = totalMilliseconds % 1_000
        return String(format: "%02lld:%02lld:%02lld,%03lld", hours, minutes, seconds, milliseconds)
    }
}
