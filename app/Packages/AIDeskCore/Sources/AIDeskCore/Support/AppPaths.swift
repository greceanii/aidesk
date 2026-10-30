import Foundation

/// Where the app keeps its data (`ARCHITECTURE.md`, "Data files").
///
/// Everything is derived from two injected roots, so tests use a temporary
/// directory and never touch the user's data. History lives under `root`,
/// never in `caches`: the system may purge caches.
public struct AppPaths: Hashable, Sendable {
    /// Application Support/<bundle identifier> for the real app.
    public let root: URL
    /// Data that can be rebuilt at any time.
    public let caches: URL

    public init(root: URL, caches: URL) {
        self.root = root
        self.caches = caches
    }

    /// The real locations for this user. Nothing is created here.
    public static func standard(fileManager: FileManager = .default, bundleIdentifier: String) throws -> AppPaths {
        let support = try fileManager.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let caches = try fileManager.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        return AppPaths(
            root: support.appending(path: bundleIdentifier, directoryHint: .isDirectory),
            caches: caches.appending(path: bundleIdentifier, directoryHint: .isDirectory))
    }

    /// The project list of phase 03 (`JSONProjectStore`); phase 05 imports it into `metadataDatabase`.
    public var projectList: URL { root.appending(path: "projects.json", directoryHint: .notDirectory) }
    public var metadataDatabase: URL { root.appending(path: "metadata.sqlite", directoryHint: .notDirectory) }
    public var transcripts: URL { root.appending(path: "transcripts", directoryHint: .isDirectory) }
    public var checkpoints: URL { root.appending(path: "checkpoints", directoryHint: .isDirectory) }
    public var diagnostics: URL { root.appending(path: "diagnostics", directoryHint: .isDirectory) }
    /// The editor's unwritten text (phase 10, ADR-013): one file per document.
    public var drafts: URL { root.appending(path: "drafts", directoryHint: .isDirectory) }

    /// Makes `transcripts/` (0700) when it is missing and excludes it from
    /// Time Machine (phase 11, the user's decision of 2026-10-27): the
    /// recordings are large, change all day and can hold secrets a program
    /// printed. The exclusion is the folder's own attribute
    /// (`NSURLIsExcludedFromBackupKey`, which travels with the folder), never
    /// `tmutil` or a system setting; the database, the drafts and the rest of
    /// `root` stay in the backup. Setting it again is harmless.
    public func excludeTranscriptsFromBackup(fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(
            at: transcripts, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var folder = transcripts
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }

    /// The terminal recording of one run: `transcripts/<SessionID>/<RunID>/`.
    public func transcriptDirectory(for run: RunIdentity) -> URL {
        transcripts
            .appending(path: run.session.description, directoryHint: .isDirectory)
            .appending(path: run.run.description, directoryHint: .isDirectory)
    }
}
