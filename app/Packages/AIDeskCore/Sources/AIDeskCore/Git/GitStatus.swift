import Foundation

/// A change of one path, as `git status --porcelain=v2` reports it (07.6).
///
/// One path can be both staged and changed again in the work tree: it then
/// has a `staged` and an `unstaged` kind and shows in both groups.
public struct GitChange: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case added, modified, deleted, renamed, copied, typeChanged, untracked, conflicted
    }

    /// Relative to the work tree's root, as Git prints it (composed Unicode).
    public let path: String
    /// The old path of a staged rename or copy.
    public let originalPath: String?
    public let staged: Kind?
    public let unstaged: Kind?
    /// The object of the path in `HEAD` and in the index (nil when it has
    /// none), to tell the size of a diff before asking for it. A conflict's
    /// `indexObject` is our side (stage 2): nil when our side deleted the file.
    public let headObject: String?
    public let indexObject: String?
    /// The path is a submodule (a commit, not a file).
    public let isSubmodule: Bool

    public init(
        path: String, originalPath: String? = nil, staged: Kind?, unstaged: Kind?, headObject: String? = nil,
        indexObject: String? = nil, isSubmodule: Bool = false
    ) {
        self.path = path
        self.originalPath = originalPath
        self.staged = staged
        self.unstaged = unstaged
        self.headObject = headObject
        self.indexObject = indexObject
        self.isSubmodule = isSubmodule
    }

    public var fileName: String { (path as NSString).lastPathComponent }
    public var isConflicted: Bool { staged == .conflicted }
    public var isUntracked: Bool { unstaged == .untracked }
}

/// Which of a change's states a diff shows.
public enum GitChangeGroup: String, Hashable, Sendable, CaseIterable {
    /// Unmerged paths: the conflict as the work tree has it.
    case conflicts
    /// The index against `HEAD` (`git diff --cached`).
    case staged
    /// The work tree against the index (`git diff`).
    case unstaged
    /// Files Git does not track yet: the whole file is new.
    case untracked

    public var title: String {
        switch self {
        case .conflicts: "Conflicts"
        case .staged: "Staged"
        case .unstaged: "Changes"
        case .untracked: "Untracked"
        }
    }
}

/// The work tree's state: its branch and its changes (07.2, 07.6).
public struct GitStatus: Hashable, Sendable {
    /// The checked-out branch or commit; `isUnborn` when it has no commit yet.
    public let head: GitHead
    public let isUnborn: Bool
    public let upstream: String?
    public let ahead: Int
    public let behind: Int
    public let changes: [GitChange]
    /// Changes left out above the limit (a work tree with thousands of new files).
    public let omittedChanges: Int

    public init(
        head: GitHead, isUnborn: Bool = false, upstream: String? = nil, ahead: Int = 0, behind: Int = 0,
        changes: [GitChange], omittedChanges: Int = 0
    ) {
        self.head = head
        self.isUnborn = isUnborn
        self.upstream = upstream
        self.ahead = ahead
        self.behind = behind
        self.changes = changes
        self.omittedChanges = omittedChanges
    }

    /// The changes of a group, in Git's order (by path).
    public func changes(in group: GitChangeGroup) -> [GitChange] {
        switch group {
        case .conflicts: changes.filter(\.isConflicted)
        case .staged: changes.filter { $0.staged != nil && !$0.isConflicted }
        case .unstaged: changes.filter { $0.unstaged != nil && !$0.isUntracked && !$0.isConflicted }
        case .untracked: changes.filter(\.isUntracked)
        }
    }

    /// The kind a group shows for a change.
    public static func kind(of change: GitChange, in group: GitChangeGroup) -> GitChange.Kind? {
        switch group {
        case .conflicts: change.isConflicted ? .conflicted : nil
        case .staged: change.staged
        case .unstaged, .untracked: change.unstaged
        }
    }

    public var isClean: Bool { changes.isEmpty && omittedChanges == 0 }

