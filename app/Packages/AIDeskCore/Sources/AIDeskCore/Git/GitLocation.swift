import Foundation

/// Where a folder is in Git (07.1): the work tree it belongs to, that work
/// tree's own Git directory and the repository's common directory.
///
/// The repository's first work tree has its Git directory in `.git/`; a
/// linked worktree (`git worktree add`) has a `.git` file that names its
/// own directory under `<common>/worktrees/<name>`. The common directory is
/// the same for every work tree of one repository, so it tells whether two
/// folders are worktrees of the same repository.
public struct GitLocation: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        /// The repository's first work tree (`.git` is a folder).
        case mainWorkTree
        /// A linked worktree (`.git` is a file pointing into the common directory).
        case linkedWorktree
    }

    public let kind: Kind
    /// The work tree's root folder; status and diff paths are relative to it.
    public let topLevel: String
    /// This work tree's own Git directory: its `HEAD` and its `index`.
    public let gitDirectory: String
    /// The repository's directory shared by all its work trees (refs, objects).
    public let commonDirectory: String

    public init(kind: Kind, topLevel: String, gitDirectory: String, commonDirectory: String) {
        self.kind = kind
        self.topLevel = topLevel
        self.gitDirectory = gitDirectory
        self.commonDirectory = commonDirectory
    }

    /// The name Git gave a linked worktree (its folder under `worktrees/`).
    public var worktreeName: String? {
        kind == .linkedWorktree ? (gitDirectory as NSString).lastPathComponent : nil
    }

    /// Whether `other` is a work tree of the same repository.
    public func sameRepository(as other: GitLocation) -> Bool {
        GitPaths.same(commonDirectory, other.commonDirectory)
    }

    /// What `HEAD` names, read from this work tree's `HEAD` file: no process,
    /// so the top bar can follow a branch switch cheaply. Nil when the file
    /// cannot be read or the repository keeps its refs elsewhere (reftable).
    public func readHead() -> GitHead? {
        let path = LocalFileWorkspace.join(gitDirectory, "HEAD")
        guard let data = FileManager.default.contents(atPath: path), data.count < 4096 else { return nil }
        return GitHead(headFile: String(decoding: data, as: UTF8.self))
    }

    /// The location from `git rev-parse --path-format=absolute --git-dir
    /// --git-common-dir --show-toplevel`, one path per line.
    static func parse(revParse output: String) -> GitLocation? {
        let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.count >= 3, !lines[0].isEmpty, !lines[1].isEmpty, !lines[2].isEmpty else { return nil }
        let gitDirectory = GitPaths.canonical(lines[0])
        let commonDirectory = GitPaths.canonical(lines[1])
        let topLevel = GitPaths.canonical(lines[2])
        let kind: Kind = GitPaths.same(gitDirectory, commonDirectory) ? .mainWorkTree : .linkedWorktree
        return GitLocation(
            kind: kind, topLevel: topLevel, gitDirectory: gitDirectory, commonDirectory: commonDirectory)
    }
}

/// What a work tree has checked out.
public enum GitHead: Hashable, Sendable {
    /// A branch, possibly without a commit yet (a new repository).
    case branch(String)
    /// A commit, not a branch (`git checkout <commit>`): its short hash.
    case detached(String)

    /// "ref: refs/heads/main" or a full commit hash.
    init?(headFile text: String) {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasPrefix("ref: ") {
            let reference = String(line.dropFirst(5))
            // A reftable repository keeps a stub HEAD; the real one is unknown here.
            guard reference != "refs/heads/.invalid" else { return nil }
            self = .branch(reference.hasPrefix("refs/heads/") ? String(reference.dropFirst(11)) : reference)
        } else if line.count >= 7, line.allSatisfy(\.isHexDigit) {
            self = .detached(String(line.prefix(7)))
        } else {
            return nil
        }
    }

    /// "main", or "detached at 1a2b3c4".
    public var title: String {
        switch self {
        case .branch(let name): name
        case .detached(let commit): "detached at \(commit)"
        }
    }

    public var branchName: String? {
        if case .branch(let name) = self { return name }
        return nil
    }
}

