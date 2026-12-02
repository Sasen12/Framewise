import Foundation

public enum ProjectRepositoryError: Error {
    case unsupportedSchema(Int)
}

public enum ProjectRepository {
    public static func load(from url: URL) throws -> ProjectDocument {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var project = try decoder.decode(ProjectDocument.self, from: data)
        switch project.schemaVersion {
        case 1:
            migrateVersionOne(&project)
            fallthrough
        case 2:
            migrateVersionTwo(&project)
        case ProjectDocument.currentSchemaVersion:
            break
        default:
            throw ProjectRepositoryError.unsupportedSchema(project.schemaVersion)
        }
        try EditEngine.validate(project)
        return project
    }

    public static func save(_ project: ProjectDocument, to url: URL) throws {
        try EditEngine.validate(project)
        var updated = project
        updated.modifiedAt = Date()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(updated)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    private static func migrateVersionOne(_ project: inout ProjectDocument) {
        project.schemaVersion = 2
    }

    private static func migrateVersionTwo(_ project: inout ProjectDocument) {
        if var style = project.captionStyle,
           style.background.red == 0,
           style.background.green == 0,
           style.background.blue == 0,
           // Versions 1 and 2 used this full-frame black plate as the default caption style.
           abs(style.background.alpha - 0.72) < 0.001 {
            style.background = CaptionStyle().background
            project.captionStyle = style
        }
        project.schemaVersion = ProjectDocument.currentSchemaVersion
    }
}