    /// Parses `git status --porcelain=v2 -z --branch --untracked-files=all`.
    /// Records end with NUL; a rename's record is followed by its old path.
    /// Paths are never unquoted: with `-z` Git prints them as they are.
    public static func parse(porcelainV2 output: String, limit: Int = .max) -> GitStatus {
        var oid: String?
        var branch: String?
        var upstream: String?
        var ahead = 0
        var behind = 0
        var changes: [GitChange] = []
        var omitted = 0
        var tokens = output.split(separator: "\0", omittingEmptySubsequences: true)[...]
        func add(_ change: GitChange) {
            if changes.count < limit { changes.append(change) } else { omitted += 1 }
        }
        while let token = tokens.popFirst() {
            if token.hasPrefix("# ") {
                let parts = token.dropFirst(2).split(separator: " ", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { continue }
                switch parts[0] {
                case "branch.oid": oid = parts[1]
                case "branch.head": branch = parts[1]
                case "branch.upstream": upstream = parts[1]
                case "branch.ab":
                    for value in parts[1].split(separator: " ") {
                        if value.hasPrefix("+") { ahead = Int(value.dropFirst()) ?? 0 }
                        if value.hasPrefix("-") { behind = Int(value.dropFirst()) ?? 0 }
                    }
                default: break
                }
            } else if token.hasPrefix("1 ") {
                // 1 XY sub mH mI mW hH hI path
                let fields = token.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: false)
                guard fields.count == 9 else { continue }
                add(ordinary(code: fields[1], sub: fields[2], head: fields[6], index: fields[7], path: fields[8]))
            } else if token.hasPrefix("2 ") {
                // 2 XY sub mH mI mW hH hI Xscore path, then the old path
                let fields = token.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: false)
                let original = tokens.popFirst().map(String.init)
                guard fields.count == 10 else { continue }
                var change = ordinary(
                    code: fields[1], sub: fields[2], head: fields[6], index: fields[7], path: fields[9])
                change = GitChange(
                    path: change.path, originalPath: original, staged: change.staged, unstaged: change.unstaged,
                    headObject: change.headObject, indexObject: change.indexObject, isSubmodule: change.isSubmodule)
                add(change)
            } else if token.hasPrefix("u ") {
                // u XY sub m1 m2 m3 mW h1 h2 h3 path
                let fields = token.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: false)
                guard fields.count == 11 else { continue }
                add(
                    GitChange(
                        path: String(fields[10]), staged: .conflicted, unstaged: .conflicted,
                        indexObject: object(fields[8]), isSubmodule: fields[2].hasPrefix("S")))
            } else if token.hasPrefix("? ") {
                add(GitChange(path: String(token.dropFirst(2)), staged: nil, unstaged: .untracked))
            }
            // "! path" (ignored) is never asked for.
        }
        let isUnborn = oid == "(initial)"
        let head: GitHead
        if let branch, branch != "(detached)" {
            head = .branch(branch)
        } else {
            head = .detached(String((oid ?? "").prefix(7)))
        }
        return GitStatus(
            head: head, isUnborn: isUnborn, upstream: upstream, ahead: ahead, behind: behind, changes: changes,
            omittedChanges: omitted)
    }

    private static func ordinary(
        code: Substring, sub: Substring, head: Substring, index: Substring, path: Substring
    ) -> GitChange {
        let characters = Array(code)
        return GitChange(
            path: String(path), staged: kind(characters.first), unstaged: kind(characters.last),
            headObject: object(head), indexObject: object(index), isSubmodule: sub.hasPrefix("S"))
    }

    private static func kind(_ code: Character?) -> GitChange.Kind? {
        switch code {
        case "M": .modified
        case "T": .typeChanged
        case "A": .added
        case "D": .deleted
        case "R": .renamed
        case "C": .copied
        case "U": .conflicted
        default: nil
        }
    }

    /// A hash of zeros means "no object".
    private static func object(_ hash: Substring) -> String? {
        hash.allSatisfy { $0 == "0" } ? nil : String(hash)
    }
}

/// A work tree of a repository, as `git worktree list --porcelain -z` lists it.
public struct GitWorktree: Hashable, Sendable {
    public let path: String
    public let head: String?
    /// The short branch name; nil when detached.
    public let branch: String?
    public let isDetached: Bool
    public let isBare: Bool
    public let lockReason: String?
    public let isLocked: Bool
    /// Git says the folder is gone (`prunable`): only `git worktree prune`
    /// would remove its record. AIDesk never runs it.
    public let isPrunable: Bool
    /// The first entry: the repository's main work tree.
    public let isMain: Bool

    public init(
        path: String, head: String? = nil, branch: String? = nil, isDetached: Bool = false, isBare: Bool = false,
        isLocked: Bool = false, lockReason: String? = nil, isPrunable: Bool = false, isMain: Bool = false
    ) {
        self.path = path
        self.head = head
        self.branch = branch
        self.isDetached = isDetached
        self.isBare = isBare
        self.isLocked = isLocked
        self.lockReason = lockReason
        self.isPrunable = isPrunable
        self.isMain = isMain
    }

    /// Attributes end with NUL; an empty attribute ends a record.
    public static func parse(porcelainZ output: String) -> [GitWorktree] {
        var result: [GitWorktree] = []
        var fields: [String: String] = [:]
        var flags: Set<String> = []
        func flush() {
            guard let path = fields["worktree"] else { return }
            let reference = fields["branch"]
            let branch = reference.map { $0.hasPrefix("refs/heads/") ? String($0.dropFirst(11)) : $0 }
            result.append(
                GitWorktree(
                    path: GitPaths.canonical(path), head: fields["HEAD"], branch: branch,
                    isDetached: flags.contains("detached"), isBare: flags.contains("bare"),
                    isLocked: flags.contains("locked"), lockReason: fields["locked"],
                    isPrunable: flags.contains("prunable"), isMain: result.isEmpty))
            fields = [:]
            flags = []
        }
        for attribute in output.split(separator: "\0", omittingEmptySubsequences: false) {
            if attribute.isEmpty {
                flush()
                continue
            }
            let parts = attribute.split(separator: " ", maxSplits: 1).map(String.init)
            flags.insert(parts[0])
            if parts.count == 2 { fields[parts[0]] = parts[1] }
        }
        flush()
        return result
    }
}
