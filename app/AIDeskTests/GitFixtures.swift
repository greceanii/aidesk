import AIDeskCore
import Foundation

/// A temporary Git repository for the app's tests of phase 07, removed by
/// `remove()`. Its Git has a home folder of its own and a fixed identity;
/// the code under test gets a `GitTool` with the same home. Only fixtures
/// are written, never a repository of the user.
///
/// (The package tests have `GitFixture` in `AIDeskTestSupport`, which this
/// target does not link: `TestPaths.swift` says why.)
final class GitRepoFixture: @unchecked Sendable {
    let container: String
    let root: String
    let home: String
    let git: String

    init(name: String = "repo") async throws {
        let base = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-git-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        container = LocalFileWorkspace.canonicalPath(base.path) ?? base.path
        root = LocalFileWorkspace.join(container, name)
        home = LocalFileWorkspace.join(container, "home")
        git = GitTool.candidates.first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/usr/bin/git"
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try await run("init", "-q", "-b", "main")
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: container)
    }

    /// The tool the app under test runs Git with.
    var tool: GitTool { GitTool(executable: git, environment: GitTool.makeEnvironment(home: home)) }

    @discardableResult
    func run(_ arguments: String..., in directory: String? = nil) async throws -> String {
        let result = try await ProcessRunner.run(
            git, arguments, workingDirectory: directory ?? root,
            environment: [
                "PATH": "/usr/bin:/bin", "HOME": home, "GIT_CONFIG_NOSYSTEM": "1", "LANG": "en_US.UTF-8",
                "GIT_AUTHOR_NAME": "Fixture", "GIT_AUTHOR_EMAIL": "fixture@example.invalid",
                "GIT_COMMITTER_NAME": "Fixture", "GIT_COMMITTER_EMAIL": "fixture@example.invalid",
            ], timeout: .seconds(60))
        guard case .exited(0) = result.termination else {
            throw FixtureFailure(message: "git \(arguments.joined(separator: " ")): \(result.errorOutput)")
        }
        return result.output
    }

    @discardableResult
    func write(_ relative: String, _ text: String, in directory: String? = nil) throws -> String {
        let path = LocalFileWorkspace.join(directory ?? root, relative)
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: URL(filePath: path))
        return path
    }

    func commitAll(_ message: String = "commit") async throws {
        try await run("add", "-A")
        try await run("commit", "-q", "-m", message)
    }

    func sibling(_ name: String) -> String { LocalFileWorkspace.join(container, name) }

    /// Every file under `.git` with its bytes: equal before and after means
    /// the repository was not changed.
    func gitDirectoryDigest() -> [String: Data] {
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

struct FixtureFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}
