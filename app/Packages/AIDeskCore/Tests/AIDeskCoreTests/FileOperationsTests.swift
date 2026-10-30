import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

/// A temporary folder for one test, removed afterwards.
private final class Scratch {
    let url: URL
    var path: String { LocalFileWorkspace.canonicalPath(url.path) ?? url.path }

    init() throws { url = try FixturePaths.makeTemporaryDirectory(named: "file-operations") }
    deinit { try? FileManager.default.removeItem(at: url) }

    func exists(_ relative: String) -> Bool {
        FileManager.default.fileExists(atPath: LocalFileWorkspace.join(path, relative))
    }
}

@Suite("File operations of the tree's menu")
struct FileOperationsTests {
    @Test func aNewFileMakesTheFoldersOnTheWayAndNeverOverwrites() throws {
        let scratch = try Scratch()
        let made = try FileOperations.createFile(named: " Rules/Discount.php ", in: scratch.path)
        #expect(made == scratch.path + "/Rules/Discount.php")
        #expect(scratch.exists("Rules/Discount.php"))
        #expect(
            FileOperations.target(of: "Rules/Discount.php", in: scratch.path)
                == .failure(.exists(name: "Rules/Discount.php")))
        #expect(throws: FileProblem.self) {
            try FileOperations.createFile(named: "Rules/Discount.php", in: scratch.path)
        }
    }

    @Test func aNewFolder() throws {
        let scratch = try Scratch()
        _ = try FileOperations.createFolder(named: "a/b/", in: scratch.path)
        var isFolder: ObjCBool = false
        #expect(
            FileManager.default.fileExists(atPath: scratch.path + "/a/b", isDirectory: &isFolder) && isFolder.boolValue)
    }

    @Test(arguments: ["", "  ", "/abs", "a//b", "..", "a/../b", "./x"])
    func refusedNames(_ name: String) throws {
        let scratch = try Scratch()
        #expect(throws: (any Error).self) { _ = try FileOperations.parts(of: name).get() }
        #expect(throws: FileProblem.self) { try FileOperations.createFile(named: name, in: scratch.path) }
    }

    @Test func renameInPlaceRefusesAnExistingNameButNotACaseChange() throws {
        let scratch = try Scratch()
        let file = try FileOperations.createFile(named: "readme.md", in: scratch.path)
        _ = try FileOperations.createFile(named: "other.md", in: scratch.path)
        #expect(FileOperations.renameTarget(of: file, to: "other.md") == .failure(.exists(name: "other.md")))
        #expect(FileOperations.renameTarget(of: file, to: "sub/x.md") == .failure(.slashInRename))
        let renamed = try FileOperations.rename(file, to: "README.md")
        #expect(renamed == scratch.path + "/README.md")
        let names = try FileManager.default.contentsOfDirectory(atPath: scratch.path)
        #expect(names.contains("README.md") && !names.contains("readme.md"))
        let moved = try FileOperations.rename(renamed, to: "GUIDE.md")
        #expect(scratch.exists("GUIDE.md") && !scratch.exists("README.md") && moved.hasSuffix("/GUIDE.md"))
    }

    /// PR 17 review: on a case-sensitive volume the two names are two files.
    @Test func aCaseChangeNeverReplacesAnotherFile() throws {
        let scratch = try Scratch()
        func hdiutil(_ arguments: String...) throws -> Bool {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/hdiutil")
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        }
        let image = scratch.path + "/volume.dmg"
        let volume = scratch.path + "/volume"
        try #require(try hdiutil("create", "-size", "8m", "-fs", "HFSX", "-volname", "AIDeskCase", image))
        try #require(try hdiutil("attach", image, "-nobrowse", "-mountpoint", volume))
        defer { _ = try? hdiutil("detach", volume, "-force") }

        let lower = volume + "/readme.md"
        let upper = volume + "/README.md"
        try Data("first".utf8).write(to: URL(filePath: lower))
        try Data("second".utf8).write(to: URL(filePath: upper))
        #expect(FileOperations.renameTarget(of: lower, to: "README.md") == .failure(.exists(name: "README.md")))
        #expect(throws: FileProblem.self) { _ = try FileOperations.rename(lower, to: "README.md") }
        #expect(try String(contentsOfFile: lower, encoding: .utf8) == "first")
        #expect(try String(contentsOfFile: upper, encoding: .utf8) == "second")
        // Hard links of one file are two entries too: a rename of one over
        // the other would do nothing and report success.
        try FileManager.default.removeItem(atPath: upper)
        try FileManager.default.linkItem(atPath: lower, toPath: upper)
        #expect(FileOperations.renameTarget(of: lower, to: "README.md") == .failure(.exists(name: "README.md")))
        // With no other file there, the case changes.
        try FileManager.default.removeItem(atPath: upper)
        #expect(try FileOperations.rename(lower, to: "README.md") == upper)
        #expect(try String(contentsOfFile: upper, encoding: .utf8) == "first")
        #expect(!FileManager.default.fileExists(atPath: lower))
    }

    @Test func deleteGoesToTheTrashGiven() throws {
        let scratch = try Scratch()
        _ = try FileOperations.createFile(named: "Http/A.php", in: scratch.path)
        _ = try FileOperations.createFile(named: "Http/B.php", in: scratch.path)
        let folder = scratch.path + "/Http"
        #expect(FileOperations.itemCount(of: folder) == 2)
        #expect(FileOperations.itemCount(of: folder + "/A.php") == nil)
        let trash = scratch.path + "/.Trash-test"
        try FileManager.default.createDirectory(atPath: trash, withIntermediateDirectories: true)
        try FileOperations.moveToTrash(folder) { url in
            try FileManager.default.moveItem(atPath: url.path, toPath: trash + "/Http")
        }
        #expect(!scratch.exists("Http") && scratch.exists(".Trash-test/Http/A.php"))
        #expect(throws: FileProblem.self) { try FileOperations.moveToTrash(folder) { _ in } }
    }

    @Test func pathReferencesOfANestedRepository() throws {
        let scratch = try Scratch()
        _ = try FileOperations.createFolder(named: ".git", in: scratch.path)
        _ = try FileOperations.createFolder(named: "lumen-app/app", in: scratch.path)
        // A nested repository that is a worktree: `.git` is a file.
        _ = try FileOperations.createFile(named: "lumen-app/.git", in: scratch.path)
        let folder = scratch.path + "/lumen-app/app"
        let references = PathReferences(path: folder, isDirectory: true, projectRoot: scratch.path)
        #expect(
            references.items.map(\.title) == [
                "Absolute Path", "File Name", "Path from Project Root", "Path from Repository Root",
                "@Path for an Agent",
            ])
        #expect(references.items.map(\.value) == [folder, "app", "lumen-app/app", "app", "@lumen-app/app/"])
        let readme = try FileOperations.createFile(named: "README.md", in: scratch.path)
        let top = PathReferences(path: readme, isDirectory: false, projectRoot: scratch.path)
        #expect(top.items.map(\.value) == [readme, "README.md", "README.md", "README.md", "@README.md"])
    }
}
