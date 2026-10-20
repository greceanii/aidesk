import AIDeskCore
import AIDeskTestSupport
import Darwin
import Foundation
import Synchronization
import Testing

/// A temporary workspace folder for one test, removed afterwards.
private final class Folder {
    let url: URL
    var path: String { LocalFileWorkspace.canonicalPath(url.path) ?? url.path }

    init(_ name: String = "files") throws {
        url = try FixturePaths.makeTemporaryDirectory(named: name)
    }

    deinit {
        // Folders a test made unreadable get their permission back first.
        if let enumerator = FileManager.default.enumerator(atPath: url.path) {
            for case let relative as String in enumerator {
                chmod(url.appending(path: relative).path, 0o755)
            }
        }
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    func write(_ relative: String, _ text: String) throws -> String {
        try write(relative, Data(text.utf8))
    }

    @discardableResult
    func write(_ relative: String, _ data: Data) throws -> String {
        let file = url.appending(path: relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return LocalFileWorkspace.join(path, relative)
    }

    func mkdir(_ relative: String) throws {
        try FileManager.default.createDirectory(at: url.appending(path: relative), withIntermediateDirectories: true)
    }

    func link(_ relative: String, to destination: String) throws {
        try FileManager.default.createSymbolicLink(
            atPath: url.appending(path: relative).path, withDestinationPath: destination)
    }

    func contents(_ relative: String) throws -> Data {
        try Data(contentsOf: url.appending(path: relative))
    }

    func workspace() -> LocalFileWorkspace {
        LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: url.path)
    }
}

struct FileListingTests {
    @Test func directoriesComeFirstInFinderOrderAndGeneratedFoldersAreMarked() throws {
        let folder = try Folder()
        for name in ["file10.txt", "file2.txt", "B.php", "a.php", ".env", ".DS_Store"] { try folder.write(name, "x") }
        for name in ["src", "vendor", "node_modules", ".git", "Zeta"] { try folder.mkdir(name) }
        let entries = try folder.workspace().entries(in: folder.path)
        #expect(
            entries.map(\.name) == [
                ".git", "node_modules", "src", "vendor", "Zeta", ".env", "a.php", "B.php", "file2.txt", "file10.txt",
            ])
        #expect(entries.filter(\.isGenerated).map(\.name) == [".git", "node_modules", "vendor"])
        #expect(entries.first { $0.name == "src" }?.path == LocalFileWorkspace.join(folder.path, "src"))
    }

    @Test func symbolicLinksSayWhereTheyPointAndBrokenOnesAreNoFolders() throws {
        let folder = try Folder()
        try folder.write("real/inner.txt", "x")
        try folder.link("to-dir", to: "real")
        try folder.link("to-file", to: "real/inner.txt")
        try folder.link("broken", to: "missing")
        let entries = Dictionary(
            uniqueKeysWithValues: try folder.workspace().entries(in: folder.path).map { ($0.name, $0) })
        #expect(entries["to-dir"]?.kind == .directory)
        #expect(entries["to-dir"]?.isSymbolicLink == true)
        #expect(entries["to-dir"]?.target == LocalFileWorkspace.join(folder.path, "real"))
        #expect(entries["to-file"]?.kind == .file)
        #expect(entries["broken"]?.kind == .other)
        #expect(entries["broken"]?.target == nil)
    }

    @Test func anUnreadableOrMissingFolderIsAProblemNotAnEmptyList() throws {
        let folder = try Folder()
        try folder.mkdir("closed")
        chmod(folder.url.appending(path: "closed").path, 0)
        let workspace = folder.workspace()
        #expect(throws: FileProblem.denied(path: LocalFileWorkspace.join(folder.path, "closed"))) {
            try workspace.entries(in: LocalFileWorkspace.join(folder.path, "closed"))
        }
        #expect(throws: FileProblem.missing(path: LocalFileWorkspace.join(folder.path, "gone"))) {
            try workspace.entries(in: LocalFileWorkspace.join(folder.path, "gone"))
        }
    }

    @Test func aLinkBackIntoItsBranchIsACycle() {
        let branch = ["/p", "/p/src", "/p/src/a"]
        #expect(SymlinkCycle.isCycle(target: "/p", branch: branch))
        #expect(SymlinkCycle.isCycle(target: "/p/src", branch: branch))
        #expect(SymlinkCycle.isCycle(target: "/", branch: branch))
        #expect(!SymlinkCycle.isCycle(target: "/p/lib", branch: branch))
        #expect(!SymlinkCycle.isCycle(target: "/p/src/ab", branch: branch))
    }
}

