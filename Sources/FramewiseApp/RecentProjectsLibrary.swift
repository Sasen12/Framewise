import AVFoundation
import AppKit
import CoreGraphics
import FramewiseCore
import ImageIO
import Observation
import UniformTypeIdentifiers

struct RecentProjectEntry: Codable, Hashable, Identifiable {
    var path: String
    var name: String
    var lastOpened: Date?
    var modifiedAt: Date?
    var sourceCount: Int? = nil
    var clipCount: Int? = nil
    var sequenceFrameRate: Double? = nil
    var durationSeconds: Double? = nil
    var projectBookmark: MediaFileAccessBookmark? = nil
    var id: String { path }

    var url: URL { URL(fileURLWithPath: path) }
    var activityDate: Date { lastOpened ?? modifiedAt ?? .distantPast }

    var activityDescription: String {
        if let lastOpened { return "Opened \(lastOpened.formatted(.relative(presentation: .named)))" }
        if let modifiedAt { return "Modified \(modifiedAt.formatted(.relative(presentation: .named)))" }
        return "Framewise project"
    }

    var editingDetails: String? {
        var details: [String] = []
        if let sourceCount { details.append("\(sourceCount) media") }
        if let clipCount { details.append("\(clipCount) clips") }
        if let sequenceFrameRate {
            details.append("\(sequenceFrameRate.formatted(.number.precision(.fractionLength(0...3)))) fps")
        }
        if let durationSeconds, durationSeconds > 0 {
            let totalSeconds = Int(durationSeconds.rounded())
            let hours = totalSeconds / 3_600
            let minutes = (totalSeconds % 3_600) / 60
            let seconds = totalSeconds % 60
            details.append(hours > 0
                ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
                : String(format: "%d:%02d", minutes, seconds))
        }
        return details.isEmpty ? nil : details.joined(separator: "  ·  ")
    }
}

@MainActor
@Observable
final class RecentProjectsLibrary {
    private(set) var projects: [RecentProjectEntry]
    private(set) var thumbnails: [String: Data] = [:]
    private let defaults: UserDefaults

