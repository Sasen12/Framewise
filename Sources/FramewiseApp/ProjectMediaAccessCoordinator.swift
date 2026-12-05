import Foundation
import FramewiseCore
import OSLog

struct PreparedMediaFileAccess {
    let bookmark: MediaFileAccessBookmark
    let url: URL
}

struct ProjectMediaAccessResult {
    let resolvedURLs: [UUID: URL]
    let missingAssetIDs: Set<UUID>
}

@MainActor
final class ProjectMediaAccessCoordinator {
    static let shared = ProjectMediaAccessCoordinator()

    private struct FileGrant: Codable {
        var assetID: UUID
        var bookmark: MediaFileAccessBookmark
    }

    private struct FolderGrant: Codable {
        var bookmark: MediaFolderAccessBookmark
        var relativePathsByAssetID: [String: String]
    }

    private struct ProjectGrants: Codable {
        var projectFile: MediaFileAccessBookmark?
        var files: [FileGrant] = []
        var folders: [FolderGrant] = []
    }

    private let defaults = UserDefaults.standard
    private let logger = Logger(subsystem: "com.framewise.editor", category: "MediaAccess")
    private var activeProjectID: UUID?
    private var activeScopedURLs: [URL] = []
    private var currentResolvedURLs: [UUID: URL] = [:]

    private init() {}

    func beginProject(
        _ project: ProjectDocument,
        projectFileBookmark: MediaFileAccessBookmark? = nil
    ) -> ProjectMediaAccessResult {
        releaseActiveScopes()
        activeProjectID = project.id
        var grants = storedGrants(for: project.id)
        if let projectFileBookmark {
            grants.projectFile = projectFileBookmark
            persist(grants, for: project.id)
        }
        var resolved: [UUID: URL] = [:]
        var changed = false

        if let projectFile = grants.projectFile {
            do {
                let restored = try projectFile.resolve()
                if restored.url.startAccessingSecurityScopedResource() {
                    activeScopedURLs.append(restored.url)
                }
                if restored.isStale {
                    grants.projectFile = try MediaFileAccessBookmark(fileURL: restored.url)
                    changed = true
                }
            } catch {
                logger.error("Could not restore the selected project-file permission: \(error.localizedDescription, privacy: .public)")
            }
        }

        for index in grants.files.indices {
            let grant = grants.files[index]
            guard project.mediaAssets.contains(where: { $0.id == grant.assetID }) else { continue }
            do {
                let restored = try grant.bookmark.resolve()
                if restored.url.startAccessingSecurityScopedResource() {
                    activeScopedURLs.append(restored.url)
                }
                if restored.isStale {
                    grants.files[index].bookmark = try MediaFileAccessBookmark(fileURL: restored.url)
                    changed = true
                }
                if FileManager.default.fileExists(atPath: restored.url.path) {
                    resolved[grant.assetID] = restored.url
                }
            } catch {
                logger.error("Could not restore a previously approved media file grant: \(error.localizedDescription, privacy: .public)")
            }
        }

        for index in grants.folders.indices {
            do {
                let restored = try grants.folders[index].bookmark.resolve()
                if restored.url.startAccessingSecurityScopedResource() {
                    activeScopedURLs.append(restored.url)
                }
                if restored.isStale {
                    grants.folders[index].bookmark = try MediaFolderAccessBookmark(folderURL: restored.url)
                    changed = true
                }
                for (assetIDString, relativePath) in grants.folders[index].relativePathsByAssetID {
                    guard let assetID = UUID(uuidString: assetIDString), resolved[assetID] == nil,
                          let url = MediaAccessPath.url(forRelativePath: relativePath, under: restored.url),
                          FileManager.default.fileExists(atPath: url.path) else { continue }
                    resolved[assetID] = url
                }
            } catch {
                logger.error("Could not restore a previously approved media folder grant: \(error.localizedDescription, privacy: .public)")
            }
        }

        if changed { persist(grants, for: project.id) }
        currentResolvedURLs = resolved
        let allIDs = Set(project.mediaAssets.map(\.id))
        let missing = allIDs.subtracting(resolved.keys)
        if missing.isEmpty {
            logger.info("Restored authorized media for project; source count: \(project.mediaAssets.count, privacy: .public)")
        } else {
            logger.notice("Withheld source access pending one user-selected media folder; source count: \(missing.count, privacy: .public)")
        }
        return ProjectMediaAccessResult(resolvedURLs: resolved, missingAssetIDs: missing)
    }

    func prepareSelectedFile(_ url: URL) throws -> PreparedMediaFileAccess {
        let bookmark = try MediaFileAccessBookmark(fileURL: url)
        return try activate(bookmark)
    }

    func prepareProjectFile(_ url: URL, bookmark: MediaFileAccessBookmark? = nil) throws -> PreparedMediaFileAccess {
        if let bookmark { return try activate(bookmark) }
        return try prepareSelectedFile(url)
    }

