import CryptoKit
import Foundation

/// Keys one local Vision classification to the exact source version and sample
/// time. The key fingerprint is hashed before it is written, so cache entries do
/// not persist source paths or media frames.
public struct ProjectMediaVisionObservationCacheKey: Codable, Hashable, Sendable {
    public var sourcePath: String
    public var byteCount: Int64
    public var modifiedAtMilliseconds: Int64
    public var sampleTimeMilliseconds: Int64
    public var analysisRevision: String

    public init(
        mediaURL: URL,
        sampleTimeSeconds: Double,
        analysisRevision: String = "apple-vision-classify-v1"
    ) throws {
        guard sampleTimeSeconds.isFinite, sampleTimeSeconds >= 0,
              !analysisRevision.isEmpty, analysisRevision.count <= 80 else {
            throw ProjectMediaVisionObservationCacheError.invalidKey
        }
        let url = mediaURL.standardizedFileURL
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber,
              let modifiedAt = attributes[.modificationDate] as? Date else {
            throw ProjectMediaVisionObservationCacheError.sourceMetadataUnavailable
        }
        sourcePath = url.path
        byteCount = size.int64Value
        modifiedAtMilliseconds = Int64((modifiedAt.timeIntervalSince1970 * 1_000).rounded())
        sampleTimeMilliseconds = Int64((sampleTimeSeconds * 1_000).rounded())
        self.analysisRevision = analysisRevision
    }

    fileprivate var fingerprint: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let digest = SHA256.hash(data: (try? encoder.encode(self)) ?? Data())
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

public enum ProjectMediaVisionObservationCacheError: Error, LocalizedError, Equatable {
    case invalidKey
    case sourceMetadataUnavailable
    case invalidObservation

    public var errorDescription: String? {
        switch self {
        case .invalidKey:
            "Framewise could not create a valid key for this visual sample."
        case .sourceMetadataUnavailable:
            "Framewise could not read the local source details needed to cache its visual sample."
        case .invalidObservation:
            "Framewise could not cache the visual labels because their values were invalid."
        }
    }
}

/// Caches compact Vision labels only. Source footage, sampled frames, and file
/// paths are not written to this cache.
public struct ProjectMediaVisionObservationCache: Sendable {
    private struct Entry: Codable {
        var keyFingerprint: String
        var labels: [ProjectVisualLabel]
    }

    private let directory: URL

    public init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
    }

    public func load(for key: ProjectMediaVisionObservationCacheKey) -> [ProjectVisualLabel]? {
        let file = directory.appending(path: key.fingerprint + ".json")
        guard let data = try? Data(contentsOf: file),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.keyFingerprint == key.fingerprint,
              entry.labels.count <= 8,
              entry.labels.allSatisfy({
                  !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      && $0.name.count <= 100 && $0.confidence.isFinite && (0...1).contains($0.confidence)
              }) else { return nil }
        return entry.labels
    }

    public func store(
        _ labels: [ProjectVisualLabel],
        for key: ProjectMediaVisionObservationCacheKey
    ) throws {
        guard labels.count <= 8,
              labels.allSatisfy({
                  !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      && $0.name.count <= 100 && $0.confidence.isFinite && (0...1).contains($0.confidence)
              }) else {
            throw ProjectMediaVisionObservationCacheError.invalidObservation
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(Entry(keyFingerprint: key.fingerprint, labels: labels))
        try data.write(to: directory.appending(path: key.fingerprint + ".json"), options: .atomic)
    }

    private static var defaultDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appending(path: "Framewise/VisionObservationCache", directoryHint: .isDirectory)
    }
}
