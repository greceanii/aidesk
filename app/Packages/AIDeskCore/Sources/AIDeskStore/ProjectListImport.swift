import AIDeskCore
import Foundation
import GRDB

/// Moves the project list of phase 03 (`projects.json`, ADR-009) into the
/// database once (step 05.12).
///
/// The file is read with `JSONProjectStore` without changing it. Its projects
/// go into the `project` table in one transaction, with their IDs, names,
/// paths, groups, favorites, order and dates, together with a marker; only
/// then is the file renamed to `projects.imported-<UTC time>.json` next to
/// it (kept, never deleted). The marker makes the import happen once: a
/// later `projects.json` (written by an older build) is not read again. An
/// unreadable file is reported and left where it is, without a marker, so a
/// fixed file is imported at the next launch.
public enum ProjectListImport {
    public enum Outcome: Hashable, Sendable {
        /// No `projects.json`: nothing to do.
        case noFile
        /// Imported before (the marker); the file is not read.
        case alreadyImported
        /// The projects are in the database; the file was renamed to `keptAs`.
        case imported(count: Int, keptAs: String)
        /// The projects are in the database, but the file could not be
        /// renamed; the marker keeps it from being imported again.
        case importedNotRenamed(count: Int, reason: String)
        /// The file could not be read; it is left in place.
        case unreadable(reason: String)
        case failed(reason: String)

        /// What the sidebar shows; nil when there is nothing to report.
        public var message: String? {
            switch self {
            case .noFile, .alreadyImported, .imported:
                nil
            case .importedNotRenamed(let count, let reason):
                "\(count) projects were moved into the database, but projects.json could not be renamed (\(reason))."
            case .unreadable(let reason):
                "projects.json could not be read (\(reason)). It was left in place and nothing was imported."
            case .failed(let reason):
                "The project list could not be imported: \(reason). projects.json was left in place."
            }
        }
    }

    public static func run(into store: SQLiteSessionStore, file: URL, time: any TimeSource) async -> Outcome {
        do {
            if try await store.setting(SQLiteSessionStore.importKey) != nil { return .alreadyImported }
        } catch {
            return .failed(reason: String(describing: error))
        }
        let projects: [Project]
        do throws(JSONProjectStore.Problem) {
            guard let list = try JSONProjectStore.readList(at: file) else { return .noFile }
            projects = list
        } catch {
            switch error {
            case .unreadable(_, let reason), .readFailed(let reason), .writeFailed(let reason):
                return .unreadable(reason: reason)
            }
        }
        let now = time.now().wall
        let stamp = now.formatted(
            Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted, timeZone: .gmt))
        let keptAs = "projects.imported-\(stamp).json"
        let marker = Marker(importedAt: now, file: keptAs, count: projects.count)
        do {
            let value = String(decoding: try JSONEncoder().encode(marker), as: UTF8.self)
            try await store.pool.write { db in
                for project in projects { try ProjectRow(project).save(db) }
                try SettingRow(key: SQLiteSessionStore.importKey, value: value).save(db)
            }
        } catch {
            return .failed(reason: String(describing: error))
        }
        do {
            try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: keptAs))
        } catch {
            return .importedNotRenamed(count: projects.count, reason: error.localizedDescription)
        }
        return .imported(count: projects.count, keptAs: keptAs)
    }

    /// The marker saved with the imported projects.
    struct Marker: Codable {
        var importedAt: Date
        var file: String
        var count: Int
    }
}
