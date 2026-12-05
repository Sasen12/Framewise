import Foundation

/// A durable, user-approved folder grant. The original path is used only to
/// map project references after the bookmark has been restored; it is never
/// accessed until the resolved bookmark has been opened by the app.
public struct MediaFolderAccessBookmark: Codable, Hashable, Sendable {
    public var originalFolderPath: String
    public var bookmarkData: Data

    public init(folderURL: URL) throws {
        let folder = folderURL.standardizedFileURL
        originalFolderPath = folder.path
        bookmarkData = try Self.makeBookmark(for: folder)
    }

    public func resolve() throws -> (url: URL, isStale: Bool) {
        var stale = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: bookmarkData, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
        } catch {
            // Framewise's current macOS target is not App Sandbox enabled.
            // Security-scoped bookmark creation can be unavailable there, so
            // accept a normal bookmark while still relying on NSOpenPanel and
            // macOS Files & Folders consent for the actual file access.
            stale = false
            url = try URL(resolvingBookmarkData: bookmarkData, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
        }
        return (url.standardizedFileURL, stale)
    }

    public func relativePath(for mediaPath: String) -> String? {
        MediaAccessPath.relativePath(of: mediaPath, under: originalFolderPath)
    }

    private static func makeBookmark(for url: URL) throws -> Data {
        if let scoped = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            return scoped
        }
        return try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
}

/// File-level bookmark for media selected in Framewise's import/relink panel.
public struct MediaFileAccessBookmark: Codable, Hashable, Sendable {
    public var originalPath: String
    public var bookmarkData: Data

    public init(fileURL: URL) throws {
        let file = fileURL.standardizedFileURL
        originalPath = file.path
        bookmarkData = try Self.makeBookmark(for: file)
    }

    public func resolve() throws -> (url: URL, isStale: Bool) {
        var stale = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: bookmarkData, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
        } catch {
            stale = false
            url = try URL(resolvingBookmarkData: bookmarkData, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
        }
        return (url.standardizedFileURL, stale)
    }

    private static func makeBookmark(for url: URL) throws -> Data {
        if let scoped = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            return scoped
        }
        return try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
}

public enum MediaAccessPath {
    /// Returns a relative path only when the file is a descendant of the
    /// selected folder. The component-aware test avoids prefix collisions
    /// such as `Media` accidentally matching `Media Backup`.
    public static func relativePath(of filePath: String, under folderPath: String) -> String? {
        let file = URL(fileURLWithPath: filePath).standardizedFileURL
        let folder = URL(fileURLWithPath: folderPath, isDirectory: true).standardizedFileURL
        let fileComponents = file.pathComponents
        let folderComponents = folder.pathComponents
        guard fileComponents.count > folderComponents.count,
              Array(fileComponents.prefix(folderComponents.count)) == folderComponents else { return nil }
        return fileComponents.dropFirst(folderComponents.count).joined(separator: "/")
    }

    public static func url(forRelativePath path: String, under folderURL: URL) -> URL? {
        guard !path.isEmpty,
              !path.split(separator: "/").contains("..") else { return nil }
        return path.split(separator: "/").reduce(folderURL.standardizedFileURL) { partial, component in
            partial.appendingPathComponent(String(component))
        }
    }
}

/// Locates uniquely named media inside a user-selected folder. The scan is
/// intentionally bounded: choosing a home or Documents root should not block
/// the editor, and ambiguous or incomplete searches must never guess a source.
public enum MediaFolderMediaSearch {
    /// Returns `nil` when enumeration was incomplete, failed, or exceeded the
    /// entry limit. A returned dictionary contains only names with exactly one
    /// matching regular file, keyed by lowercased file name.
    public static func uniqueFiles(
        named wantedNames: Set<String>,
        under folderURL: URL,
        maximumEntries: Int = 50_000
    ) -> [String: URL]? {
        guard maximumEntries > 0 else { return nil }
        let root = folderURL.standardizedFileURL
        var matches: [String: URL] = [:]
        var ambiguous = Set<String>()
        var visited = 0
        var didEncounterError = false
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in
                didEncounterError = true
                return true
            }
        ) else { return nil }

        for case let candidate as URL in enumerator {
            visited += 1
            guard visited <= maximumEntries else { return nil }
            let name = candidate.lastPathComponent.lowercased()
            guard wantedNames.contains(name), !ambiguous.contains(name),
                  let values = try? candidate.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            let safeCandidate = candidate.standardizedFileURL
            guard MediaAccessPath.relativePath(of: safeCandidate.path, under: root.path) != nil else { continue }
            if matches[name] == nil {
                matches[name] = safeCandidate
            } else {
                matches.removeValue(forKey: name)
                ambiguous.insert(name)
            }
        }
        guard !didEncounterError else { return nil }
        return matches
    }
}
