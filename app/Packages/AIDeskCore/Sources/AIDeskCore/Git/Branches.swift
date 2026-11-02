import Foundation

/// A branch of a repository for the branch popup (phase 11, P3.A): a local
/// one (`refs/heads`) or a remote-tracking one (`refs/remotes`).
public struct GitBranch: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable {
        case local
        case remote
    }

    /// "main", or "origin/main" for a remote one.
    public let name: String
    public let kind: Kind
    /// The branch a local one tracks ("origin/main").
    public let upstream: String?
    /// The date of its last commit.
    public let date: Date?
    /// Checked out in the work tree the list was read in.
    public let isCurrent: Bool

    public var id: String { kind.rawValue + ":" + name }

    public init(name: String, kind: Kind, upstream: String? = nil, date: Date? = nil, isCurrent: Bool = false) {
        self.name = name
        self.kind = kind
        self.upstream = upstream
        self.date = date
        self.isCurrent = isCurrent
    }

    /// The local name a remote branch is checked out as ("origin/f30a" → "f30a").
    public var localName: String {
        guard kind == .remote, let slash = name.firstIndex(of: "/") else { return name }
        return String(name[name.index(after: slash)...])
    }

    /// `git for-each-ref` with `GitBranches.format`: one branch a line, its
    /// fields apart by NUL. A remote's `HEAD` (a symbolic ref) is left out.
    static func parse(forEachRef output: String) -> [GitBranch] {
        output.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 4 else { return nil }
            let reference = fields[0]
            let kind: Kind
            let name: String
            if reference.hasPrefix("refs/heads/") {
                kind = .local
                name = String(reference.dropFirst(11))
            } else if reference.hasPrefix("refs/remotes/") {
                kind = .remote
                name = String(reference.dropFirst(13))
                guard !name.hasSuffix("/HEAD") else { return nil }
            } else {
                return nil
            }
            return GitBranch(
                name: name, kind: kind, upstream: fields[1].isEmpty ? nil : fields[1],
                date: TimeInterval(fields[2]).map { Date(timeIntervalSince1970: $0) },
                isCurrent: fields[3] == "*")
        }
    }
}

/// The branches of a repository and the ones checked out last.
public struct GitBranches: Hashable, Sendable {
    public let branches: [GitBranch]
    /// Local branches checked out recently in this work tree, newest first
    /// (from `HEAD`'s reflog, as the IDE's "Recent Branches"), at most five.
    public let recent: [String]

    public init(branches: [GitBranch], recent: [String]) {
        self.branches = branches
        self.recent = recent
    }

    public var local: [GitBranch] { branches.filter { $0.kind == .local } }
    public var remote: [GitBranch] { branches.filter { $0.kind == .remote } }

    static let format = "--format=%(refname)%00%(upstream:short)%00%(committerdate:unix)%00%(HEAD)"

    /// "checkout: moving from main to f30c" lines of `git reflog --format=%gs`,
    /// newest first: the branches moved to, once each, that still exist.
    public static func recentBranches(fromReflog output: String, current: String?, local: Set<String>, limit: Int = 5)
        -> [String]
    {
        var result: [String] = []
        for line in output.split(separator: "\n") {
            guard line.hasPrefix("checkout: moving from "), let to = line.range(of: " to ", options: .backwards)
            else { continue }
            let name = String(line[to.upperBound...])
            guard local.contains(name), name != current, !result.contains(name) else { continue }
            result.append(name)
            if result.count == limit { break }
        }
        return result
    }
}

/// What the branch popup checks out (phase 11, P3.A; the user's decision of
/// 2026-10-28, `PRODUCT.md`): always `git switch`, never `--force`, so Git
/// refuses when uncommitted changes would be overwritten.
public enum GitCheckout: Hashable, Sendable {
    /// A local branch.
    case branch(String)
    /// A remote branch ("origin/f30a"): a new local branch tracking it.
    case remote(String)
    /// A tag or a commit: a detached `HEAD`.
    case revision(String)

    public var arguments: [String] {
        switch self {
        case .branch(let name): ["switch", "--no-guess", name]
        case .remote(let name): ["switch", "--track", name]
        case .revision(let revision): ["switch", "--detach", revision]
        }
    }

    public var target: String {
        switch self {
        case .branch(let name), .remote(let name), .revision(let name): name
        }
    }
}

extension CommandLineGit {
    public func branches(of location: GitLocation) async throws(GitProblem) -> GitBranches {
        let refs = try await tool.checked(
            ["for-each-ref", GitBranches.format, "refs/heads", "refs/remotes"], in: location.topLevel)
        let branches = GitBranch.parse(forEachRef: refs.output)
        // A repository without commits has no reflog yet: no recent branches.
        let reflog = try await tool.run(["reflog", "show", "--format=%gs", "-n", "300", "HEAD"], in: location.topLevel)
        let local = Set(branches.filter { $0.kind == .local }.map(\.name))
        let current = branches.first(where: \.isCurrent)?.name
        let recent =
            reflog.exitCode == 0
            ? GitBranches.recentBranches(fromReflog: reflog.output, current: current, local: local) : []
        return GitBranches(branches: branches, recent: recent)
    }

    public func checkout(_ checkout: GitCheckout, at location: GitLocation) async throws(GitProblem) {
        let target = checkout.target
        // A name that starts with "-" would be read as an option.
        guard !target.isEmpty, !target.hasPrefix("-") else {
            throw .failed(command: "switch", message: "“\(target)” is not a branch, tag or commit.")
        }
        if case .revision = checkout {
            let resolved = try await tool.run(
                ["rev-parse", "--verify", "--quiet", "--end-of-options", target + "^{commit}"], in: location.topLevel)
            guard resolved.exitCode == 0 else {
                throw .failed(command: "switch", message: "“\(target)” is not a tag or commit of this repository.")
            }
        }
        let output = try await tool.run(
            checkout.arguments, in: location.topLevel, timeout: .seconds(120), purpose: .userAction)
        guard output.exitCode == 0 else {
            throw .failed(command: "switch", message: Self.refusal(output.errorOutput))
        }
    }

    /// Git's refusal as it said it, at most 12 lines ("error: Your local
    /// changes … would be overwritten by checkout:" with the files).
    static func refusal(_ errorOutput: String) -> String {
        let lines = errorOutput.split(whereSeparator: \.isNewline).map { line -> String in
            let text = String(line)
            return text.hasPrefix("fatal: ") ? String(text.dropFirst(7)) : text
        }
        let kept = lines.prefix(12).joined(separator: "\n")
        return lines.count > 12 ? kept + "\n…" : kept
    }
}