struct FileReadWriteTests {
    @Test func aReadReturnsTheBytesTheVersionAndAtMostTheLimit() throws {
        let folder = try Folder()
        let path = try folder.write("a.txt", "hello world")
        let workspace = folder.workspace()
        let whole = try workspace.read(path, limit: 1024)
        #expect(whole.data == Data("hello world".utf8))
        #expect(!whole.isTruncated)
        #expect(whole.version.size == 11)
        #expect(whole.version == (try workspace.version(of: path)))
        let part = try workspace.read(path, limit: 5)
        #expect(part.data == Data("hello".utf8))
        #expect(part.isTruncated)
        #expect(throws: FileProblem.notAFile(path: folder.path)) { try workspace.read(folder.path, limit: 10) }
        #expect(try workspace.version(of: LocalFileWorkspace.join(folder.path, "none")) == nil)
    }

    @Test func aSaveReplacesTheFileAtomicallyAndKeepsItsPermissions() throws {
        let folder = try Folder()
        let path = try folder.write("script.sh", "echo one\n")
        chmod(path, 0o750)
        let workspace = folder.workspace()
        let read = try workspace.read(path, limit: 1024)
        let saved = try workspace.write(Data("echo two\n".utf8), to: path, expected: read.version, digest: read.digest)
        #expect(try folder.contents("script.sh") == Data("echo two\n".utf8))
        #expect(saved.inode != read.version.inode, "the file was replaced, not written in place")
        var info = stat()
        stat(path, &info)
        #expect(info.st_mode & 0o777 == 0o750)
        // No temporary file is left next to it.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["script.sh"])
    }

