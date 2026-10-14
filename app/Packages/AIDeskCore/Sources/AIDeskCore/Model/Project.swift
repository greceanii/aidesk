import Foundation

/// A project the user works on: a directory with its sessions.
///
/// Deleting a project record never deletes the project's files or worktrees
/// (`DATA-MODEL.md`, "Deletion and quotas").
public struct Project: Identifiable, Hashable, Sendable, Codable {
    public let id: ProjectID
    public var name: String
    public var rootPath: String
    public var group: String?
    public var isFavorite: Bool
    public var sortOrder: Int
    public let createdAt: Date
    public var lastOpenedAt: Date?

    public init(
        id: ProjectID, name: String, rootPath: String, group: String? = nil, isFavorite: Bool = false,
        sortOrder: Int = 0, createdAt: Date, lastOpenedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.rootPath = rootPath
        self.group = group
        self.isFavorite = isFavorite
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.lastOpenedAt = lastOpenedAt
    }
}
