import Foundation
import Testing
@testable import FramewiseCore

struct MediaAccessAuthorizationTests {
    @Test
    func folderBookmarkRestoresAfterSerializationAndMapsNestedMedia() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FramewiseMediaGrant-\(UUID().uuidString)", isDirectory: true)
        let mediaFolder = root.appendingPathComponent("Camera/Sony", isDirectory: true)
        try FileManager.default.createDirectory(at: mediaFolder, withIntermediateDirectories: true)
        let mediaURL = mediaFolder.appendingPathComponent("interview.mp4")
        try Data("fixture".utf8).write(to: mediaURL)
        defer { try? FileManager.default.removeItem(at: root) }

        let bookmark = try MediaFolderAccessBookmark(folderURL: root)
        let persisted = try JSONEncoder().encode(bookmark)
        let decoded = try JSONDecoder().decode(MediaFolderAccessBookmark.self, from: persisted)
        let resolved = try decoded.resolve()
        #expect(!resolved.isStale)
        #expect(resolved.url.startAccessingSecurityScopedResource())
        defer { resolved.url.stopAccessingSecurityScopedResource() }

        let relative = try #require(decoded.relativePath(for: mediaURL.path))
        #expect(relative == "Camera/Sony/interview.mp4")
        let mapped = try #require(MediaAccessPath.url(forRelativePath: relative, under: resolved.url))
        #expect(mapped.standardizedFileURL == mediaURL.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: mapped.path))
    }

    @Test
    func folderMappingRejectsSiblingPrefixesAndParentTraversal() {
        #expect(MediaAccessPath.relativePath(of: "/Users/test/Media Backup/shot.mp4", under: "/Users/test/Media") == nil)
        #expect(MediaAccessPath.url(forRelativePath: "../private/shot.mp4", under: URL(fileURLWithPath: "/tmp/Media", isDirectory: true)) == nil)
    }

    @Test
    func folderSearchFindsNestedUniqueFilesAndRejectsAmbiguousOrIncompleteResults() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FramewiseMediaSearch-\(UUID().uuidString)", isDirectory: true)
        let first = root.appendingPathComponent("CameraA", isDirectory: true)
        let second = root.appendingPathComponent("CameraB", isDirectory: true)
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
        let unique = first.appendingPathComponent("unique.mp4")
        let duplicateA = first.appendingPathComponent("duplicate.mov")
        let duplicateB = second.appendingPathComponent("duplicate.mov")
        try Data("unique".utf8).write(to: unique)
        try Data("a".utf8).write(to: duplicateA)
        try Data("b".utf8).write(to: duplicateB)
        defer { try? FileManager.default.removeItem(at: root) }

        let matches = try #require(MediaFolderMediaSearch.uniqueFiles(
            named: ["unique.mp4", "duplicate.mov"],
            under: root
        ))
        #expect(matches["unique.mp4"]?.standardizedFileURL == unique.standardizedFileURL)
        #expect(matches["duplicate.mov"] == nil)

        #expect(MediaFolderMediaSearch.uniqueFiles(
            named: ["unique.mp4"],
            under: root,
            maximumEntries: 1
        ) == nil)
    }

    @Test
    func selectedFileBookmarkRestoresTheExactSelectedFile() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("FramewiseSelectedMedia-\(UUID().uuidString).mov")
        try Data("fixture".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let bookmark = try MediaFileAccessBookmark(fileURL: file)
        let restored = try bookmark.resolve()
        #expect(!restored.isStale)
        #expect(restored.url.startAccessingSecurityScopedResource())
        defer { restored.url.stopAccessingSecurityScopedResource() }
        #expect(restored.url.standardizedFileURL == file.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: restored.url.path))
    }
}