    @Test func anExternalChangeIsAConflictAndTheFileKeepsIt() throws {
        let folder = try Folder()
        let path = try folder.write("a.txt", "original")
        let workspace = folder.workspace()
        let read = try workspace.read(path, limit: 1024)
        try folder.write("a.txt", "changed by another program")
        #expect {
            try workspace.write(Data("mine".utf8), to: path, expected: read.version, digest: read.digest)
        } throws: { error in
            guard case FileProblem.changedOnDisk(let current) = error else { return false }
            return current?.size == 26
        }
        #expect(try folder.contents("a.txt") == Data("changed by another program".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["a.txt"])
    }

    @Test func theSameBytesUnderANewDateAreNoConflict() throws {
        let folder = try Folder()
        let path = try folder.write("a.txt", "same")
        let workspace = folder.workspace()
        let read = try workspace.read(path, limit: 1024)
        // A tool rewrites the same content: new inode and date.
        try folder.write("a.txt", "same")
        let saved = try workspace.write(Data("mine".utf8), to: path, expected: read.version, digest: read.digest)
        #expect(saved.size == 4)
        #expect(try folder.contents("a.txt") == Data("mine".utf8))
    }

    @Test func aDeletedFileIsReportedAndNotRecreatedSilently() throws {
        let folder = try Folder()
        let path = try folder.write("a.txt", "x")
        let workspace = folder.workspace()
        let read = try workspace.read(path, limit: 1024)
        try FileManager.default.removeItem(atPath: path)
        #expect(throws: FileProblem.missing(path: path)) {
            try workspace.write(Data("y".utf8), to: path, expected: read.version, digest: read.digest)
        }
        #expect(!FileManager.default.fileExists(atPath: path))
        // Recreating is an explicit choice: no expected version, and the file must not exist.
        _ = try workspace.write(Data("y".utf8), to: path, expected: nil, digest: nil)
        #expect(try folder.contents("a.txt") == Data("y".utf8))
        #expect(throws: FileProblem.changedOnDisk(current: try workspace.version(of: path))) {
            try workspace.write(Data("z".utf8), to: path, expected: nil, digest: nil)
        }
    }

    @Test func aDeniedSaveLeavesTheOriginalAndNoTemporaryFile() throws {
        let folder = try Folder()
        let path = try folder.write("locked/a.txt", "original")
        let workspace = folder.workspace()
        let read = try workspace.read(path, limit: 1024)
        chmod(folder.url.appending(path: "locked").path, 0o555)
        #expect(throws: FileProblem.denied(path: LocalFileWorkspace.join(folder.path, "locked"))) {
            try workspace.write(Data("mine".utf8), to: path, expected: read.version, digest: read.digest)
        }
        chmod(folder.url.appending(path: "locked").path, 0o755)
        #expect(try folder.contents("locked/a.txt") == Data("original".utf8))
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: LocalFileWorkspace.join(folder.path, "locked")) == [
                "a.txt"
            ])
    }

    @Test func savingTheCanonicalPathOfALinkKeepsTheLink() throws {
        let folder = try Folder()
        try folder.write("real.txt", "one")
        try folder.link("alias.txt", to: "real.txt")
        let workspace = folder.workspace()
        let canonical = try #require(
            LocalFileWorkspace.canonicalPath(LocalFileWorkspace.join(folder.path, "alias.txt")))
        #expect(canonical == LocalFileWorkspace.join(folder.path, "real.txt"))
        let read = try workspace.read(canonical, limit: 1024)
        _ = try workspace.write(Data("two".utf8), to: canonical, expected: read.version, digest: read.digest)
        let attributes = try FileManager.default.attributesOfItem(
            atPath: LocalFileWorkspace.join(folder.path, "alias.txt"))
        #expect(attributes[.type] as? FileAttributeType == .typeSymbolicLink)
        #expect(try folder.contents("alias.txt") == Data("two".utf8))
    }

    /// PR 9 review: opening a named pipe waited for a program to write into
    /// it, holding a thread for good.
    @Test func aPipeIsRefusedWithoutWaitingForAWriter() throws {
        let folder = try Folder()
        let path = LocalFileWorkspace.join(folder.path, "queue.pipe")
        #expect(mkfifo(path, 0o644) == 0)
        let workspace = folder.workspace()
        let outcome = Mutex<FileProblem?>(nil)
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            do throws(FileProblem) {
                _ = try workspace.read(path, limit: 1024)
            } catch {
                outcome.withLock { $0 = error }
            }
            done.signal()
        }
        if done.wait(timeout: .now() + 2) == .timedOut {
            Issue.record("the read waited for a writer")
            // A writer opens and closes the pipe: the blocked read goes on.
            close(open(path, O_WRONLY | O_NONBLOCK))
            done.wait()
        }
        #expect(outcome.withLock { $0 } == .notAFile(path: path))
    }

    @Test func pathsAreCanonicalAndRelativeToTheRoot() throws {
        let folder = try Folder()
        // `/var` is a link to `/private/var` on macOS: the root is canonical.
        let workspace = LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: folder.url.path)
        #expect(workspace.root == folder.path)
        #expect(
            LocalFileWorkspace.relativePath(LocalFileWorkspace.join(workspace.root, "src/a.php"), in: workspace.root)
                == "src/a.php")
        #expect(LocalFileWorkspace.relativePath("/elsewhere/a.php", in: workspace.root) == nil)
        #expect(LocalFileWorkspace.relativePath(workspace.root + "-other/a.php", in: workspace.root) == nil)
    }
}

struct TextFileCodingTests {
    private func roundTrip(_ data: Data) throws -> (String, TextFileFormat, Data) {
        guard case .text(let text, let format) = TextFileCoding.decode(data) else {
            Issue.record("not text")
            return ("", TextFileFormat(encoding: .utf8, lineEnding: .none), Data())
        }
        return (text, format, try TextFileCoding.encode(text, as: format))
    }

