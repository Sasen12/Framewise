import Foundation

public enum ProjectRepositoryError: Error {
    case unsupportedSchema(Int)
}

public enum ProjectRepository {
    public static func load(from url: URL) throws -> ProjectDocument {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let project = try decoder.decode(ProjectDocument.self, from: data)
        guard project.schemaVersion == ProjectDocument.currentSchemaVersion else {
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
}
