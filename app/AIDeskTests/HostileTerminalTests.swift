import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// Phase 17: a program that prints what a malicious one would, in a real
/// terminal view, with what it gets back kept in a temporary folder.
@MainActor
@Suite(.serialized)
final class HostileTerminalTests {
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-t-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @Test func nothingAProgramPrintsComesBackAsInputOrReachesTheClipboard() async throws {
        let model = AppModel()
        let project = model.projects.add(directory: root.path)
        let out = root.path
        let clipboard = NSPasteboard.general.changeCount
        let started = ContinuousClock.now
        let item = try model.addResolvedSession(title: "Hostile", in: project.id, provider: .shell) { run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture("hostile/escape-sequences.sh"), out],
                workingDirectory: out, environment: FixtureLaunch.environment(for: run))
        }
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(
            await eventually(.seconds(30)) { terminal.text.contains("HOSTILE-DONE") },
            "shows: \(terminal.text.suffix(200))")
        #expect(started.duration(to: .now) < .seconds(30))

        let bytes = try Data(contentsOf: root.appending(path: "responses"))
        let answered = String(decoding: bytes, as: UTF8.self)
        // The control: the device report is always answered, so an empty file
        // would say the fixture read nothing, not that the terminal is safe.
        #expect(answered.contains("\u{1B}["), "the fixture read no answers")
        #expect(!answered.contains("INJECT"), "the terminal echoed what the program printed")
        #expect(!answered.contains("\r") && !answered.contains("\n"), "an answer pressed Enter")
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "title-ran").path))
        #expect(NSPasteboard.general.changeCount == clipboard, "the program changed the clipboard")
        #expect(item.title.unicodeScalars.count <= 200)
        await model.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }
}

/// Phase 17: a link in a project that points outside it.
@MainActor
@Suite(.serialized)
struct HostileLinkTests {
    /// SEC-05: nothing is written until the user says Edit Anyway.
    @Test func aLinkOutsideTheProjectIsReadOnlyUntilTheUserSaysSo() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appending(path: "project", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let outside = root.appending(path: "outside.txt")
        try "secret\n".write(to: outside, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: project.appending(path: "notes.txt"), withDestinationURL: outside)
        let canonical = try #require(LocalFileWorkspace.canonicalPath(project.path))
        let files = LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical)
        let store = DocumentStore()
        let document = store.open(canonical + "/notes.txt", in: files)
        #expect(await eventually { document.content == .text })
        #expect(document.leadsOutsideTheProject)
        #expect(!document.isEditable)
        #expect(document.readOnlyReason?.contains("outside the project") == true)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "changed ")
        _ = await document.save()
        #expect(try String(contentsOf: outside, encoding: .utf8) == "secret\n", "a guarded link was written")