    @Test func anUneditedFileSavesToTheSameBytes() throws {
        let samples: [Data] = [
            Data("<?php\necho 'привет 👋';\n".utf8),
            Data([0xEF, 0xBB, 0xBF]) + Data("bom\r\nline\r\n".utf8),
            Data([0xFF, 0xFE]) + "utf-16 le\r\nтекст".data(using: .utf16LittleEndian)!,
            Data([0xFE, 0xFF]) + "utf-16 be\n".data(using: .utf16BigEndian)!,
            Data("mixed\r\nlines\nhere\r".utf8),
            Data("classic\rmac\r".utf8),
            Data("no newline".utf8),
            Data(),
            // Windows-1251 Cyrillic: not UTF-8.
            Data([0xEF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2, 0x0D, 0x0A]),
        ]
        for sample in samples {
            let (_, _, encoded) = try roundTrip(sample)
            #expect(encoded == sample)
        }
    }

    @Test func theFormatNamesTheEncodingAndTheLineEndings() throws {
        #expect(try roundTrip(Data("a\nb\n".utf8)).1 == TextFileFormat(encoding: .utf8, lineEnding: .lf))
        #expect(try roundTrip(Data("a\r\nb\r\n".utf8)).1 == TextFileFormat(encoding: .utf8, lineEnding: .crlf))
        #expect(try roundTrip(Data("a\rb".utf8)).1.lineEnding == .cr)
        #expect(try roundTrip(Data("a\r\nb\n".utf8)).1.lineEnding == .mixed)
        #expect(try roundTrip(Data("a".utf8)).1.lineEnding == .none)
        let unknown = try roundTrip(Data([0xEF, 0xF0, 0x0A])).1
        #expect(unknown.encoding == .unknown8Bit)
        #expect(!unknown.isEditable)
        #expect(TextFileFormat(encoding: .utf8WithBOM, lineEnding: .crlf).displayName == "UTF-8 with BOM · CRLF")
    }

    @Test func aTypedLineBreakTakesTheFilesLineEnding() throws {
        let format = TextFileFormat(encoding: .utf8, lineEnding: .crlf)
        // "one\r\n" was in the file; the user typed "two\n".
        #expect(try TextFileCoding.encode("one\r\ntwo\n", as: format) == Data("one\r\ntwo\r\n".utf8))
        #expect(
            try TextFileCoding.encode("a\nb", as: TextFileFormat(encoding: .utf8, lineEnding: .cr)) == Data("a\rb".utf8)
        )
        #expect(
            try TextFileCoding.encode("a\r\nb\n", as: TextFileFormat(encoding: .utf8, lineEnding: .mixed))
                == Data("a\r\nb\n".utf8))
        let utf16 = try TextFileCoding.encode(
            "x\ny", as: TextFileFormat(encoding: .utf16LittleEndian, lineEnding: .crlf))
        #expect(utf16 == Data([0xFF, 0xFE]) + "x\r\ny".data(using: .utf16LittleEndian)!)
    }

    /// PR 9 review: in a CR file a `\n` typed or pasted right after a `\r`
    /// was kept as a CRLF pair (the text view shows one line break there),
    /// and the file was saved with mixed line endings.
    @Test func aCRFileSavesEveryLineBreakAsCR() throws {
        let format = TextFileFormat(encoding: .utf8, lineEnding: .cr)
        // "one\rtwo\r" was in the file; "\n" came after its first "\r", and
        // a pasted "x\r\ny" with it.
        #expect(try TextFileCoding.encode("one\r\ntwo\rx\r\ny\r", as: format) == Data("one\rtwo\rx\ry\r".utf8))
        #expect(try TextFileCoding.encode("a\r\n\nb", as: format) == Data("a\r\rb".utf8))
        let saved = try TextFileCoding.encode("one\r\rtwo\n", as: format)
        guard case .text(_, let reopened) = TextFileCoding.decode(saved) else {
            Issue.record("not text")
            return
        }
        #expect(reopened.lineEnding == .cr)
    }

    @Test func aNulByteMeansBinaryAndOddUTF16IsNotText() {
        #expect(TextFileCoding.decode(Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x01])) == .binary)
        #expect(TextFileCoding.decode(Data([0xFF, 0xFE, 0x41])) == .binary)
    }

    @Test func textTheEncodingCannotHoldIsRefused() {
        #expect(throws: FileProblem.unencodable(encoding: "ISO Latin 1")) {
            try TextFileCoding.encode("emoji 👋", as: TextFileFormat(encoding: .unknown8Bit, lineEnding: .lf))
        }
    }
}

