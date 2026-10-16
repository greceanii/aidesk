import Foundation

/// The project list in one JSON file (phase 03, a user decision ahead of the
/// SQLite store of phase 05, which imports this file: step 05.12).
///
/// The file, `AppPaths.projectList`, is UTF-8 JSON:
///
///     { "formatVersion": 1,
///       "projects": [ { "id": "<UUID>", "name": "AI Radar", "rootPath": "/Users/…/airadar",
///                       "group": "Clients", "isFavorite": true, "sortOrder": 0,
///                       "createdAt": "2026-10-14T08:00:00.000Z", "lastOpenedAt": null } ] }
///
/// Dates are UTC ISO 8601 with milliseconds. Only these fields are kept: no
/// sessions, history or environment.
///
/// Every change rewrites the whole file through a temporary file and a
/// rename, so a crash leaves the old list or the new one, never a mix. A file
/// that cannot be decoded is never overwritten: it is renamed to
/// `projects.unreadable-<UTC time>.json` next to it, reported once, and the
/// list starts empty. A file that cannot even be read (permissions) blocks
/// writes, so the list on disk stays as it is.
public actor JSONProjectStore: ProjectStore {
    public static let formatVersion = 1

    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        /// The file is not a project list this version understands; it was
        /// kept at `keptAt` and the list starts empty.
        case unreadable(keptAt: String, reason: String)
        /// The file exists but could not be read or set aside; nothing is written.
        case readFailed(reason: String)
        case writeFailed(reason: String)

        public var description: String {
            switch self {
            case .unreadable(let keptAt, let reason):
                "The saved project list could not be read (\(reason)). It was kept as \(keptAt); the list starts empty."
            case .readFailed(let reason):
                "The saved project list could not be read: \(reason). Changes are not saved."
            case .writeFailed(let reason):
                "The project list could not be saved: \(reason)."
            }
        }
    }

    private let file: URL
    private let time: any TimeSource
    /// The list as last read or written; nil until the file was read.
    private var current: [Project]?

    public init(file: URL, time: any TimeSource = SystemTimeSource()) {
        self.file = file
        self.time = time
    }

    public func projects() throws(Problem) -> [Project] {
        try loaded()
    }

    public func save(_ project: Project) throws(Problem) {
        var projects = try loaded()
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        } else {
            projects.append(project)
        }
        try write(Project.inListOrder(projects))
    }

    public func deleteProject(_ id: ProjectID) throws(Problem) {
        let projects = try loaded()
        guard projects.contains(where: { $0.id == id }) else { return }
        try write(projects.filter { $0.id != id })
    }

    // MARK: File

    private struct ListFile: Codable {
        var formatVersion: Int
        var projects: [Project]
    }

    private func loaded() throws(Problem) -> [Project] {
        if let current { return current }
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            current = []
            return []
        } catch {
            throw .readFailed(reason: error.localizedDescription)
        }
        do {
            let projects = try Self.decodeList(data)
            current = projects
            return projects
        } catch {
            let kept = try setAside(because: Self.reason(error))
            current = []
            throw .unreadable(keptAt: kept.lastPathComponent, reason: Self.reason(error))
        }
    }

    /// Reads the list without changing anything on disk: the import of
    /// phase 05 (step 05.12) leaves an unreadable file where it is. Nil when
    /// there is no file; `.unreadable` names the file itself.
    public static func readList(at file: URL) throws(Problem) -> [Project]? {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            throw .readFailed(reason: error.localizedDescription)
        }
        do {
            return try decodeList(data)
        } catch {
            throw .unreadable(keptAt: file.lastPathComponent, reason: reason(error))
        }
    }

    private static func decodeList(_ data: Data) throws -> [Project] {
        let list = try decoder.decode(ListFile.self, from: data)
        guard list.formatVersion == formatVersion else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "format version \(list.formatVersion)"))
        }
        // A hand-edited file may repeat an ID; the last record wins.
        let unique = Dictionary(list.projects.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        return Project.inListOrder(Array(unique.values))
    }

    /// Renames an unreadable file instead of deleting or overwriting it.
    private func setAside(because reason: String) throws(Problem) -> URL {
        let stamp = time.now().wall.formatted(
            Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted, timeZone: .gmt))
        let kept = file.deletingLastPathComponent().appending(path: "projects.unreadable-\(stamp).json")
        do {
            try FileManager.default.moveItem(at: file, to: kept)
        } catch {
            throw .readFailed(reason: "\(reason); it could not be set aside: \(error.localizedDescription)")
        }
        return kept
    }

    private func write(_ projects: [Project]) throws(Problem) {
        do {
            let data = try Self.encoder.encode(ListFile(formatVersion: Self.formatVersion, projects: projects))
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // A temporary file in the same directory, then a rename.
            try data.write(to: file, options: .atomic)
        } catch {
            throw .writeFailed(reason: error.localizedDescription)
        }
        current = projects
    }

    private static func reason(_ error: any Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let context): context.debugDescription
        case DecodingError.keyNotFound(let key, _): "missing \(key.stringValue)"
        case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
            "unexpected value at \(context.codingPath.map(\.stringValue).joined(separator: "."))"
        default: error.localizedDescription
        }
    }

    // MARK: Coding

    private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .gmt)

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(dateFormat))
        }
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            // Milliseconds as written; a hand-edited date may have none.
            if let date = (try? dateFormat.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not an ISO 8601 date: \(text)")
        }
        return decoder
    }
}
