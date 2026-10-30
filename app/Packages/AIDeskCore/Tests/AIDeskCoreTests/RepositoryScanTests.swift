import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

/// The repositories inside a project's folder (phase 11, P2.A), found by
/// their `.git` entries alone: no Git runs.
struct RepositoryScanTests {
    @Test func theFolderAndItsFirstTwoLevelsAreSearched() throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "suite é").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        let manager = FileManager.default
        func folder(_ path: String) throws {
            try manager.createDirectory(atPath: root + "/" + path, withIntermediateDirectories: true)
        }
        // The project's folder is a linked worktree: `.git` is a file.
        try "gitdir: /elsewhere/.git/worktrees/suite\n".write(toFile: root + "/.git", atomically: true, encoding: .utf8)
        try folder("app/.git")
        try folder("landing site")
        try "gitdir: /elsewhere/landing/.git/worktrees/x\n".write(
            toFile: root + "/landing site/.git", atomically: true, encoding: .utf8)
        try folder("packages/ui/.git")
        try folder("packages/ui/deep/three/.git")  // below the second level
        try folder("node_modules/left/.git")  // generated
        try folder(".cache/hidden/.git")  // hidden
        try folder("docs")
        try manager.createSymbolicLink(atPath: root + "/linked", withDestinationPath: root + "/app")
        #expect(
            RepositoryScan.folders(in: root) == [
                root, root + "/app", root + "/landing site", root + "/packages/ui",
            ])
    }

    @Test func aFolderWithoutGitListsOnlyItsRepositories() throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "plain").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        try FileManager.default.createDirectory(atPath: root + "/b/.git", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: root + "/a/.git", withIntermediateDirectories: true)
        #expect(RepositoryScan.folders(in: root) == [root + "/a", root + "/b"])
        #expect(RepositoryScan.folders(in: root, depth: 0).isEmpty)
        #expect(RepositoryScan.folders(in: root + "/missing").isEmpty)
    }
}
