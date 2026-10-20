/// What an open document is bound to (06.4): the workspace it was opened in
/// and the canonical path of its file.
///
/// The same relative path in the shared folder and in a worktree is two
/// documents, and a buffer keeps its key when the window shows another
/// session or project, so it is never saved into another environment's file
/// (`DATA-MODEL.md`, "Contracts").
public struct DocumentKey: Hashable, Sendable, CustomStringConvertible {
    public let workspace: WorkspaceID
    public let canonicalPath: String

    public init(workspace: WorkspaceID, canonicalPath: String) {
        self.workspace = workspace
        self.canonicalPath = canonicalPath
    }

    public var description: String { "\(workspace):\(canonicalPath)" }
}

/// How much of a file the viewer reads (06.7).
public enum FileOpenPolicy {
    /// Files up to this size open whole and can be edited.
    public static let fullTextLimit = 10 * 1024 * 1024
    /// Of a larger file, this much is shown, read-only, with an explanation.
    public static let previewLimit = 1024 * 1024
}
