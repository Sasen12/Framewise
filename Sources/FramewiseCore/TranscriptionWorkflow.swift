import Foundation

public struct TranscriptionTimedSpan: Codable, Hashable, Sendable {
    public var startSeconds: Double
    public var endSeconds: Double
    public var text: String
    public var confidence: Double?

    public init(startSeconds: Double, endSeconds: Double, text: String, confidence: Double? = nil) {
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.text = text
        self.confidence = confidence
    }

    public func timelineFrameRange(
        startingAt timelineStartFrame: Int64,
        clipDurationFrames: Int64,
        frameRate: FrameRate
    ) -> Range<Int64>? {
        guard timelineStartFrame >= 0, clipDurationFrames > 0,
              startSeconds.isFinite, endSeconds.isFinite,
              startSeconds >= 0, endSeconds > startSeconds else { return nil }
        let (_, clipEndOverflow) = timelineStartFrame.addingReportingOverflow(clipDurationFrames)
        guard !clipEndOverflow else { return nil }
        let clipDurationSeconds = Double(clipDurationFrames) / frameRate.framesPerSecond
        let boundedEnd = min(endSeconds, clipDurationSeconds)
        guard startSeconds < boundedEnd else { return nil }
        let rawStart = startSeconds * frameRate.framesPerSecond
        let rawEnd = boundedEnd * frameRate.framesPerSecond
        guard rawStart.isFinite, rawEnd.isFinite,
              rawStart < Double(Int64.max), rawEnd < Double(Int64.max) else { return nil }
        let startOffset = Int64(ceil(rawStart))
        let endOffset = Int64(floor(rawEnd))
        guard endOffset > startOffset,
              startOffset <= Int64.max - timelineStartFrame,
              endOffset <= Int64.max - timelineStartFrame else { return nil }
        return (timelineStartFrame + startOffset)..<(timelineStartFrame + endOffset)
    }
}

public struct FillerWordMatch: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var word: String
    public var span: TranscriptionTimedSpan

    public init(id: UUID = UUID(), word: String, span: TranscriptionTimedSpan) {
        self.id = id
        self.word = word
        self.span = span
    }
}

public enum FillerWordDetector {
    /// Matches only timed spans containing one lexical token. Multiword attributed runs
    /// are skipped rather than assigning invented word boundaries to them.
    public static func find(in spans: [TranscriptionTimedSpan], words: [String]) -> [FillerWordMatch] {
        let terms = Set(words.compactMap(singleWordToken))
        guard !terms.isEmpty else { return [] }
        return spans.compactMap { span in
            guard span.startSeconds.isFinite, span.endSeconds.isFinite,
                  span.startSeconds >= 0, span.endSeconds > span.startSeconds,
                  let token = singleWordToken(span.text), terms.contains(token) else { return nil }
            return FillerWordMatch(word: token, span: span)
        }.sorted {
            if $0.span.startSeconds != $1.span.startSeconds { return $0.span.startSeconds < $1.span.startSeconds }
            return $0.span.endSeconds < $1.span.endSeconds
        }
    }