        document.allowEditingOutsideTheProject()
        #expect(document.isEditable)
        _ = await document.save()
        #expect(try String(contentsOf: outside, encoding: .utf8) == "changed secret\n")
        #expect(
            (try FileManager.default.destinationOfSymbolicLink(atPath: project.appending(path: "notes.txt").path))
                == outside.path, "the link stays a link")
    }

    /// A project with `docs/notes.txt`, opened, and a folder outside it that
    /// holds a file of the same name.
    private func openedFile(
        autosave: Bool = false
    ) async throws -> (document: TextDocument, root: URL, project: URL, outside: URL) {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        let project = root.appending(path: "project", directoryHint: .isDirectory)
        let outside = root.appending(path: "outside", directoryHint: .isDirectory)
        for folder in [project.appending(path: "docs"), outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try "text\n".write(to: folder.appending(path: "notes.txt"), atomically: true, encoding: .utf8)
        }
        let canonical = try #require(LocalFileWorkspace.canonicalPath(project.path))
        let files = LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical)
        let document = DocumentStore().open(canonical + "/docs/notes.txt", in: files)
        #expect(await eventually { document.content == .text })
        #expect(document.isEditable)
        return (document, root, project, outside)
    }

    private func replaceDocs(in project: URL, withLinkTo target: URL) throws {
        let docs = project.appending(path: "docs")
        try FileManager.default.removeItem(at: docs)
        try FileManager.default.createSymbolicLink(at: docs, withDestinationURL: target)
    }

    /// SEC-05, after it was opened: a checkout or a program replaces a folder
    /// above the file with a link. The check says so at once.
    @Test func aFolderThatBecomesALinkOutsideGuardsAnOpenFile() async throws {
        let (document, root, project, outside) = try await openedFile()
        defer { try? FileManager.default.removeItem(at: root) }
        try replaceDocs(in: project, withLinkTo: outside)
        await document.checkDisk()
        #expect(document.leadsOutsideTheProject)
        #expect(document.isGuardedLink)
        #expect(!document.isEditable)
        #expect(document.offersEditAnyway)
        #expect(document.realPath.hasSuffix("/outside/notes.txt"))
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "typed ")
        _ = await document.save()
        let target = outside.appending(path: "notes.txt")
        #expect(try String(contentsOf: target, encoding: .utf8) == "text\n", "written through the new link")
        #expect(document.unwrittenReason.contains("link outside"))

        document.allowEditingOutsideTheProject()
        #expect(await document.save() == .saved)
        #expect(try String(contentsOf: target, encoding: .utf8) == "typed text\n")
    }

    /// No report of the watcher has to come first: a save looks by itself.
    @Test func aSaveRightAfterTheFolderChangedWritesNothingOutside() async throws {
        let (document, root, project, outside) = try await openedFile()
        defer { try? FileManager.default.removeItem(at: root) }
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "typed ")
        try replaceDocs(in: project, withLinkTo: outside)
        #expect(await document.save() == .notSaved)
        let target = outside.appending(path: "notes.txt")
        #expect(try String(contentsOf: target, encoding: .utf8) == "text\n", "written through the new link")
        #expect(document.isDirty, "the text is kept")
    }

    /// Edit Anyway is about the file it named, not about any file after it.
    @Test func editAnywayDoesNotFollowTheLinkElsewhere() async throws {
        let (document, root, project, outside) = try await openedFile()
        defer { try? FileManager.default.removeItem(at: root) }
        try replaceDocs(in: project, withLinkTo: outside)
        await document.checkDisk()
        document.allowEditingOutsideTheProject()
        #expect(document.isEditable)
        let other = root.appending(path: "other", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try "text\n".write(to: other.appending(path: "notes.txt"), atomically: true, encoding: .utf8)
        try replaceDocs(in: project, withLinkTo: other)
        await document.checkDisk()
        #expect(document.isGuardedLink)
    }

    /// The watcher reports the folder, and its files are what must be checked.
    @Test func aChangedFolderNamesTheOpenFilesBelowIt() async throws {
        let store = DocumentStore()
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let docs = root.appending(path: "docs/deep", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        try "text\n".write(to: docs.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        let canonical = try #require(LocalFileWorkspace.canonicalPath(root.path))
        let file = canonical + "/docs/deep/a.txt"
        store.open(file, in: LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical))
        #expect(store.openPaths(under: [canonical + "/docs"]) == [file])
        #expect(store.openPaths(under: [canonical + "/doc", file]).isEmpty)
    }

    /// There is nothing to edit in a binary file: no button that does nothing.
    @Test func aBinaryLinkOutsideOffersNoEditAnyway() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appending(path: "project", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let outside = root.appending(path: "outside.bin")
        try Data([0, 1, 2, 0, 3]).write(to: outside)
        try FileManager.default.createSymbolicLink(at: project.appending(path: "a.bin"), withDestinationURL: outside)
        let canonical = try #require(LocalFileWorkspace.canonicalPath(project.path))
        let document = DocumentStore().open(
            canonical + "/a.bin", in: LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical))
        #expect(!document.offersEditAnyway, "still being read")
        #expect(await eventually { document.content == .binary })
        #expect(document.isGuardedLink)
        #expect(!document.offersEditAnyway)
    }

    @Test func aLinkInsideTheProjectStaysEditable() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let target = root.appending(path: "shared.txt")
        try "shared\n".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: root.appending(path: "link.txt"), withDestinationURL: target)
        let canonical = try #require(LocalFileWorkspace.canonicalPath(root.path))
        let store = DocumentStore()
        let document = store.open(
            canonical + "/link.txt", in: LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical))
        #expect(await eventually { document.content == .text })
        #expect(!document.leadsOutsideTheProject)
        #expect(document.isEditable)
    }
}
