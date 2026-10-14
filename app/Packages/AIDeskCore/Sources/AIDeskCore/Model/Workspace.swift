import Foundation

/// Where a session works: the project's shared folder or a Git worktree.
///
/// The shared folder and each worktree are different workspaces, so an open
/// file or a diff always names exactly one of them (R09).
public struct Workspace: Identifiable, Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable {
        case shared
        case worktree
    }

    public enum Availability: String, Hashable, Sendable, Codable {
        case available
        /// The directory is gone or not accessible; nothing is recreated automatically.
        case unavailable
    }

    public let id: WorkspaceID
    public let projectID: ProjectID
    public var kind: Kind
    public var workingDirectory: String
    public var gitCommonDirectory: String?
    public var worktreeBranch: String?
    public var availability: Availability

    public init(
        id: WorkspaceID, projectID: ProjectID, kind: Kind, workingDirectory: String,
        gitCommonDirectory: String? = nil, worktreeBranch: String? = nil, availability: Availability = .available
    ) {
        self.id = id
        self.projectID = projectID
        self.kind = kind
        self.workingDirectory = workingDirectory
        self.gitCommonDirectory = gitCommonDirectory
        self.worktreeBranch = worktreeBranch
        self.availability = availability
    }
}
