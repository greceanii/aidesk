import Foundation

/// What the file tree's menu does to the files themselves (phase 11, the
/// user's list before the beta day): New File…, New Folder…, Rename… and
/// Delete…. Nothing here touches Git; a deleted item goes to the Trash.
public enum FileOperations {
    /// Why a name typed in New File…, New Folder… or Rename… is refused.
    public enum NameProblem: Error, Hashable, Sendable, CustomStringConvertible {
        case empty
        /// `.`, `..`, a leading `/` or an empty part (`a//b`).
        case invalid
        /// A slash in a new name for Rename…, which only renames in place.
        case slashInRename
        case exists(name: String)

        public var description: String {
            switch self {
            case .empty: "Type a name."
            case .invalid: "A name cannot be “.” or “..”, start with “/” or have an empty part."
            case .slashInRename: "Rename keeps the item in its folder: a name cannot have “/”."
            case .exists(let name): "“\(name)” already exists here."
            }
        }
    }

    /// The parts of a typed name: "Rules/Discount.php" makes the folder
    /// Rules on the way. Leading and trailing spaces of each part are kept
    /// out; a part may not be empty, `.` or `..`.
    public static func parts(of name: String) -> Result<[String], NameProblem> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        guard !trimmed.hasPrefix("/") else { return .failure(.invalid) }
        let raw = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else { return .failure(.invalid) }
        return .success(parts)
    }

    /// Where a typed name would be made in `folder`, or why it cannot.
    public static func target(of name: String, in folder: String) -> Result<String, NameProblem> {
        switch parts(of: name) {
        case .failure(let problem):
            return .failure(problem)
        case .success(let parts):
            let path = parts.reduce(folder) { LocalFileWorkspace.join($0, $1) }
            if exists(path) { return .failure(.exists(name: parts.joined(separator: "/"))) }
            return .success(path)
        }
    }

    /// Makes an empty file, and the folders on the way; returns its path.
    public static func createFile(named name: String, in folder: String) throws(FileProblem) -> String {
        let path = try checked(target(of: name, in: folder), folder: folder)
        try makeFolders(above: path)
        // `O_EXCL`: a file made by another program in the meantime is not written over.
        let fd = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
        guard fd >= 0 else { throw FileProblem.from(errno: errno, path: path) }
        close(fd)
        return path
    }

    /// Makes a folder, and the folders on the way; returns its path.
    public static func createFolder(named name: String, in folder: String) throws(FileProblem) -> String {
        let path = try checked(target(of: name, in: folder), folder: folder)
        try makeFolders(above: path)
        guard mkdir(path, 0o755) == 0 else { throw FileProblem.from(errno: errno, path: path) }
        return path
    }

    /// The path a rename would give, or why it cannot: a new name in the same folder.
    public static func renameTarget(of path: String, to name: String) -> Result<String, NameProblem> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        guard !trimmed.contains("/") else { return .failure(.slashInRename) }
        guard trimmed != ".", trimmed != ".." else { return .failure(.invalid) }
        let folder = (path as NSString).deletingLastPathComponent
        let target = LocalFileWorkspace.join(folder, trimmed)
        if exists(target), !isCaseChange(of: path, to: target) {
            return .failure(.exists(name: trimmed))
        }
        return .success(target)
    }

    /// Renames a file or folder in place; returns its new path.
    public static func rename(_ path: String, to name: String) throws(FileProblem) -> String {
        let target: String
        switch renameTarget(of: path, to: name) {
        case .success(let value): target = value
        case .failure(let problem): throw .failed(path: path, reason: problem.description)
        }
        guard target != path else { return path }
        // `RENAME_EXCL`: never replaces an item another program made there.
        let flags = isCaseChange(of: path, to: target) ? UInt32(0) : UInt32(RENAME_EXCL)
        guard renamex_np(path, target, flags) == 0 else { throw FileProblem.from(errno: errno, path: path) }
        return target
    }

    /// Moves a file or folder to the Trash (Finder's Put Back returns it).
    /// `trash` is the system's by default; the tests pass their own folder.
    public static func moveToTrash(
        _ path: String,
        trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    ) throws(FileProblem) {
        guard exists(path) else { throw .missing(path: path) }
        do {
            try trash(URL(fileURLWithPath: path))
        } catch {
            throw .failed(path: path, reason: error.localizedDescription)
        }
    }

    /// How many items a folder holds, for "Move “Http” and its 12 items to
    /// the Trash?"; nil for a file. Counting stops at `limit`.
    public static func itemCount(of path: String, limit: Int = 10_000) -> Int? {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else {
            return nil
        }
        guard let enumerator = FileManager.default.enumerator(atPath: path) else { return 0 }
        var count = 0
        while enumerator.nextObject() != nil, count < limit { count += 1 }
        return count
    }

    // MARK: Private

    private static func exists(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0
    }

    /// A change of case only ("readme.md" → "README.md") on a case-insensitive
    /// volume, where the new name "exists" as the old one. On a case-sensitive
    /// volume the two names can be two entries, even of one file (hard links):
    /// the folder then lists the new name itself, and this is false.
    private static func isCaseChange(of path: String, to target: String) -> Bool {
        guard target.lowercased() == path.lowercased(), exists(target) else { return false }
        let folder = (target as NSString).deletingLastPathComponent
        let listed = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return !listed.contains((target as NSString).lastPathComponent)
    }

    private static func checked(_ result: Result<String, NameProblem>, folder: String) throws(FileProblem) -> String {
        switch result {
        case .success(let path): return path
        case .failure(let problem): throw .failed(path: folder, reason: problem.description)
        }
    }

    private static func makeFolders(above path: String) throws(FileProblem) {
        let folder = (path as NSString).deletingLastPathComponent
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        } catch {
            throw .failed(path: folder, reason: error.localizedDescription)
        }
    }
}