    /// Removes one token while cleaning the nearest separator. Returns nil if the cue
    /// does not contain that word as a standalone token.
    public static func removingFirstOccurrence(of word: String, from text: String) -> String? {
        guard let token = singleWordToken(word) else { return nil }
        let escaped = NSRegularExpression.escapedPattern(for: token)
        guard let expression = try? NSRegularExpression(
            pattern: "(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])",
            options: [.caseInsensitive]
        ) else { return nil }
        let searchRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = expression.firstMatch(in: text, range: searchRange),
              let tokenRange = Range(match.range, in: text) else { return nil }
        var left = String(text[..<tokenRange.lowerBound])
        var right = String(text[tokenRange.upperBound...])
        left = left.trimmingCharacters(in: .whitespacesAndNewlines)
        right = right.trimmingCharacters(in: .whitespacesAndNewlines)

        if left.isEmpty {
            if right.first.map(isEdgePunctuation) == true { right.removeFirst() }
            return right.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if right.isEmpty {
            if left.last.map(isEdgePunctuation) == true { left.removeLast() }
            return left.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if right.first.map(isConnectorSeparator) == true {
            right.removeFirst()
        } else if left.last.map(isConnectorSeparator) == true {
            left.removeLast()
        } else if right.first.map(isEdgePunctuation) == true {
            var cleanedLeft = left
            if cleanedLeft.last.map(isConnectorSeparator) == true { cleanedLeft.removeLast() }
            if right.count == 1 { return cleanedLeft }
            return cleanedLeft + right
        }
        let cleanedLeft = left.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedRight = right.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanedLeft.isEmpty { return cleanedRight }
        if cleanedRight.isEmpty { return cleanedLeft }
        return cleanedLeft + " " + cleanedRight
    }

    private static func singleWordToken(_ text: String) -> String? {
        let tokens = text.split { character in
            !character.isLetter && !character.isNumber && character != "'" && character != "’"
        }
        guard tokens.count == 1 else { return nil }
        let token = String(tokens[0]).lowercased()
        return token.isEmpty ? nil : token
    }

    private static func isConnectorSeparator(_ character: Character) -> Bool {
        ",;:—–-".contains(character)
    }

    private static func isEdgePunctuation(_ character: Character) -> Bool {
        ",;:—–-!? .".contains(character)
    }
}

public struct SpeechTranscriptionResult: Hashable, Sendable {
    public var captions: [TranscriptCueDraft]
    /// Time-coded recognition runs relative to the selected clip's source in-point.
    /// Consumers may use word-level runs only when the OS supplies individual-word timing.
    public var timedSpans: [TranscriptionTimedSpan]

    public init(captions: [TranscriptCueDraft], timedSpans: [TranscriptionTimedSpan]) {
        self.captions = captions
        self.timedSpans = timedSpans
    }
}

public struct TranscriptionChunk: Hashable, Sendable, Identifiable {
    public var index: Int
    public var sourceOffsetSeconds: Double
    public var durationSeconds: Double
    public var ownedStartSeconds: Double
    public var ownedEndSeconds: Double
    public var id: Int { index }

    public func owns(_ span: TranscriptionTimedSpan) -> Bool {
        let midpoint = sourceOffsetSeconds + (span.startSeconds + span.endSeconds) / 2
        return midpoint >= ownedStartSeconds && midpoint < ownedEndSeconds
    }

    public func movingToSourceTime(_ span: TranscriptionTimedSpan) -> TranscriptionTimedSpan {
        TranscriptionTimedSpan(
            startSeconds: sourceOffsetSeconds + span.startSeconds,
            endSeconds: sourceOffsetSeconds + span.endSeconds,
            text: span.text,
            confidence: span.confidence
        )
    }
}

public enum TranscriptionProgressMapper {
    private static let audioPreparationShare = 0.35

    public static func extractingAudio(fraction: Double, chunkIndex: Int, chunkCount: Int) -> Double {
        mapped(fraction: fraction, chunkIndex: chunkIndex, chunkCount: chunkCount, phaseStart: 0, phaseShare: audioPreparationShare)
    }

    public static func recognizingSpeech(fraction: Double, chunkIndex: Int, chunkCount: Int) -> Double {
        mapped(
            fraction: fraction, chunkIndex: chunkIndex, chunkCount: chunkCount,
            phaseStart: audioPreparationShare, phaseShare: 1 - audioPreparationShare
        )
    }

    private static func mapped(
        fraction: Double,
        chunkIndex: Int,
        chunkCount: Int,
        phaseStart: Double,
        phaseShare: Double
    ) -> Double {
        guard chunkCount > 0, chunkIndex >= 0, chunkIndex < chunkCount else { return 0 }
        let bounded = min(1, max(0, fraction.isFinite ? fraction : 0))
        return min(1, max(0, (Double(chunkIndex) + phaseStart + bounded * phaseShare) / Double(chunkCount)))
    }
}

/// Flags repeated spoken passages such as camera proxies or duplicate exports.
/// Five-word shingles tolerate isolated ASR differences without using project-
/// specific vocabulary or treating a short shared phrase as a duplicate.
public enum TranscriptRedundancyDetector {
    public static func isNearDuplicate(
        _ candidate: [TranscriptionTimedSpan],
        of previousSources: [[TranscriptionTimedSpan]],
        minimumWordCount: Int = 24,
        minimumShingleMatch: Double = 0.60
    ) -> Bool {
        let candidateWords = normalizedWords(candidate)
        guard candidateWords.count >= max(1, minimumWordCount) else { return false }
        let candidateShingles = shingles(in: candidateWords)
        guard candidateShingles.count >= 12 else { return false }
        let threshold = min(1, max(0, minimumShingleMatch.isFinite ? minimumShingleMatch : 1))
        return previousSources.contains { previous in
            let previousShingles = shingles(in: normalizedWords(previous))
            guard !previousShingles.isEmpty else { return false }
            let matches = candidateShingles.intersection(previousShingles).count
            return Double(matches) / Double(candidateShingles.count) >= threshold
        }
    }

    private static func normalizedWords(_ spans: [TranscriptionTimedSpan]) -> [String] {
        spans
            .sorted { $0.startSeconds < $1.startSeconds }
            .flatMap { span in
                span.text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            }
    }

    private static func shingles(in words: [String], length: Int = 5) -> Set<String> {
        guard words.count >= length else { return [] }
        return Set((0...(words.count - length)).map { start in
            words[start..<(start + length)].joined(separator: " ")
        })
    }
}

/// Separates sustained dialogue from incidental words picked up in workshop,
/// street, or room audio. It is used only when building a temporary dialogue reel;
/// all source assets remain available for visual review and manual editing.
public enum MeaningfulSpeechDetector {
    public static func containsMeaningfulSpeech(
        _ spans: [TranscriptionTimedSpan],
        sourceDurationSeconds: Double
    ) -> Bool {
        guard sourceDurationSeconds.isFinite, sourceDurationSeconds > 0 else { return false }
        let valid = spans.filter {
            $0.startSeconds.isFinite && $0.endSeconds.isFinite
                && $0.startSeconds >= 0 && $0.endSeconds > $0.startSeconds
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let wordCount = valid.reduce(0) { total, span in
            total + span.text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).count
        }
        let voicedSeconds = valid.reduce(0.0) { total, span in
            total + max(0, span.endSeconds - span.startSeconds)
        }
        let proportionalWordFloor = Int((sourceDurationSeconds * 0.25).rounded(.up))
        let minimumWords = sourceDurationSeconds < 20
            ? 8
            : max(12, min(40, proportionalWordFloor))
        let minimumVoicedSeconds = max(1.2, min(3.0, sourceDurationSeconds * 0.08))
        return wordCount >= minimumWords && voicedSeconds >= minimumVoicedSeconds
    }
}

public enum TranscriptionChunkPlanner {
    public static func make(
        durationSeconds: Double,
        maximumChunkSeconds: Double = 120,
        overlapSeconds: Double = 1.5
    ) -> [TranscriptionChunk] {
        guard durationSeconds.isFinite, durationSeconds > 0,
              maximumChunkSeconds.isFinite, maximumChunkSeconds > 0,
              overlapSeconds.isFinite, overlapSeconds >= 0 else { return [] }

        var chunks: [TranscriptionChunk] = []
        var ownedStart = 0.0
        while ownedStart < durationSeconds {
            let ownedEnd = min(durationSeconds, ownedStart + maximumChunkSeconds)
            let sourceOffset = max(0, ownedStart - overlapSeconds)
            let sourceEnd = min(durationSeconds, ownedEnd + overlapSeconds)
            chunks.append(TranscriptionChunk(
                index: chunks.count,
                sourceOffsetSeconds: sourceOffset,
                durationSeconds: sourceEnd - sourceOffset,
                ownedStartSeconds: ownedStart,
                ownedEndSeconds: ownedEnd
            ))
            ownedStart = ownedEnd
        }
        return chunks
    }
}

public struct TranscriptCueDraft: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var startFrame: Int64
    public var endFrame: Int64
    public var text: String
    public var confidence: Double?
    public var minimumConfidence: Double?

    public init(
        id: UUID = UUID(), startFrame: Int64, endFrame: Int64, text: String,
        confidence: Double? = nil, minimumConfidence: Double? = nil
    ) {
        self.id = id
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.text = text
        self.confidence = confidence
        self.minimumConfidence = minimumConfidence
    }
}

public enum TranscriptCueBuilder {
    public static func build(
        spans: [TranscriptionTimedSpan],
        timelineStartFrame: Int64,
        clipDurationFrames: Int64,
        frameRate: FrameRate,
        maximumCharacters: Int = 42,
        maximumCueSeconds: Double = 4.8,
        pauseSeconds: Double = 0.72
    ) -> [TranscriptCueDraft] {
        guard clipDurationFrames > 0, maximumCharacters > 0,
              maximumCueSeconds.isFinite, maximumCueSeconds > 0,
              pauseSeconds.isFinite, pauseSeconds >= 0 else { return [] }

        let ordered = spans
            .filter {
                $0.startSeconds.isFinite && $0.endSeconds.isFinite
                    && $0.startSeconds >= 0 && $0.endSeconds > $0.startSeconds
                    && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { $0.startSeconds < $1.startSeconds }

        var groups: [[TranscriptionTimedSpan]] = []
        var current: [TranscriptionTimedSpan] = []
        for span in ordered {
            let trimmed = span.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if let first = current.first, let last = current.last {
                let currentText = joinedText(current)
                let candidate = joinedText(current + [span])
                let gap = span.startSeconds - last.endSeconds
                let shouldBreak = gap > pauseSeconds
                    || candidate.count > maximumCharacters
                    || span.endSeconds - first.startSeconds > maximumCueSeconds
                    || endsSentence(currentText)
                if shouldBreak {
                    groups.append(current)
                    current = []
                }
            }
            current.append(span)
        }
        if !current.isEmpty { groups.append(current) }

        let clipEnd = timelineStartFrame + clipDurationFrames
        return groups.compactMap { group in
            guard let first = group.first, let last = group.last else { return nil }
            let clipDurationSeconds = Double(clipDurationFrames) / frameRate.framesPerSecond
            guard first.startSeconds < clipDurationSeconds, last.endSeconds > 0 else { return nil }
            let relativeStart = frameRate.frame(for: RationalTime(
                value: Int64((first.startSeconds * 1_000_000).rounded()), timescale: 1_000_000
            ))
            let relativeEnd = frameRate.frame(for: RationalTime(
                value: Int64((last.endSeconds * 1_000_000).rounded()), timescale: 1_000_000
            ))
            let start = min(clipEnd - 1, max(timelineStartFrame, timelineStartFrame + relativeStart))
            let end = min(clipEnd, max(start + 1, timelineStartFrame + relativeEnd))
            let text = joinedText(group).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let confidences = group.compactMap(\.confidence).filter { $0.isFinite && (0...1).contains($0) }
            let confidence = confidences.isEmpty ? nil : confidences.reduce(0, +) / Double(confidences.count)
            let minimumConfidence = confidences.min()
            return TranscriptCueDraft(
                startFrame: start, endFrame: end, text: text,
                confidence: confidence, minimumConfidence: minimumConfidence
            )
        }
    }

    private static func joinedText(_ spans: [TranscriptionTimedSpan]) -> String {
        spans.reduce(into: "") { result, span in result.append(span.text) }
    }

    private static func endsSentence(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.last.map { ".!?…".contains($0) } ?? false
    }
}
