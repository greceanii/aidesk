import Foundation

/// Git for the workspaces of AIDesk (phase 07), run as a subprocess with
/// separate arguments (`GitTool`).
///
/// Reading only, plus the writes the user asks for explicitly, each from its
/// own command: creating a worktree (phase 07), and since phase 15 (the
/// user's decision at gate 3, 2026-10-22) removing a worktree with
/// `git worktree remove` and creating a branch, switched to or not, and
/// since phase 11 (the user's decision of 2026-10-28) `git switch` to a
/// branch, a remote branch or a revision. The service never stages,
/// commits, pushes, resets, stashes, fetches, cleans or prunes (user decision 2026-10-20, `PRODUCT.md`), and never passes
/// `--force`: Git itself refuses to remove a worktree with changes.
public protocol GitService: Sendable {
    /// Where `folder` is in Git, or nil when it is in no repository.
    func location(of folder: String) async throws(GitProblem) -> GitLocation?

    func status(of location: GitLocation, limit: Int) async throws(GitProblem) -> GitStatus

    /// The diff of one change as one group shows it (07.6), within `limits`.
    func diff(
        of change: GitChange, in group: GitChangeGroup, at location: GitLocation, limits: GitDiffLimits
    ) async throws(GitProblem) -> GitDiffResult

    func worktrees(of location: GitLocation) async throws(GitProblem) -> [GitWorktree]

    func localBranches(of location: GitLocation) async throws(GitProblem) -> [String]

    /// What the checks of `creation` need (`WorktreeChecks`).
    func facts(for creation: WorktreeCreation, in location: GitLocation) async throws(GitProblem) -> WorktreeFacts

    /// Checks `creation` again and runs `git worktree add`; returns the new
    /// worktree's location. Refusals are thrown as `.refused`.
    func createWorktree(_ creation: WorktreeCreation, in location: GitLocation) async throws(WorktreeCreationError)
        -> GitLocation

    /// `git worktree remove <path>` from the repository of `location`,
    /// without `--force`: Git refuses a worktree with modified or untracked
    /// files, a locked one and the main work tree, and says why.
    func removeWorktree(at path: String, in location: GitLocation) async throws(GitProblem)

    /// A new branch `name` from `base`: `git switch -c` in the work tree of
    /// `location` when `switching`, else `git branch`. Refusals are thrown
    /// as `.refused`.
    func createBranch(_ name: String, from base: String, switching: Bool, at location: GitLocation)
        async throws(WorktreeCreationError)

    /// The local and remote branches and the recent ones (phase 11, P3.A).
    func branches(of location: GitLocation) async throws(GitProblem) -> GitBranches

    /// `git switch` in the work tree of `location` (phase 11, P3.A), never
    /// forced: Git's refusal is thrown as `.failed` with its words.
    func checkout(_ checkout: GitCheckout, at location: GitLocation) async throws(GitProblem)
}

extension GitService {
    public func removeWorktree(at path: String, in location: GitLocation) async throws(GitProblem) {
        throw .notARepository
    }

    public func createBranch(_ name: String, from base: String, switching: Bool, at location: GitLocation)
        async throws(WorktreeCreationError)
    {
        throw .git(.notARepository)
    }

    public func branches(of location: GitLocation) async throws(GitProblem) -> GitBranches {
        throw .notARepository
    }

    public func checkout(_ checkout: GitCheckout, at location: GitLocation) async throws(GitProblem) {
        throw .notARepository
    }
}

public enum WorktreeCreationError: Error, Hashable, Sendable, CustomStringConvertible {
    case refused([WorktreeRefusal])
    case git(GitProblem)

    public var description: String {
        switch self {
        case .refused(let refusals): refusals.map(\.description).joined(separator: " ")
        case .git(let problem): problem.description
        }
    }
}

/// `GitService` through the `git` command line.
public struct CommandLineGit: GitService {
    public let tool: GitTool

    public init(tool: GitTool) {
        self.tool = tool
    }