/// The forms of a path the tree's Copy Path/Reference… offers (phase 11):
/// as PhpStorm's, plus the `@path` an agent reads.
public struct PathReferences: Hashable, Sendable {
    public struct Item: Hashable, Sendable, Identifiable {
        public let title: String
        public let value: String
        public var id: String { title }
    }

    public let items: [Item]

    /// `path` inside `projectRoot` (both canonical). The repository root is
    /// the nearest folder above `path` (or `path` itself) that has a `.git`
    /// entry, a folder or a worktree's file; Git is not run.
    public init(path: String, isDirectory: Bool, projectRoot: String) {
        let fromProject = LocalFileWorkspace.relativePath(path, in: projectRoot)
        let repository = Self.repositoryRoot(of: path, isDirectory: isDirectory)
        let fromRepository = repository.flatMap { LocalFileWorkspace.relativePath(path, in: $0) }
        var items = [
            Item(title: "Absolute Path", value: path),
            Item(title: "File Name", value: (path as NSString).lastPathComponent),
        ]
        if let fromProject, !fromProject.isEmpty {
            items.append(Item(title: "Path from Project Root", value: fromProject))
        }
        if let fromRepository, !fromRepository.isEmpty {
            items.append(Item(title: "Path from Repository Root", value: fromRepository))
        }
        if let fromProject, !fromProject.isEmpty {
            items.append(Item(title: "@Path for an Agent", value: "@" + fromProject + (isDirectory ? "/" : "")))
        }
        self.items = items
    }

    static func repositoryRoot(of path: String, isDirectory: Bool) -> String? {
        var folder = isDirectory ? path : (path as NSString).deletingLastPathComponent
        while true {
            var info = stat()
            if lstat(LocalFileWorkspace.join(folder, ".git"), &info) == 0 { return folder }
            let parent = (folder as NSString).deletingLastPathComponent
            if parent == folder || parent.isEmpty { return nil }
            folder = parent
        }
    }
}
