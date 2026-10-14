/// A change of one path, as `git status` reports it.
public struct GitChange: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case added, modified, deleted, renamed, copied, typeChanged, untracked, conflicted
    }

    public let path: String
    /// The old path of a rename or copy.
    public let originalPath: String?
    public let staged: Kind?
    public let unstaged: Kind?

    public init(path: String, originalPath: String?, staged: Kind?, unstaged: Kind?) {
        self.path = path
        self.originalPath = originalPath
        self.staged = staged
        self.unstaged = unstaged
    }
}

public struct GitStatus: Hashable, Sendable {
    public let branch: String?
    public let changes: [GitChange]

    public init(branch: String?, changes: [GitChange]) {
        self.branch = branch
        self.changes = changes
    }
}

public struct GitWorktree: Hashable, Sendable {
    public let path: String
    public let branch: String?
    public let head: String?

    public init(path: String, branch: String?, head: String?) {
        self.path = path
        self.branch = branch
        self.head = head
    }
}

/// Git for one workspace, run as a subprocess with separate arguments
/// (phase 07). It never force-removes, resets or cleans user work.
public protocol GitService: Sendable {
    func status(of workspace: Workspace) async throws -> GitStatus

    /// The unified diff of `path`, or of the whole workspace when nil.
    func diff(of path: String?, in workspace: Workspace, staged: Bool) async throws -> String

    func worktrees(of workspace: Workspace) async throws -> [GitWorktree]
}
