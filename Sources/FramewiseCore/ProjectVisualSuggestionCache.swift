import CryptoKit
import Foundation

/// Cache identity includes the source version, bounded shot range, analysis
/// revision, and selected model so stale descriptions cannot follow changed media.
public struct ProjectVisualSuggestionCacheKey: Codable, Hashable, Sendable {
    public var sourcePath: String
    public var byteCount: Int64
    public var modifiedAtMilliseconds: Int64
    public var segmentID: String
    public var sourceStartFrame: Int64
    public var durationFrames: Int64
    public var modelName: String
    public var analysisRevision: String

    public init(
        mediaURL: URL,
        segmentID: String,
        sourceStartFrame: Int64,
        durationFrames: Int64,
        modelName: String,
        analysisRevision: String = "timestamped-ordered-three-frame-v2"
    ) throws {
        let url = mediaURL.standardizedFileURL
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber,
              let modifiedAt = attributes[.modificationDate] as? Date else {
            throw ProjectVisualSuggestionCacheError.sourceMetadataUnavailable
        }
        self.sourcePath = url.path
        self.byteCount = size.int64Value
        self.modifiedAtMilliseconds = Int64((modifiedAt.timeIntervalSince1970 * 1_000).rounded())
        self.segmentID = segmentID
        self.sourceStartFrame = sourceStartFrame
        self.durationFrames = durationFrames
        self.modelName = modelName
        self.analysisRevision = analysisRevision
    }

    fileprivate var filename: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let digest = SHA256.hash(data: (try? encoder.encode(self)) ?? Data())
        return digest.map { String(format: "%02x", $0) }.joined() + ".json"
    }
}

public enum ProjectVisualSuggestionCacheError: Error, LocalizedError, Equatable {
    case sourceMetadataUnavailable
    case invalidSuggestion

    public var errorDescription: String? {
        switch self {
        case .sourceMetadataUnavailable:
            "Framewise could not read the source file details needed to cache its visual analysis."
        case .invalidSuggestion:
            "The visual suggestion does not match the selected source segment and model."
        }
    }
}

/// Stores short model descriptions and provenance only; sampled image bytes and
/// original media are never copied into the analysis cache.
public struct ProjectVisualSuggestionCache: Sendable {
    private struct Entry: Codable {
        var key: ProjectVisualSuggestionCacheKey
        var suggestion: ProjectVisualSuggestion
    }

    private let directory: URL

    public init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
    }

    public func load(for key: ProjectVisualSuggestionCacheKey) -> ProjectVisualSuggestion? {
        let file = directory.appending(path: key.filename)
        guard let data = try? Data(contentsOf: file),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.key == key,
              entry.suggestion.segmentID == key.segmentID,
              entry.suggestion.modelName == key.modelName else { return nil }
        return entry.suggestion
    }

    public func store(_ suggestion: ProjectVisualSuggestion, for key: ProjectVisualSuggestionCacheKey) throws {
        let timestampsAreValid = suggestion.sampledSourceTimes.map { times in
            !times.isEmpty
                && times.count <= 3
                && times.allSatisfy { $0.seconds.isFinite && $0.seconds >= 0 }
                && zip(times, times.dropFirst()).allSatisfy { earlier, later in
                    earlier.seconds <= later.seconds
                }
        } ?? true
        guard suggestion.segmentID == key.segmentID,
              suggestion.modelName == key.modelName,
              timestampsAreValid else {
            throw ProjectVisualSuggestionCacheError.invalidSuggestion
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Entry(key: key, suggestion: suggestion))
        try data.write(to: directory.appending(path: key.filename), options: .atomic)
    }

    private static var defaultDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appending(path: "Framewise/VisualSuggestionCache", directoryHint: .isDirectory)
    }
}
