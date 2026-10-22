import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// Drafts of an earlier launch whose file changed, is gone or is no longer
/// text, and drafts that cannot be written (phase 10, 10.7, ADR-013; the
/// review of PR 15). One document on a temporary folder, save as you type off.
@MainActor
@Suite(.serialized)
struct DraftRecoveryTests {
    private struct Fixture {
        let root: URL
        let files: LocalFileWorkspace
        let path: String
        let draft: EditorDraft
        let drafts: DraftStore
    }

    /// A file "original\n" and a draft of an earlier launch based on it.
    private func fixture(format: TextFileFormat? = nil) throws -> Fixture {
        let root = try FixturePaths.makeTemporaryDirectory(named: "draft-recovery")
        let files = LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: root.path)
        let path = files.root + "/file.txt"
        try Data("original\n".utf8).write(to: URL(filePath: path))
        let base = try files.read(path, limit: 1024)
        let draft = EditorDraft(
            workspace: files.workspace, canonicalPath: path, openedPath: path, text: "my unsaved text\n",
            base: base.version, digest: base.digest, format: format, savedAt: Date())
        return Fixture(
            root: root, files: files, path: path, draft: draft,
            drafts: DraftStore(folder: root.appending(path: "drafts")))
    }

    private func document(_ fixture: Fixture, draft: EditorDraft?) -> TextDocument {
        let document = TextDocument(
            key: DocumentKey(workspace: fixture.files.workspace, canonicalPath: fixture.path), openedPath: fixture.path,
            files: fixture.files)
        document.pendingDraft = draft
        document.settings = EditorSettings(store: nil)
        document.settings?.setAutosave(false)
        document.drafts = fixture.drafts
        document.draftInterval = .milliseconds(10)
        return document
    }

    private func contents(_ path: String) throws -> String { try String(contentsOfFile: path, encoding: .utf8) }

    /// Restore Changes over a file an agent changed is a conflict that an
    /// ordinary save, a check of the disk and the next launch all keep.
    @Test func aRestoredConflictIsNeverSavedOverTheOtherVersion() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("agent version\n".utf8).write(to: URL(filePath: fixture.path))
        let document = document(fixture, draft: fixture.draft)
        await document.load()
        #expect(document.recoveredDraft?.fileChanged == true)
        document.restoreDraft()
        #expect(document.diskState == .changed)
        await document.checkDisk()
        #expect(document.diskState == .changed, "the watcher's next report keeps the conflict")
        #expect(await document.save() == .conflict)
        #expect(!(await document.flush()))
        #expect(try contents(fixture.path) == "agent version\n")
        // The next launch's draft is still based on the version before the agent's.
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "more ")
        #expect(await eventually { document.draftWrites > 0 })
        await document.draftsWritten()
        let saved = try #require(fixture.drafts.all().first)
        let next = self.document(fixture, draft: saved)
        await next.load()
        #expect(next.recoveredDraft?.fileChanged == true)
        // Overwrite is the user's explicit choice.
        #expect(await document.overwrite() == .saved)
        #expect(try contents(fixture.path) == "more my unsaved text\n")
    }

    @Test func discardingARecoveredConflictShowsTheFileAndAllowsSaving() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("agent version\n".utf8).write(to: URL(filePath: fixture.path))
        let document = document(fixture, draft: fixture.draft)
        await document.load()
        document.discardDraft()
        #expect(document.storage.string == "agent version\n")
        #expect(!document.isDirty)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "mine ")
        #expect(await document.save() == .saved, "the file it shows is its base again")
        #expect(try contents(fixture.path) == "mine agent version\n")
    }

    /// A draft whose file was deleted before the launch is shown, can be
    /// written again in its file's format, or discarded.
    @Test func aDraftOfADeletedFileComesBackAndRecreatesIt() async throws {
        let format = TextFileFormat(encoding: .utf16LittleEndian, lineEnding: .lf)
        let fixture = try fixture(format: format)
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try FileManager.default.removeItem(atPath: fixture.path)
        let document = document(fixture, draft: fixture.draft)
        await document.load()
        #expect(document.content == .text)
        #expect(document.storage.string == fixture.draft.text)
        #expect(document.diskState == .deleted)
        #expect(document.isDirty)
        #expect(document.recoveredDraft?.fileChanged == true)
        document.restoreDraft()
        #expect(document.diskState == .deleted, "restoring keeps the file deleted")
        #expect(await document.saveRecreating() == .saved)
        let bytes = try Data(contentsOf: URL(filePath: fixture.path))
        #expect(bytes.starts(with: [0xFF, 0xFE]), "written again as UTF-16 LE")
        #expect(document.recoveredDraft == nil)
        #expect(!document.isDirty)
        await document.draftsWritten()
        #expect(fixture.drafts.all().isEmpty)
    }

    @Test func discardingTheDraftOfADeletedFileShowsItIsGone() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try fixture.drafts.write(fixture.draft)
        try FileManager.default.removeItem(atPath: fixture.path)
        let document = document(fixture, draft: fixture.draft)
        await document.load()
        document.discardDraft()
        #expect(await eventually { if case .failed = document.content { true } else { false } })
        #expect(!document.isDirty)
        await document.draftsWritten()
        #expect(fixture.drafts.all().isEmpty)
    }

    /// A file that became binary: the draft's text is shown as a conflict;
    /// Discard shows the file as it is.
    @Test func aDraftOfAFileThatIsNowBinaryIsShownAsAConflict() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data([0x00, 0x01, 0x02, 0x00]).write(to: URL(filePath: fixture.path))
        let document = document(fixture, draft: fixture.draft)
        await document.load()
        #expect(document.content == .text)
        #expect(document.storage.string == fixture.draft.text)
        document.restoreDraft()
        #expect(document.diskState == .changed)
        #expect(await document.save() == .conflict)
        #expect(try Data(contentsOf: URL(filePath: fixture.path)) == Data([0x00, 0x01, 0x02, 0x00]))
        let other = self.document(fixture, draft: fixture.draft)
        await other.load()
        other.discardDraft()
        #expect(await eventually { other.content == .binary })
        #expect(!other.isDirty)
    }

    /// A draft that cannot be written is said and counted apart from the
    /// drafts written; it is not retried in a loop.
    @Test func aDraftThatCannotBeWrittenIsSaid() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try FileManager.default.createDirectory(at: fixture.drafts.folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: fixture.drafts.folder.path)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o700], ofItemAtPath: fixture.drafts.folder.path)
        }
        let document = document(fixture, draft: nil)
        await document.load()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "unsaved ")
        #expect(await eventually { document.failedDraftWrites == 1 })
        await document.draftsWritten()
        #expect(document.draftWrites == 0)
        #expect(fixture.drafts.all().isEmpty)
        #expect(document.problem?.contains("recovery copy") == true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(document.failedDraftWrites == 1, "no retry loop")
    }

    /// Save as you type off: the unsaved changes go and the file is read
    /// again; what was saved with ⌘S stays, nothing is written.
    @Test func unsavedChangesAreDiscardedWithoutAWrite() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let document = document(fixture, draft: nil)
        await document.load()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "saved ")
        #expect(await document.save() == .saved)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "unsaved ")
        await document.load()
        #expect(document.storage.string == "saved original\n")
        #expect(!document.isDirty)
        #expect(document.writes == 1)
        #expect(try contents(fixture.path) == "saved original\n")
    }
}

