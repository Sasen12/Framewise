import CryptoKit
import Foundation

/// Stable identity for a local transcript. A cache entry is invalidated when the
/// source file, language, or recognition pipeline changes.
public struct TranscriptCacheKey: Codable, Hashable, Sendable {
    public var sourcePath: String
    public var byteCount: Int64
    public var modifiedAtMilliseconds: Int64
    public var localeIdentifier: String
    public var engineRevision: String

    public init(
        mediaURL: URL,
        localeIdentifier: String,
        engineRevision: String = "speech-analyzer-v2-confidence"
    ) throws {
        let url = mediaURL.standardizedFileURL
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber,
              let modifiedAt = attributes[.modificationDate] as? Date else {
            throw TranscriptCacheError.sourceMetadataUnavailable
        }
        sourcePath = url.path
        byteCount = size.int64Value
        modifiedAtMilliseconds = Int64((modifiedAt.timeIntervalSince1970 * 1_000).rounded())
        self.localeIdentifier = Locale(identifier: localeIdentifier).identifier(.bcp47).lowercased()
        self.engineRevision = engineRevision
    }

    fileprivate var filename: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let digest = SHA256.hash(data: (try? encoder.encode(self)) ?? Data())
        return digest.map { String(format: "%02x", $0) }.joined() + ".json"
    }
}

public enum TranscriptCacheError: Error, LocalizedError, Equatable {
    case sourceMetadataUnavailable

    public var errorDescription: String? {
        "Framewise could not read the source file details needed to cache its transcript."
    }
}

/// Stores only time-coded recognition text in Application Support. Original media
/// remains at its source location and is never copied into this cache.
public struct LocalTranscriptCache: Sendable {
    private struct Entry: Codable {
        var key: TranscriptCacheKey
        var spans: [TranscriptionTimedSpan]
    }

    private let directory: URL

    public init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
    }

    public func load(for key: TranscriptCacheKey) -> [TranscriptionTimedSpan]? {
        let file = directory.appending(path: key.filename)
        guard let data = try? Data(contentsOf: file),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.key == key else { return nil }
        return entry.spans
    }

    public func store(_ spans: [TranscriptionTimedSpan], for key: TranscriptCacheKey) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Entry(key: key, spans: spans))
        try data.write(to: directory.appending(path: key.filename), options: .atomic)
    }

    private static var defaultDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appending(path: "Framewise/TranscriptCache", directoryHint: .isDirectory)
    }
}
