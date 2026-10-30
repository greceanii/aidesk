import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The file tree's menu of phase 11 (the user's list before the beta day):
/// the workspace's folder as the first row, New File… / New Folder…, Rename…
/// with an open file's tab following it, Delete… to the Trash, and Copy
/// Path/Reference…. A test's Trash is a folder of its own.
@MainActor
@Suite(.serialized)
struct FileMenuTests {
    private func model() async throws -> (AppModel, URL, FileTree, String) {
        let model = AppModel()
        model.editorSettings.setAutosave(false)
        await model.loadProjects()
        let folder = try FileFixtures.project(named: "Menu")
        let project = model.addProject(directory: folder.path).id
        let session = try model.addResolvedSession(title: "menu shell", in: project) {
            FixtureLaunch.zsh("silent.sh", in: folder.path, run: $0)
        }
        let trash = folder.deletingLastPathComponent().appending(path: "Trash", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        model.trash = { url in
            try FileManager.default.moveItem(at: url, to: trash.appending(path: url.lastPathComponent))
        }
        model.activate(session)
        model.showFileTree()
        let tree = try #require(model.fileTree)
        return (model, folder, tree, trash.path)
    }

    private func cleanUp(_ model: AppModel, _ folder: URL) async {
        model.fileWatcher?.stop()
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    @Test func theFirstRowIsTheFolderAndClosesTheTree() async throws {
        let (model, folder, tree, _) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        #expect(await eventually { tree.rows.count > 3 })
        guard case .root(isExpanded: true) = tree.rows.first?.kind else {
            Issue.record("the first row is not the open root")
            return
        }
        #expect(tree.rows.dropFirst().allSatisfy { $0.depth >= 1 })
        tree.toggleRoot()
        #expect(tree.rows.count == 1)
        tree.toggleRoot()
        #expect(tree.rows.count > 3)
    }

    @Test func aNewFileOpensAndShowsInTheTree() async throws {
        let (model, folder, tree, _) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let app = LocalFileWorkspace.join(tree.root, "app")
        model.requestNewItem(folder: false, at: app, isDirectory: true)
        let request = try #require(model.shell.fileRequest)
        #expect(request.kind == .newFile && request.path == app)
        model.createItem(request, named: "Rules/Discount.php")
        let made = app + "/Rules/Discount.php"
        #expect(FileManager.default.fileExists(atPath: made))
        #expect(model.currentDocument?.key.canonicalPath == made)
        #expect(await eventually { tree.rows.contains { $0.id == made } })
        #expect(tree.selection == made)
        // The same name again is refused, nothing written over.
        model.createItem(request, named: "Rules/Discount.php")
        #expect(model.shell.fileActionProblem?.contains("already exists") == true)
    }

    @Test func aRenamedOpenFileKeepsItsTabAndText() async throws {
        let (model, folder, tree, _) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let readme = LocalFileWorkspace.join(tree.root, "README.md")
        let document = try #require(model.openFile(readme))
        #expect(await eventually { document.openedText != nil })
        model.renameItem(FileRequest(kind: .rename, path: readme, isDirectory: false), to: "GUIDE.md")
        let guide = LocalFileWorkspace.join(tree.root, "GUIDE.md")
        #expect(await eventually { model.currentDocument?.key.canonicalPath == guide })
        #expect(!FileManager.default.fileExists(atPath: readme))
        #expect(model.documents.tabs(of: document.key.workspace).map(\.key.canonicalPath) == [guide])
    }

    @Test func deleteMovesToTheTrashAndClosesTheOpenFile() async throws {
        let (model, folder, tree, trash) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let http = LocalFileWorkspace.join(tree.root, "app/Http")
        let files = try FileManager.default.subpathsOfDirectory(atPath: http).filter { !$0.hasSuffix("/") }
        let first = try #require(files.first { $0.hasSuffix(".php") })
        let document = try #require(model.openFile(LocalFileWorkspace.join(http, first)))
        #expect(await eventually { document.openedText != nil })
        model.requestDelete(http, isDirectory: true)
        let request = try #require(model.shell.fileRequest)
        #expect(request.kind == .delete && (request.itemCount ?? 0) > 0)
        model.trashItem(request)
        #expect(await eventually { !FileManager.default.fileExists(atPath: http) })
        #expect(FileManager.default.fileExists(atPath: trash + "/Http/" + first))
        #expect(await eventually { model.documents.tabs(of: document.key.workspace).isEmpty })
    }

    /// PR 17 review: the dialog promises the file is saved first, also with autosave off.
    @Test func deleteSavesTheOpenFileFirst() async throws {
        let (model, folder, tree, trash) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let readme = LocalFileWorkspace.join(tree.root, "README.md")
        let document = try #require(model.openFile(readme))
        #expect(await eventually { document.openedText != nil })
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "unsaved\n")
        #expect(document.isDirty)
        model.trashItem(FileRequest(kind: .delete, path: readme, isDirectory: false))
        #expect(await eventually { model.documents.documents[document.key] == nil })
        #expect(try String(contentsOfFile: trash + "/README.md", encoding: .utf8).hasPrefix("unsaved\n"))
        #expect(model.shell.fileActionProblem == nil)
    }

    /// PR 17 review: the Trash keeps only the disk's version, so text that
    /// could not be written keeps the file and its tab.
    @Test func deleteStopsAtAConflict() async throws {
        let (model, folder, tree, trash) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let readme = LocalFileWorkspace.join(tree.root, "README.md")
        let document = try #require(model.openFile(readme))
        #expect(await eventually { document.openedText != nil })
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "unsaved\n")
        #expect(document.isDirty)
        try Data("another program's\n".utf8).write(to: URL(filePath: readme), options: .atomic)
        await document.checkDisk()
        model.trashItem(FileRequest(kind: .delete, path: readme, isDirectory: false))
        #expect(await eventually { model.shell.fileActionProblem != nil })
        #expect(model.shell.fileActionProblem?.contains("could not be saved") == true)
        #expect(FileManager.default.fileExists(atPath: readme))
        #expect(!FileManager.default.fileExists(atPath: trash + "/README.md"))
        #expect(model.documents.documents[document.key] === document && document.isDirty)
    }

    @Test func copyReferencesFromTheProjectFolder() async throws {
        let (model, folder, tree, _) = try await model()
        defer { Task { await cleanUp(model, folder) } }
        let app = LocalFileWorkspace.join(tree.root, "app")
        let references = model.pathReferences(of: app, isDirectory: true)
        #expect(references.items.first { $0.title == "Path from Project Root" }?.value == "app")
        #expect(references.items.first { $0.title == "@Path for an Agent" }?.value == "@app/")
        #expect(references.items.first?.value == app)
    }
}