/// The app's own saves and the watcher (10.11): another program's delete of
/// a file the app just saved is still a change of the folder.
@MainActor
@Suite(.serialized)
struct OwnWriteTests {
    @Test func aDeleteRightAfterAnAutosaveIsNotTakenForTheAppsOwnWrite() async throws {
        let folder = try FileFixtures.project(named: "Alpha")
        let model = AppModel()
        model.editorSettings.setAutosave(true)
        model.editorSettings.setDelay(1.0)
        defer {
            model.fileWatcher?.stop()
            try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
        }
        await model.loadProjects()
        let project = model.addProject(directory: folder.path).id
        model.selectProject(project)
        model.showFileTree()
        let tree = try #require(model.fileTree)
        #expect(await eventually { tree.rootListing != nil })
        try await Task.sleep(for: .seconds(1.5))
        let file = folder.appending(path: "README.md")
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "x")
        #expect(await eventually(.seconds(4)) { document.writes == 1 })
        #expect(model.documents.isOwnWrite(document.key.canonicalPath))
        let listings = tree.listingsStarted
        try FileManager.default.removeItem(at: file)
        #expect(!model.documents.isOwnWrite(document.key.canonicalPath))
        #expect(await eventually { tree.listingsStarted > listings }, "the folder is listed again")
        #expect(await eventually { !tree.rows.contains { $0.id.hasSuffix("/README.md") } })
    }
}
