import Foundation

/// One entry of a directory listing (06.1).
///
/// `path` is where the entry is listed, under the workspace's root, as the
/// tree shows it; a symbolic link keeps its own path and says where it points
/// in `target`. A document opened from it is bound to the canonical path
/// instead (`DocumentKey`).
public struct FileEntry: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable {
        case file
        /// A directory, or a symbolic link to one.
        case directory
        /// A socket, a pipe, a device or a link whose target is gone.
        case other
    }

    public let name: String
    public let path: String
    public let kind: Kind
    public let isSymbolicLink: Bool
    /// The canonical path a symbolic link points to; nil when it is broken.
    public let target: String?
    /// A folder that tools generate (`GeneratedFolders`): shown, but left out
    /// of the search and never loaded in bulk (`UX.md`, "Files").
    public let isGenerated: Bool

    public var id: String { path }
    public var isDirectory: Bool { kind == .directory }

    public init(name: String, path: String, kind: Kind, isSymbolicLink: Bool, target: String?, isGenerated: Bool) {
        self.name = name
        self.path = path
        self.kind = kind
        self.isSymbolicLink = isSymbolicLink
        self.target = target
        self.isGenerated = isGenerated
    }
}

/// The version of a file as last read (06.4). A save compares it with the
/// file on disk to detect an external change instead of overwriting it; an
/// atomic replacement by another program changes the inode even when the
/// size and the date stay.
public struct FileVersion: Hashable, Sendable {
    public let size: Int64
    public let modificationDate: Date
    public let inode: UInt64
    public let device: Int64

    public init(size: Int64, modificationDate: Date, inode: UInt64, device: Int64) {
        self.size = size
        self.modificationDate = modificationDate
        self.inode = inode
        self.device = device
    }
}

/// What a read returned (06.7): at most the limit's bytes, the version and
/// the digest of what was read.
public struct FileSnapshot: Sendable {
    public let data: Data
    public let version: FileVersion
    public let digest: ContentDigest

    public init(data: Data, version: FileVersion, digest: ContentDigest) {
        self.data = data
        self.version = version
        self.digest = digest
    }

    /// The file is larger than what was read.
    public var isTruncated: Bool { Int64(data.count) < version.size }
}

/// Why a file operation did nothing (06.10). Every case leaves the file on
/// disk as it was.
public enum FileProblem: Error, Hashable, Sendable, CustomStringConvertible {
    case missing(path: String)
    case denied(path: String)
    case notAFile(path: String)
    case notADirectory(path: String)
    /// The file changed on disk since it was read; nothing was written.
    case changedOnDisk(current: FileVersion?)
    /// The text has characters the file's encoding cannot hold.
    case unencodable(encoding: String)
    case failed(path: String, reason: String)

    public var description: String {
        switch self {
        case .missing(let path): "\((path as NSString).lastPathComponent) does not exist."
        case .denied(let path): "No permission to access \((path as NSString).lastPathComponent)."
        case .notAFile(let path): "\((path as NSString).lastPathComponent) is not a regular file."
        case .notADirectory(let path): "\((path as NSString).lastPathComponent) is not a folder."
        case .changedOnDisk: "The file changed on disk since it was opened."
        case .unencodable(let encoding): "The text has characters that \(encoding) cannot store."
        case .failed(let path, let reason): "\((path as NSString).lastPathComponent): \(reason)."
        }
    }

    /// The problem of a failed system call on `path`.
    static func from(errno code: Int32, path: String) -> FileProblem {
        switch code {
        case ENOENT: .missing(path: path)
        case EACCES, EPERM: .denied(path: path)
        case ENOTDIR: .notADirectory(path: path)
        case EISDIR: .notAFile(path: path)
        default: .failed(path: path, reason: String(cString: strerror(code)))
        }
    }
}

/// The files of one workspace: a lazy listing, reading and atomic saving
/// (phase 06). It never indexes whole projects in the background; the
/// search walks one workspace when the user searches (`FileSearchIndex`).
///
/// The calls block on the file system: callers run them off the main
/// thread (06.7).
public protocol FileWorkspace: Sendable {
    var workspace: WorkspaceID { get }
    /// The canonical path of the workspace's folder.
    var root: String { get }

    /// The entries of one directory, directories first, in Finder order.
    func entries(in directory: String) throws(FileProblem) -> [FileEntry]

    /// Reads at most `limit` bytes of a regular file.
    func read(_ path: String, limit: Int) throws(FileProblem) -> FileSnapshot

    /// The file's version on disk now; nil when it does not exist.
    func version(of path: String) throws(FileProblem) -> FileVersion?

    /// Replaces the file atomically if it is still the one that was read:
    /// at `expected`, or with the same content (`digest`). Nil `expected`
    /// creates a file that must not exist yet.
    func write(_ data: Data, to path: String, expected: FileVersion?, digest: ContentDigest?)
        throws(FileProblem) -> FileVersion
}
