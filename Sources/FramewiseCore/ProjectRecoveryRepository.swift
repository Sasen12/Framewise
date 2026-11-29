import Foundation

public enum ProjectRecoveryRepository {
    public static func defaultURL(fileManager: FileManager = .default) throws -> URL {
        guard let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw CocoaError(.fileNoSuchFile)
        }
        let appDirectory = applicationSupport.appending(path: "Framewise", directoryHint: .isDirectory)
        let bundleIdentifier = Bundle.main.bundleIdentifier
        let recoveryDirectory: URL
        if let bundleIdentifier, bundleIdentifier != "com.framewise.editor" {
            // Verification builds and branded variants must not read or overwrite
            // the production app's one active recovery checkpoint.
            recoveryDirectory = appDirectory
                .appending(path: "Profiles", directoryHint: .isDirectory)
                .appending(path: bundleIdentifier, directoryHint: .isDirectory)
        } else {
            recoveryDirectory = appDirectory
        }
        return recoveryDirectory.appending(path: "Recovery.frameproj")
    }

    public static func save(_ project: ProjectDocument, to url: URL? = nil) throws {
        let destination = try url ?? defaultURL()
        try ProjectRepository.save(project, to: destination)
    }

    public static func load(from url: URL? = nil) throws -> ProjectDocument? {
        let source = try url ?? defaultURL()
        guard FileManager.default.fileExists(atPath: source.path) else { return nil }
        return try ProjectRepository.load(from: source)
    }

    public static func discard(from url: URL? = nil) throws {
        let source = try url ?? defaultURL()
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        try FileManager.default.removeItem(at: source)
    }
}