struct FileSearchTests {
    @Test func theIndexSkipsGeneratedFoldersAndLinksToFoldersButKeepsLinkedFiles() throws {
        let folder = try Folder()
        try folder.write("src/Http/BillingController.php", "x")
        try folder.write("src/billing.js", "x")
        try folder.write("vendor/laravel/framework/Billing.php", "x")
        try folder.write("node_modules/billing/index.js", "x")
        try folder.write(".git/HEAD", "x")
        try folder.write(".env", "x")
        try folder.link("src/loop", to: "..")
        try folder.link("linked.php", to: "src/billing.js")
        let index = try FileSearchIndex.build(root: folder.path)
        #expect(Set(index.paths) == ["src/Http/BillingController.php", "src/billing.js", ".env", "linked.php"])
        #expect(index.isComplete)
    }

    @Test func theLimitStopsTheWalkAndSaysSo() throws {
        let folder = try Folder()
        for number in 0..<50 { try folder.write("f\(number).txt", "x") }
        let index = try FileSearchIndex.build(root: folder.path, limit: 10)
        #expect(index.paths.count == 10)
        #expect(!index.isComplete)
    }

    @Test func aCancelledWalkStops() throws {
        let folder = try Folder()
        try folder.write("a/b.txt", "x")
        #expect(throws: FileProblem.failed(path: folder.path, reason: "cancelled")) {
            try FileSearchIndex.build(root: folder.path, isCancelled: { true })
        }
    }

    @Test func unreadableFoldersAreCountedAndSkipped() throws {
        let folder = try Folder()
        try folder.write("open/a.txt", "x")
        try folder.write("closed/b.txt", "x")
        chmod(folder.url.appending(path: "closed").path, 0)
        let index = try FileSearchIndex.build(root: folder.path)
        #expect(index.paths == ["open/a.txt"])
        #expect(index.unreadableDirectories == 1)
    }

    @Test func fileNamesRankAbovePathsAndLettersInOrder() throws {
        let folder = try Folder()
        let paths = [
            "app/Http/Controllers/BillingController.php", "app/Billing/Invoice.php", "tests/BillingControllerTest.php",
            "config/billing.php", "routes/api.php", "app/Models/BankCtl.php",
        ]
        for path in paths { try folder.write(path, "x") }
        let index = try FileSearchIndex.build(root: folder.path)
        #expect(index.search("billing.php").first?.path == "config/billing.php")
        #expect(
            index.search("BillingController").map(\.path).prefix(2) == [
                "app/Http/Controllers/BillingController.php", "tests/BillingControllerTest.php",
            ])
        // A folder name matches through the path, below file names.
        #expect(index.search("billing").last?.path == "app/Billing/Invoice.php")
        // Letters in order with gaps.
        #expect(index.search("bctl").map(\.path).contains("app/Http/Controllers/BillingController.php"))
        // Every word must match.
        #expect(index.search("http billing").map(\.path) == ["app/Http/Controllers/BillingController.php"])
        #expect(index.search("controllers/billing").map(\.path) == ["app/Http/Controllers/BillingController.php"])
        #expect(index.search("zzz").isEmpty)
        #expect(index.search("  ").isEmpty)
    }
}