/// What a folder's `.git` entry is, read from the file system only (07.1).
public enum GitDotEntry: Hashable, Sendable {
    /// `.git` is a folder: the repository's first work tree.
    case directory(String)
    /// `.git` is a file with `gitdir: <path>`: a linked worktree or a submodule.
    case file(gitdir: String)

    /// The nearest `.git` at or above `folder`, or nil when there is none:
    /// such a folder is not in a repository and needs no Git process.
    public static func nearest(from folder: String) -> (folder: String, entry: GitDotEntry)? {
        var current = folder.count > 1 && folder.hasSuffix("/") ? String(folder.dropLast()) : folder
        while true {
            let candidate = LocalFileWorkspace.join(current, ".git")
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: candidate, isDirectory: &isDirectory) {
                if isDirectory.boolValue { return (current, .directory(candidate)) }
                if let entry = file(at: candidate) { return (current, entry) }
            }
            let parent = (current as NSString).deletingLastPathComponent
            if parent == current || parent.isEmpty { return nil }
            current = parent
        }
    }

    /// The `gitdir:` line of a `.git` file, relative paths resolved.
    static func file(at path: String) -> GitDotEntry? {
        guard let data = FileManager.default.contents(atPath: path), data.count < 4096 else { return nil }
        let line = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.hasPrefix("gitdir:") else { return nil }
        var target = line.dropFirst(7).trimmingCharacters(in: .whitespaces)
        if !target.hasPrefix("/") {
            target = LocalFileWorkspace.join((path as NSString).deletingLastPathComponent, target)
        }
        return .file(gitdir: (target as NSString).standardizingPath)
    }
}

/// Paths as Git and the file system print them.
public enum GitPaths {
    /// The real path when it exists (`/tmp` → `/private/tmp`), in Unicode
    /// composed form: Git on macOS prints composed names
    /// (`core.precomposeunicode`), while a folder may have been made with a
    /// decomposed name.
    public static func canonical(_ path: String) -> String {
        (LocalFileWorkspace.canonicalPath(path) ?? (path as NSString).standardizingPath)
            .precomposedStringWithCanonicalMapping
    }

    public static func same(_ lhs: String, _ rhs: String) -> Bool {
        lhs.precomposedStringWithCanonicalMapping == rhs.precomposedStringWithCanonicalMapping
    }

    /// Whether `path` is `folder` or inside it.
    public static func contains(_ folder: String, _ path: String) -> Bool {
        let folder = folder.precomposedStringWithCanonicalMapping
        let path = path.precomposedStringWithCanonicalMapping
        return path == folder || path.hasPrefix(folder.hasSuffix("/") ? folder : folder + "/")
    }
}

/// What the file system says about a folder's repository, with no Git
/// process (phase 20, F25): the common directory Git keeps every work
/// tree's records in, and whether it records a linked worktree. A folder in
/// no repository has none. Only `.git`, its `gitdir:` and `commondir` lines
/// and the `worktrees` folder's names are read.
public struct GitRecords: Hashable, Sendable {
    public let commonDirectory: String
    /// `worktrees/` in the common directory holds an entry: Git lists more
    /// than the main work tree.
    public let hasLinkedWorktrees: Bool

    public init(commonDirectory: String, hasLinkedWorktrees: Bool) {
        self.commonDirectory = commonDirectory
        self.hasLinkedWorktrees = hasLinkedWorktrees
    }

    public static func look(from folder: String) -> GitRecords? {
        guard let (_, entry) = GitDotEntry.nearest(from: folder) else { return nil }
        let common: String
        switch entry {
        case .directory(let path):
            common = path
        case .file(let gitdir):
            // A linked worktree's own Git directory names the common one
            // (relative to itself); a submodule's has none and is its own.
            let line = (try? String(contentsOfFile: LocalFileWorkspace.join(gitdir, "commondir"), encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let line, !line.isEmpty {
                common = line.hasPrefix("/") ? line : LocalFileWorkspace.join(gitdir, line)
            } else {
                common = gitdir
            }
        }
        let canonical = GitPaths.canonical(common)
        let names =
            (try? FileManager.default.contentsOfDirectory(atPath: LocalFileWorkspace.join(canonical, "worktrees")))
        return GitRecords(commonDirectory: canonical, hasLinkedWorktrees: !(names ?? []).isEmpty)
    }
}
