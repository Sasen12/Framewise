import Foundation
import XCTest
@testable import FramewiseCore

final class TranscriptCacheTests: XCTestCase {
    func testTranscriptSpansRoundTripInLocalCache() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "FramewiseTranscriptCacheTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let media = root.appending(path: "interview.mov")
        try Data(repeating: 4, count: 32).write(to: media)
        let key = try TranscriptCacheKey(mediaURL: media, localeIdentifier: "en-AU")
        let cache = LocalTranscriptCache(directory: root.appending(path: "cache", directoryHint: .isDirectory))
        let spans = [TranscriptionTimedSpan(startSeconds: 1.25, endSeconds: 2.4, text: "A grounded interview line", confidence: 0.96)]

        try cache.store(spans, for: key)

        XCTAssertEqual(cache.load(for: key), spans)
    }

    func testSourceModificationInvalidatesTranscriptCacheKey() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "FramewiseTranscriptCacheInvalidation-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let media = root.appending(path: "interview.mov")
        try Data(repeating: 4, count: 32).write(to: media)
        let originalKey = try TranscriptCacheKey(mediaURL: media, localeIdentifier: "en-AU")
        let cache = LocalTranscriptCache(directory: root.appending(path: "cache", directoryHint: .isDirectory))
        try cache.store([], for: originalKey)

        try Data(repeating: 5, count: 33).write(to: media)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: Double(originalKey.modifiedAtMilliseconds) / 1_000 + 10)],
            ofItemAtPath: media.path
        )
        let updatedKey = try TranscriptCacheKey(mediaURL: media, localeIdentifier: "en-AU")

        XCTAssertNotEqual(updatedKey, originalKey)
        XCTAssertNil(cache.load(for: updatedKey))
    }

    func testTranscriptionEngineRevisionSeparatesCacheWithoutChangingAppleCacheKey() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "FramewiseTranscriptEngineCache-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let media = root.appending(path: "interview.mov")
        try Data(repeating: 4, count: 32).write(to: media)

        let existingKey = try TranscriptCacheKey(mediaURL: media, localeIdentifier: "en-AU")
        let appleEngineKey = try TranscriptCacheKey(
            mediaURL: media,
            localeIdentifier: "en-AU",
            engineRevision: OnDeviceSpeechTranscriptionService().cacheRevision
        )
        let alternateEngineKey = try TranscriptCacheKey(
            mediaURL: media,
            localeIdentifier: "en-AU",
            engineRevision: "whisper.cpp-small.en-v1"
        )

        XCTAssertEqual(existingKey, appleEngineKey, "The engine boundary must retain existing Apple transcript cache hits.")
        XCTAssertNotEqual(existingKey, alternateEngineKey, "A different transcription engine must not reuse cached recognition text.")
    }
}