    public func location(of folder: String) async throws(GitProblem) -> GitLocation? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw .folderMissing(folder)
        }
        // No `.git` above the folder: no repository, and no process.
        guard GitDotEntry.nearest(from: folder) != nil else { return nil }
        let output = try await tool.run(
            ["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir", "--show-toplevel"],
            in: folder, timeout: .seconds(15))
        guard output.exitCode == 0 else {
            // Not a work tree: no repository, a bare one, or inside `.git`.
            let message = output.errorOutput
            if message.contains("not a git repository") || message.contains("must be run in a work tree") {
                return nil
            }
            throw .failed(command: "rev-parse", message: output.firstErrorLine)
        }
        return GitLocation.parse(revParse: output.output)
    }

    public func status(of location: GitLocation, limit: Int = 10_000) async throws(GitProblem) -> GitStatus {
        let output = try await tool.checked(
            ["status", "--porcelain=v2", "-z", "--branch", "--untracked-files=all", "--ignore-submodules=dirty"],
            in: location.topLevel, timeout: .seconds(60))
        return GitStatus.parse(porcelainV2: output.output, limit: limit)
    }

    public func diff(
        of change: GitChange, in group: GitChangeGroup, at location: GitLocation, limits: GitDiffLimits
    ) async throws(GitProblem) -> GitDiffResult {
        let top = location.topLevel
        // The sizes first: a large file is never read through a diff.
        let size = try await largestSide(of: change, in: group, top: top)
        if size > limits.maxFileBytes { return .tooLarge(bytes: size) }
        let common = [
            "--no-ext-diff", "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/", "--unified=3",
            // As in the status: a look into a submodule would run its filters (SEC-01).
            "--ignore-submodules=dirty",
            // Over `diff.submodule=diff`, which starts a `git diff` in the
            // submodule: none of the options above reaches it, and it would
            // run the `diff.external` of the submodule's own file (SEC-01).
            "--submodule=short",
        ]
        // The whole file is new: an untracked one, or a conflict whose our
        // side deleted it (`git diff --ours` has no stage 2 to compare with).
        let againstNothing =
            group == .untracked || (group == .conflicts && change.indexObject == nil && !change.isSubmodule)
        if againstNothing, !FileManager.default.fileExists(atPath: LocalFileWorkspace.join(top, change.path)) {
            // Deleted on both sides: nothing on either.
            return .noDifference
        }
        let newFile = ["diff", "--no-index"] + common + ["--", "/dev/null", change.path]
        let arguments: [String]
        switch group {
        case .staged:
            arguments =
                ["diff", "--cached", "-M", "--no-relative"] + common + ["--"]
                + [change.originalPath, change.path].compactMap { $0 }
        case .unstaged:
            arguments = ["diff", "--no-relative"] + common + ["--", change.path]
        case .conflicts:
            // The work tree, conflict markers included, against our side.
            arguments =
                againstNothing ? newFile : ["diff", "--ours", "--no-relative"] + common + ["--", change.path]
        case .untracked:
            arguments = newFile
        }
        let output = try await tool.run(arguments, in: top, timeout: .seconds(60), outputLimit: limits.maxOutputBytes)
        // `--no-index` exits 1 when the files differ; any other command 0.
        let succeeded = output.exitCode == 0 || (againstNothing && output.exitCode == 1)
        guard succeeded else { throw .failed(command: "diff", message: output.firstErrorLine) }
        let parsed = GitDiffParser.parse(output.output, maxLines: limits.maxLines)
        if parsed.files.isEmpty { return .noDifference }
        return .files(parsed.files, truncated: parsed.truncated || output.truncated)
    }

    /// The larger side of the diff in bytes: the work tree file by its size
    /// on disk, `HEAD` and index objects by `git cat-file -s`.
    private func largestSide(of change: GitChange, in group: GitChangeGroup, top: String) async throws(GitProblem)
        -> Int64
    {
        var objects: [String] = []
        var readsWorkTree = false
        switch group {
        case .staged: objects = [change.headObject, change.indexObject].compactMap { $0 }
        case .unstaged, .conflicts:
            // A conflict's index object is our side, the diff's old side.
            objects = [change.indexObject].compactMap { $0 }
            readsWorkTree = true
        case .untracked: readsWorkTree = true
        }
        var largest: Int64 = 0
        if readsWorkTree {
            let path = LocalFileWorkspace.join(top, change.path)
            let attributes = try? FileManager.default.attributesOfItem(atPath: path)
            largest = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        }
        if change.isSubmodule { return largest }
        for object in objects {
            let output = try await tool.run(["cat-file", "-s", object], in: top, timeout: .seconds(15))
            let size = Int64(output.output.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            largest = max(largest, size)
        }
        return largest
    }

    public func worktrees(of location: GitLocation) async throws(GitProblem) -> [GitWorktree] {
        let output = try await tool.checked(["worktree", "list", "--porcelain", "-z"], in: location.topLevel)
        return GitWorktree.parse(porcelainZ: output.output)
    }

    public func localBranches(of location: GitLocation) async throws(GitProblem) -> [String] {
        let output = try await tool.checked(
            ["for-each-ref", "--format=%(refname)", "refs/heads"], in: location.topLevel)
        return output.output.split(separator: "\n").compactMap { line in
            line.hasPrefix("refs/heads/") ? String(line.dropFirst(11)) : nil
        }
    }

    public func facts(for creation: WorktreeCreation, in location: GitLocation) async throws(GitProblem)
        -> WorktreeFacts
    {
        let top = location.topLevel
        let branches = Set(try await localBranches(of: location))
        let worktrees = try await worktrees(of: location)
        var nameIsValid = true
        var baseResolves = true
        if case .new(let name, let base) = creation.branch {
            let check = try await tool.run(["check-ref-format", "--branch", name], in: top)
            nameIsValid = check.exitCode == 0 && !name.hasPrefix("-")
            let resolved = try await tool.run(
                ["rev-parse", "--verify", "--quiet", "--end-of-options", base + "^{commit}"], in: top)
            baseResolves = resolved.exitCode == 0 && !base.isEmpty
        }
        return WorktreeFacts(
            localBranches: branches, worktrees: worktrees, branchNameIsValid: nameIsValid, baseResolves: baseResolves)
    }

    public func createWorktree(_ creation: WorktreeCreation, in location: GitLocation)
        async throws(WorktreeCreationError) -> GitLocation
    {
        do {
            let facts = try await facts(for: creation, in: location)
            let refusals = WorktreeChecks.refusals(creation, facts: facts)
            guard refusals.isEmpty else { throw WorktreeCreationError.refused(refusals) }
            let output = try await tool.run(
                creation.arguments, in: location.topLevel, timeout: .seconds(300), purpose: .userAction)
            guard output.exitCode == 0 else {
                throw WorktreeCreationError.git(.failed(command: "worktree", message: output.firstErrorLine))
            }
            guard let created = try await self.location(of: creation.path) else {
                throw WorktreeCreationError.git(.notARepository)
            }
            return created
        } catch let error as WorktreeCreationError {
            throw error
        } catch let problem as GitProblem {
            throw .git(problem)
        } catch {
            throw .git(.launchFailed("\(error)"))
        }
    }

    public func removeWorktree(at path: String, in location: GitLocation) async throws(GitProblem) {
        _ = try await tool.checked(
            ["worktree", "remove", "--end-of-options", path], in: location.topLevel, timeout: .seconds(120),
            purpose: .userAction)
    }

    public func createBranch(_ name: String, from base: String, switching: Bool, at location: GitLocation)
        async throws(WorktreeCreationError)
    {
        do {
            let top = location.topLevel
            let check = try await tool.run(["check-ref-format", "--branch", name], in: top)
            guard check.exitCode == 0, !name.hasPrefix("-"), !name.isEmpty else {
                throw WorktreeCreationError.refused([name.isEmpty ? .noBranch : .invalidBranchName(name)])
            }
            if try await localBranches(of: location).contains(name) {
                throw WorktreeCreationError.refused([.branchExists(name)])
            }
            let resolved = try await tool.run(
                ["rev-parse", "--verify", "--quiet", "--end-of-options", base + "^{commit}"], in: top)
            guard resolved.exitCode == 0, !base.isEmpty else {
                throw WorktreeCreationError.refused([.baseMissing(base)])
            }
            let arguments = switching ? ["switch", "-c", name, base] : ["branch", name, base]
            let output = try await tool.run(arguments, in: top, timeout: .seconds(120), purpose: .userAction)
            guard output.exitCode == 0 else {
                throw WorktreeCreationError.git(.failed(command: arguments[0], message: output.firstErrorLine))
            }
        } catch let error as WorktreeCreationError {
            throw error
        } catch let problem as GitProblem {
            throw .git(problem)
        } catch {
            throw .git(.launchFailed("\(error)"))
        }
    }
}
