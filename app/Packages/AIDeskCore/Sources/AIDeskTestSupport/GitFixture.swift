import AIDeskCore
import Foundation

/// A temporary Git repository for one test (phase 07), removed afterwards.
///
/// Git runs with a home folder of its own (no `~/.gitconfig` of the user),
/// no system configuration and a fixed identity, so a fixture is the same on
/// every Mac. Only fixtures are ever written; the user's repositories are
/// never touched by a test.
public final class GitFixture: @unchecked Sendable {
    /// The folder that holds the repository, its worktrees and the home.
    public let container: URL
    /// The repository's main work tree.
    public let root: String
    public let home: String
    public let git: String

    /// `name` ends the repository's folder name, so it can hold spaces or Unicode.
    public init(name: String = "repo", branch: String = "main") async throws {
        container = try FixturePaths.makeTemporaryDirectory(named: "git")
        let base = LocalFileWorkspace.canonicalPath(container.path) ?? container.path
        root = LocalFileWorkspace.join(base, name)
        home = LocalFileWorkspace.join(base, "home")
        git = GitTool.candidates.first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/usr/bin/git"
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try await run("init", "-q", "-b", branch)
    }

    deinit {
        try? FileManager.default.removeItem(at: container)
    }

    /// The environment of the fixture's own Git commands.
    public var environment: [String: String] {
        [
            "PATH": "/usr/bin:/bin", "HOME": home, "GIT_CONFIG_NOSYSTEM": "1", "LANG": "en_US.UTF-8",
            "GIT_AUTHOR_NAME": "Fixture", "GIT_AUTHOR_EMAIL": "fixture@example.invalid",
            "GIT_COMMITTER_NAME": "Fixture", "GIT_COMMITTER_EMAIL": "fixture@example.invalid",
            "GIT_AUTHOR_DATE": "2026-10-20T10:00:00Z", "GIT_COMMITTER_DATE": "2026-10-20T10:00:00Z",
        ]
    }

    /// A `GitTool` for the code under test, with the fixture's home.
    public func tool(observer: (@Sendable ([String], String) -> Void)? = nil) -> GitTool {
        var tool = GitTool(executable: git, environment: GitTool.makeEnvironment(home: home))
        tool.observer = observer
        return tool
    }

    public func service(observer: (@Sendable ([String], String) -> Void)? = nil) -> CommandLineGit {
        CommandLineGit(tool: tool(observer: observer))
    }

    /// Runs the fixture's Git (not the code under test) in `directory`.
    @discardableResult
    public func run(_ arguments: String..., in directory: String? = nil) async throws -> String {
        try await run(arguments, in: directory)
    }

    @discardableResult
    public func run(_ arguments: [String], in directory: String? = nil) async throws -> String {
        let result = try await ProcessRunner.run(
            git, arguments, workingDirectory: directory ?? root, environment: environment, timeout: .seconds(60))
        guard case .exited(0) = result.termination else {
            throw FixtureError(message: "git \(arguments.joined(separator: " ")): \(result.errorOutput)")
        }
        return result.output
    }

    @discardableResult
    public func write(_ relative: String, _ text: String, in directory: String? = nil) throws -> String {
        try write(relative, Data(text.utf8), in: directory)
    }

    @discardableResult
    public func write(_ relative: String, _ data: Data, in directory: String? = nil) throws -> String {
        let path = LocalFileWorkspace.join(directory ?? root, relative)
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try data.write(to: URL(filePath: path))
        return path
    }

    public func remove(_ relative: String, in directory: String? = nil) throws {
        try FileManager.default.removeItem(atPath: LocalFileWorkspace.join(directory ?? root, relative))
    }

    public func commit(_ message: String = "commit") async throws {
        try await run("add", "-A")
        try await run("commit", "-q", "-m", message)
    }

    /// A path next to the repository, inside the container.
    public func sibling(_ name: String) -> String {
        LocalFileWorkspace.join((root as NSString).deletingLastPathComponent, name)
    }

    /// A digest of every file under `.git` (names, sizes, contents): equal
    /// before and after means the repository was not changed.
    public func gitDirectoryDigest() throws -> [String: Data] {
        let gitDirectory = LocalFileWorkspace.join(root, ".git")
        var result: [String: Data] = [:]
        guard let enumerator = FileManager.default.enumerator(atPath: gitDirectory) else { return result }
        for case let relative as String in enumerator {
            let path = LocalFileWorkspace.join(gitDirectory, relative)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue
            else { continue }
            result[relative] = FileManager.default.contents(atPath: path) ?? Data()
        }
        return result
    }
}

public struct FixtureError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}