    private let projectsKey = "Framewise.Library.recentProjects"
    private let folderKey = "Framewise.Library.defaultProjectFolder"
    private let folderBookmarkKey = "Framewise.Library.defaultProjectFolderBookmark"
    private let dismissedKey = "Framewise.Library.dismissedProjects"
    @ObservationIgnored private var activeDefaultFolderURL: URL?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = (try? JSONDecoder().decode([RecentProjectEntry].self, from: defaults.data(forKey: projectsKey) ?? Data())) ?? []
        projects = saved.sorted { $0.activityDate > $1.activityDate }
        restoreDefaultProjectFolderAccess()
    }

    var defaultProjectFolderURL: URL? {
        guard let path = defaults.string(forKey: folderKey), !path.isEmpty else { return nil }
        return activeDefaultFolderURL ?? URL(fileURLWithPath: path, isDirectory: true)
    }

    func setDefaultProjectFolder(_ url: URL) {
        let folderURL = url.standardizedFileURL
        defaults.set(folderURL.path, forKey: folderKey)
        if let bookmark = try? MediaFolderAccessBookmark(folderURL: folderURL),
           let data = try? JSONEncoder().encode(bookmark) {
            defaults.set(data, forKey: folderBookmarkKey)
            stopDefaultFolderAccess()
            if let restored = try? bookmark.resolve(), restored.url.startAccessingSecurityScopedResource() {
                activeDefaultFolderURL = restored.url
            }
        }
    }

    func record(_ url: URL, project: ProjectDocument? = nil) {
        let path = url.standardizedFileURL.path
        let name = project?.name ?? url.deletingPathExtension().lastPathComponent
        let fps = project?.frameRate.framesPerSecond
        let duration = project.map { Double($0.durationFrames) / $0.frameRate.framesPerSecond }
        var dismissed = Set(defaults.stringArray(forKey: dismissedKey) ?? [])
        dismissed.remove(path)
        defaults.set(Array(dismissed), forKey: dismissedKey)
        projects.removeAll { $0.path == path }
        projects.insert(RecentProjectEntry(
            path: path, name: name, lastOpened: .now, modifiedAt: project?.modifiedAt,
            sourceCount: project?.mediaAssets.count, clipCount: project?.clips.count,
            sequenceFrameRate: fps, durationSeconds: duration,
            projectBookmark: try? MediaFileAccessBookmark(fileURL: url)
        ), at: 0)
        projects = Array(projects.prefix(32))
        thumbnails[path] = nil
        persist()
    }

    func remove(_ entry: RecentProjectEntry) {
        projects.removeAll { $0.id == entry.id }
        thumbnails[entry.id] = nil
        var dismissed = Set(defaults.stringArray(forKey: dismissedKey) ?? [])
        dismissed.insert(entry.path)
        defaults.set(Array(dismissed), forKey: dismissedKey)
        persist()
    }

    func refresh() async {
        // Folder discovery is permitted only for a folder the user selected in
        // Framewise and for which a persistent bookmark was saved. A legacy
        // raw path is never probed on startup.
        let root = activeDefaultFolderURL
        let savedProjects = projects
        let dismissed = Set(defaults.stringArray(forKey: dismissedKey) ?? [])
        let discovered: [RecentProjectEntry] = await Task.detached(priority: .utility) {
            guard let root,
                  let urls = try? FileManager.default.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                  ) else { return [] }
            return urls
                .filter { $0.pathExtension.localizedCaseInsensitiveCompare("frameproj") == .orderedSame }
                .compactMap { url -> RecentProjectEntry? in
                    guard !dismissed.contains(url.standardizedFileURL.path),
                          let project = try? ProjectRepository.load(from: url) else { return nil }
                    return RecentProjectEntry(
                        path: url.standardizedFileURL.path, name: project.name,
                        lastOpened: nil, modifiedAt: project.modifiedAt,
                        sourceCount: project.mediaAssets.count, clipCount: project.clips.count,
                        sequenceFrameRate: project.frameRate.framesPerSecond,
                        durationSeconds: Double(project.durationFrames) / project.frameRate.framesPerSecond,
                        projectBookmark: try? MediaFileAccessBookmark(fileURL: url)
                    )
                }
        }.value

        var byPath: [String: RecentProjectEntry] = [:]
        for entry in savedProjects where !dismissed.contains(entry.path) {
            byPath[entry.path] = entry
        }
        for entry in discovered where byPath[entry.path] == nil {
            byPath[entry.path] = entry
        }
        projects = Array(byPath.values.sorted { $0.activityDate > $1.activityDate }.prefix(128))
        persist()
    }

    func cacheThumbnail(_ data: Data?, for entry: RecentProjectEntry) {
        guard let data else { return }
        thumbnails[entry.id] = data
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(projects) else { return }
        defaults.set(data, forKey: projectsKey)
    }

    private func restoreDefaultProjectFolderAccess() {
        guard let data = defaults.data(forKey: folderBookmarkKey),
              let bookmark = try? JSONDecoder().decode(MediaFolderAccessBookmark.self, from: data),
              let restored = try? bookmark.resolve(),
              restored.url.startAccessingSecurityScopedResource() else { return }
        activeDefaultFolderURL = restored.url
    }

    private func stopDefaultFolderAccess() {
        activeDefaultFolderURL?.stopAccessingSecurityScopedResource()
        activeDefaultFolderURL = nil
    }
}

enum ProjectThumbnailRenderer {
    static func render(for projectURL: URL) async -> Data? {
        // Recent-project grids must not open referenced media behind the
        // user's back. A thumbnail can be restored here only from a project
        // cache created after media access was explicitly granted.
        nil
    }
}