    private func activate(_ bookmark: MediaFileAccessBookmark) throws -> PreparedMediaFileAccess {
        let restored = try bookmark.resolve()
        if restored.url.startAccessingSecurityScopedResource() {
            activeScopedURLs.append(restored.url)
        }
        logger.info("Activated one user-selected source file")
        return PreparedMediaFileAccess(bookmark: bookmark, url: restored.url)
    }

    func persistSelectedFile(
        _ prepared: PreparedMediaFileAccess,
        assetID: UUID,
        projectID: UUID
    ) {
        var grants = storedGrants(for: projectID)
        grants.files.removeAll { $0.assetID == assetID }
        grants.files.append(FileGrant(assetID: assetID, bookmark: prepared.bookmark))
        persist(grants, for: projectID)
        if activeProjectID == projectID { currentResolvedURLs[assetID] = prepared.url }
    }

    func persistProjectFile(_ prepared: PreparedMediaFileAccess, projectID: UUID) {
        var grants = storedGrants(for: projectID)
        grants.projectFile = prepared.bookmark
        persist(grants, for: projectID)
    }

    func authorizeFolder(_ folderURL: URL, for project: ProjectDocument) throws -> ProjectMediaAccessResult {
        let bookmark = try MediaFolderAccessBookmark(folderURL: folderURL)
        let restored = try bookmark.resolve()
        if restored.url.startAccessingSecurityScopedResource() {
            activeScopedURLs.append(restored.url)
        }
        var grants = storedGrants(for: project.id)

        var candidateURLsByName: [String: [URL]] = [:]
        let wantedNames = Set(project.mediaAssets.map { URL(fileURLWithPath: $0.path).lastPathComponent.lowercased() })
        if !wantedNames.isEmpty,
           let enumerator = FileManager.default.enumerator(
                at: restored.url,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
           ) {
            for case let candidate as URL in enumerator {
                let name = candidate.lastPathComponent.lowercased()
                guard wantedNames.contains(name),
                      (try? candidate.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                candidateURLsByName[name, default: []].append(candidate.standardizedFileURL)
            }
        }

        var relativePaths: [String: String] = [:]
        var resolvedURLs: [UUID: URL] = [:]
        for asset in project.mediaAssets {
            let candidate: URL?
            if let relative = bookmark.relativePath(for: asset.path),
               let expected = MediaAccessPath.url(forRelativePath: relative, under: restored.url),
               FileManager.default.fileExists(atPath: expected.path) {
                candidate = expected
            } else {
                let matches = candidateURLsByName[asset.name.lowercased()] ?? []
                candidate = matches.count == 1 ? matches[0] : nil
            }
            guard let candidate,
                  let relative = MediaAccessPath.relativePath(of: candidate.path, under: restored.url.path) else { continue }
            resolvedURLs[asset.id] = candidate
            relativePaths[asset.id.uuidString] = relative
        }

        grants.folders.removeAll { $0.bookmark.originalFolderPath == bookmark.originalFolderPath }
        grants.folders.append(FolderGrant(bookmark: bookmark, relativePathsByAssetID: relativePaths))
        persist(grants, for: project.id)
        currentResolvedURLs.merge(resolvedURLs) { _, new in new }
        logger.info("Authorized selected media folder; matched \(resolvedURLs.count, privacy: .public) of \(project.mediaAssets.count, privacy: .public) source items")
        let allIDs = Set(project.mediaAssets.map(\.id))
        return ProjectMediaAccessResult(
            resolvedURLs: currentResolvedURLs,
            missingAssetIDs: allIDs.subtracting(currentResolvedURLs.keys)
        )
    }

    func isAuthorized(assetID: UUID) -> Bool {
        currentResolvedURLs[assetID] != nil
    }

    func url(for assetID: UUID, fallback: URL) -> URL {
        currentResolvedURLs[assetID] ?? fallback
    }

    func endProject(_ projectID: UUID) {
        guard activeProjectID == projectID else { return }
        releaseActiveScopes()
        activeProjectID = nil
        currentResolvedURLs = [:]
    }

    private func releaseActiveScopes() {
        for url in activeScopedURLs.reversed() { url.stopAccessingSecurityScopedResource() }
        activeScopedURLs.removeAll(keepingCapacity: true)
        currentResolvedURLs.removeAll(keepingCapacity: true)
    }

    private func storedGrants(for projectID: UUID) -> ProjectGrants {
        guard let data = defaults.data(forKey: storageKey(for: projectID)),
              let grants = try? JSONDecoder().decode(ProjectGrants.self, from: data) else { return ProjectGrants() }
        return grants
    }

    private func persist(_ grants: ProjectGrants, for projectID: UUID) {
        guard let data = try? JSONEncoder().encode(grants) else { return }
        defaults.set(data, forKey: storageKey(for: projectID))
    }

    private func storageKey(for projectID: UUID) -> String {
        "Framewise.MediaAccess.project.\(projectID.uuidString)"
    }
}
