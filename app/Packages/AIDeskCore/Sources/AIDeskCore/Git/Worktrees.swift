import Foundation

/// A new worktree the user asked for (07.4): its folder and its branch.
public struct WorktreeCreation: Hashable, Sendable {
    public enum Branch: Hashable, Sendable {
        /// Check out a local branch no other work tree has checked out.
        case existing(String)
        /// Make a new branch from `base` (a branch, tag or commit) and check it out.
        case new(name: String, base: String)

        public var name: String {
            switch self {
            case .existing(let name), .new(let name, _): name
            }
        }
    }

    /// An absolute path; Git makes the folder and its missing parents.
    public var path: String
    public var branch: Branch

    public init(path: String, branch: Branch) {
        self.path = path
        self.branch = branch
    }

    /// The `git worktree add` arguments: never `--force`, `-B` or `--detach`.
    /// The path is absolute, so it never reads as an option; the branch name
    /// was checked with `git check-ref-format --branch`.
    public var arguments: [String] {
        switch branch {
        case .existing(let name): ["worktree", "add", path, name]
        case .new(let name, let base): ["worktree", "add", "-b", name, path, base]
        }
    }

    /// A folder next to the repository for a new branch:
    /// `<parent>/<repository>.worktrees/<branch with / as ->`.
    public static func suggestedPath(repositoryTop: String, branch: String) -> String {
        let parent = (repositoryTop as NSString).deletingLastPathComponent
        let name = (repositoryTop as NSString).lastPathComponent
        let folder = branch.replacingOccurrences(of: "/", with: "-")
        return LocalFileWorkspace.join(LocalFileWorkspace.join(parent, "\(name).worktrees"), folder)
    }
}

/// Why a worktree is not created (07.5). Nothing is forced: the user
/// changes the request instead.
public enum WorktreeRefusal: Hashable, Sendable, CustomStringConvertible {
    case pathNotAbsolute
    case pathIsAFile(String)
    case pathNotEmpty(String)
    /// Git already has a worktree record for this folder, even if it is gone.
    case pathRegistered(String)
    case invalidBranchName(String)
    case branchMissing(String)
    case branchExists(String)
    /// Another work tree has the branch checked out; Git would need `--force`.
    case branchCheckedOut(branch: String, path: String)
    case baseMissing(String)
    case noBranch

    public var description: String {
        switch self {
        case .pathNotAbsolute: "Choose a full folder path."
        case .pathIsAFile(let path): "\(path) is a file."
        case .pathNotEmpty(let path): "The folder \(path) already exists and is not empty."
        case .pathRegistered(let path):
            "Git already has a worktree at \(path) (it may be missing; `git worktree prune` in a terminal removes "
                + "its record)."
        case .invalidBranchName(let name): "\"\(name)\" is not a valid branch name."
        case .branchMissing(let name): "There is no local branch \"\(name)\"."
        case .branchExists(let name): "A branch \"\(name)\" already exists; choose it as an existing branch."
        case .branchCheckedOut(let branch, let path): "\"\(branch)\" is checked out in \(path)."
        case .baseMissing(let base): "\"\(base)\" is not a branch, tag or commit of this repository."
        case .noBranch: "Enter a branch name."
        }
    }
}

/// What the checks of a worktree request need to know, gathered from Git
/// and the file system (`GitService.facts(for:in:)`).
public struct WorktreeFacts: Hashable, Sendable {
    public var localBranches: Set<String>
    public var worktrees: [GitWorktree]
    public var branchNameIsValid: Bool
    public var baseResolves: Bool

    public init(localBranches: Set<String>, worktrees: [GitWorktree], branchNameIsValid: Bool, baseResolves: Bool) {
        self.localBranches = localBranches
        self.worktrees = worktrees
        self.branchNameIsValid = branchNameIsValid
        self.baseResolves = baseResolves
    }
}

public enum WorktreeChecks {
    /// Every reason the request cannot be done as asked, or none.
    public static func refusals(_ creation: WorktreeCreation, facts: WorktreeFacts) -> [WorktreeRefusal] {
        var refusals: [WorktreeRefusal] = []
        let path = creation.path
        if !path.hasPrefix("/") {
            refusals.append(.pathNotAbsolute)
        } else {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) {
                if !isDirectory.boolValue {
                    refusals.append(.pathIsAFile(path))
                } else if let contents = try? FileManager.default.contentsOfDirectory(atPath: path),
                    !contents.isEmpty
                {
                    refusals.append(.pathNotEmpty(path))
                }
            }
            let canonical = GitPaths.canonical(path)
            if facts.worktrees.contains(where: { GitPaths.same($0.path, canonical) || GitPaths.same($0.path, path) }) {
                refusals.append(.pathRegistered(path))
            }
        }
        let name = creation.branch.name
        if name.trimmingCharacters(in: .whitespaces).isEmpty {
            refusals.append(.noBranch)
            return refusals
        }
        switch creation.branch {
        case .existing(let branch):
            if !facts.localBranches.contains(branch) {
                refusals.append(.branchMissing(branch))
            } else if let holder = facts.worktrees.first(where: { $0.branch == branch }) {
                refusals.append(.branchCheckedOut(branch: branch, path: holder.path))
            }
        case .new(let branch, let base):
            if !facts.branchNameIsValid {
                refusals.append(.invalidBranchName(branch))
            } else if facts.localBranches.contains(branch) {
                refusals.append(.branchExists(branch))
            }
            if !facts.baseResolves { refusals.append(.baseMissing(base)) }
        }
        return refusals
    }
}

/// Why a folder cannot be attached as a worktree of a project (07.4).
public enum WorktreeAttachRefusal: Hashable, Sendable, CustomStringConvertible {
    case notInGit
    case notTheWorktreeRoot(String)
    case otherRepository
    case isTheProjectFolder
    case folderMissing

    public var description: String {
        switch self {
        case .notInGit: "The folder is not a Git worktree."
        case .notTheWorktreeRoot(let root): "The folder is inside the worktree \(root); choose its top folder."
        case .otherRepository: "The folder is a worktree of another repository."
        case .isTheProjectFolder: "This is the project's own folder (the shared folder)."
        case .folderMissing: "The folder does not exist."
        }
    }

    /// Whether `folder`, found at `location`, can be attached to a project
    /// whose shared folder is in `projectRepository`.
    public static func check(
        folder: String, location: GitLocation?, projectRepository: GitLocation
    ) -> WorktreeAttachRefusal? {
        guard let location else { return .notInGit }
        let canonical = GitPaths.canonical(folder)
        guard GitPaths.same(location.topLevel, canonical) else { return .notTheWorktreeRoot(location.topLevel) }
        guard location.sameRepository(as: projectRepository) else { return .otherRepository }
        if GitPaths.same(location.topLevel, projectRepository.topLevel) { return .isTheProjectFolder }
        return nil
    }
}