struct FileChangeBatchTests {
    @Test func aStormInOneFolderReadsThatFolderOnce() {
        let paths = (0..<10_000).map { "/p/src/generated-\($0).php" }
        let batch = FileChangeBatch.make(
            changedPaths: paths, mustRescan: false, listed: ["/p", "/p/src", "/p/lib"], documents: ["/p/lib/a.php"])
        #expect(batch.directories == ["/p/src"])
        #expect(batch.documents.isEmpty)
        #expect(batch.searchIndexIsStale)
    }

    @Test func onlyListedFoldersAndOpenDocumentsAreTouched() {
        let batch = FileChangeBatch.make(
            changedPaths: ["/p/vendor/x/y.php", "/p/lib/a.php", "/p/new-folder", "/other/project/z.php"],
            mustRescan: false, listed: ["/p", "/p/lib"], documents: ["/p/lib/a.php", "/p/docs/b.md"])
        #expect(batch.directories == ["/p", "/p/lib"])
        #expect(batch.documents == ["/p/lib/a.php"])
    }

    @Test func aChangedFolderChecksTheDocumentsInIt() {
        let batch = FileChangeBatch.make(
            changedPaths: ["/p/docs"], mustRescan: false, listed: [], documents: ["/p/docs/b.md", "/p/c.md"])
        #expect(batch.documents == ["/p/docs/b.md"])
    }

    /// PR 9 review: a renamed folder checked only the documents right in it.
    @Test func aRenamedFolderChecksEveryDocumentBelowIt() {
        let batch = FileChangeBatch.make(
            changedPaths: ["/p/src", "/p/src-old"], mustRescan: false, listed: [],
            documents: ["/p/src/Billing/Invoice.php", "/p/src/a.php", "/p/srcx/b.php", "/p/c.php"])
        #expect(batch.documents == ["/p/src/Billing/Invoice.php", "/p/src/a.php"])
    }

    /// PR 9 review: every report dropped the search's index, so an agent
    /// writing a log or running `git status` rebuilt it again and again.
    @Test func onlyANameChangeTheSearchCanSeeDropsItsIndex() {
        func stale(_ paths: [String], namesChanged: Set<String>) -> Bool {
            FileChangeBatch.make(
                changedPaths: paths, namesChanged: namesChanged, mustRescan: false, listed: ["/p"], documents: [],
                searchRoot: "/p"
            ).searchIndexIsStale
        }
        // The content of a file changed: its name is still in the index.
        #expect(!stale(["/p/storage/logs/app.log"], namesChanged: []))
        // Created, removed or renamed inside generated folders: not indexed.
        #expect(
            !stale(["/p/.git/index", "/p/.git/index.lock"], namesChanged: ["/p/.git/index", "/p/.git/index.lock"]))
        #expect(!stale(["/p/node_modules/x/a.js"], namesChanged: ["/p/node_modules/x/a.js"]))
        // Outside the searched folder.
        #expect(!stale(["/other/a.php"], namesChanged: ["/other/a.php"]))
        #expect(!stale(["/p-old/a.php"], namesChanged: ["/p-old/a.php"]))
        // A file the search lists was created, removed or renamed.
        #expect(stale(["/p/src/a.php"], namesChanged: ["/p/src/a.php"]))
        #expect(stale(["/p/build.gradle"], namesChanged: ["/p/build.gradle"]))
        #expect(stale(["/p"], namesChanged: ["/p"]))
        // Dropped events: anything may have changed.
        #expect(
            FileChangeBatch.make(
                changedPaths: [], namesChanged: [], mustRescan: true, listed: [], documents: [], searchRoot: "/p"
            ).searchIndexIsStale)
    }

    @Test func droppedEventsCheckEverything() {
        let batch = FileChangeBatch.make(
            changedPaths: [], mustRescan: true, listed: ["/p", "/p/a"], documents: ["/p/x"])
        #expect(batch.directories == ["/p", "/p/a"])
        #expect(batch.documents == ["/p/x"])
        #expect(FileChangeBatch().isEmpty)
    }
}
