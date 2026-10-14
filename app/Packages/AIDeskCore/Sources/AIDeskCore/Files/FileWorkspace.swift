import Foundation

/// One entry of a directory listing.
public struct FileEntry: Hashable, Sendable {
    public let name: String
    public let path: String
    public let isDirectory: Bool
    public let isSymbolicLink: Bool

    public init(name: String, path: String, isDirectory: Bool, isSymbolicLink: Bool) {
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.isSymbolicLink = isSymbolicLink
    }
}

/// The version of a file as last read; a save checks it to detect an
/// external change instead of overwriting it.
public struct FileVersion: Hashable, Sendable {
    public let modificationDate: Date
    public let size: Int64

    public init(modificationDate: Date, size: Int64) {
        self.modificationDate = modificationDate
        self.size = size
    }
}

public enum FileWorkspaceProblem: Error, Hashable, Sendable {
    /// The file changed on disk since it was read; nothing was written.
    case changedOnDisk(current: FileVersion?)
    case outsideWorkspace(path: String)
}

/// The files of one workspace: a lazy tree, reading and atomic saving
/// (phase 06). It does not index whole projects in the background.
public protocol FileWorkspace: Sendable {
    var workspace: WorkspaceID { get }

    func entries(in directory: String) async throws -> [FileEntry]

    func read(_ path: String) async throws -> (data: Data, version: FileVersion)

    /// Replaces the file atomically if it is still at `expected`.
    func write(_ data: Data, to path: String, expected: FileVersion?) async throws -> FileVersion
}
