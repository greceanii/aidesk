import AIDeskCore
import AIDeskSyntax
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AIDesk

/// Phase 06 through the app's model: the tree follows the shown session,
/// documents are bound to their workspace, saving is atomic with a conflict
/// flow, the watcher touches only what is shown, paths go into the terminal
/// without Enter, and highlighting recolours with the theme without a parse.
@MainActor
@Suite(.serialized)
struct FilesTests {
    /// A model with one fixture project per name, each with a shell session
    /// in its folder. The caller removes `folders`.
    private func model(projects names: [String]) async throws -> (AppModel, [URL], [SessionItem]) {
        let model = AppModel()
        await model.loadProjects()
        var folders: [URL] = []
        var sessions: [SessionItem] = []
        for name in names {
            let folder = try FileFixtures.project(named: name)
            folders.append(folder)
            let project = model.addProject(directory: folder.path).id
            sessions.append(
                try model.addResolvedSession(title: "\(name) shell", in: project) {
                    FixtureLaunch.zsh("silent.sh", in: folder.path, run: $0)
                })
        }
        return (model, folders, sessions)
    }

    private func cleanUp(_ model: AppModel, _ folders: [URL]) async {
        model.fileWatcher?.stop()
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        for folder in folders { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
    }

    private func entry(_ tree: FileTree, _ relative: String) async -> FileEntry? {
        let path = LocalFileWorkspace.join(tree.root, relative)
        _ = await eventually { tree.rows.contains { $0.id == path } }
        guard case .entry(let entry, _, _) = tree.rows.first(where: { $0.id == path })?.kind else { return nil }
        return entry
    }

    // MARK: 06.1, 06.2

    @Test func theTreeIsTheShownSessionsFolderAndListsOnlyWhatIsOpened() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha", "Beta"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let alpha = try #require(model.fileTree)
        #expect(alpha.rootListing == nil, "nothing is listed before the tree is shown")
        model.showFileTree()
        #expect(alpha.root == LocalFileWorkspace.canonicalPath(folders[0].path))
        #expect(model.files?.workspace == sessions[0].session.workspaceID)
        #expect(await eventually { !alpha.rows.isEmpty })
        // Only the root was listed: nothing is loaded in bulk.
        #expect(Set(alpha.listings.keys) == [alpha.root])
        let vendor = try #require(await entry(alpha, "vendor"))
        #expect(vendor.isGenerated)
        alpha.toggle(vendor)
        #expect(await eventually { alpha.rows.contains { $0.id.hasSuffix("vendor/autoload.php") } })
        #expect(Set(alpha.listings.keys) == [alpha.root, vendor.path])
        // A link back into its branch is shown but never expanded.
        let app = try #require(await entry(alpha, "app"))
        alpha.toggle(app)
        let link = try #require(await entry(alpha, "app/project"))
        #expect(alpha.leadsBack(link))
        alpha.toggle(link)
        #expect(!alpha.isExpanded(link.path))

        // Another project: its own folder, the first one is not listed again.
        model.activate(sessions[1])
        let alphaListings = alpha.listingsStarted
        let beta = try #require(model.fileTree)
        model.showFileTree()
        #expect(beta.root == LocalFileWorkspace.canonicalPath(folders[1].path))
        #expect(await eventually { !beta.rows.isEmpty })
        try Data("x".utf8).write(to: folders[0].appending(path: "new.txt"))
        try await Task.sleep(for: .seconds(1))
        #expect(alpha.listingsStarted == alphaListings, "a project not shown is not listed or watched")
        #expect(model.fileWatcher?.watchedPaths == [beta.root])
        model.activate(sessions[0])
        #expect(model.fileTree === alpha)
        #expect(alpha.isExpanded(vendor.path), "the tree keeps what was open")
    }

    @Test func theTreeWorksFromTheKeyboard() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        model.showFileTree()
        let tree = try #require(model.fileTree)
        #expect(await eventually { tree.rows.contains { $0.id == LocalFileWorkspace.join(tree.root, "app") } })
        tree.moveSelection(by: 1)
        #expect(tree.selection == LocalFileWorkspace.join(tree.root, ".github"))
        tree.moveSelection(by: 1)
        let app = LocalFileWorkspace.join(tree.root, "app")
        #expect(tree.selection == app)
        #expect(tree.expandSelection() == nil)
        #expect(await eventually { tree.isExpanded(app) && tree.rows.contains { $0.id == app + "/Http" } })
        _ = tree.expandSelection()
        #expect(tree.selection == app + "/Http")
        tree.collapseSelection()
        #expect(tree.selection == app)
        tree.collapseSelection()
        #expect(!tree.isExpanded(app))
        // A file: Return gives its path to open.
        for _ in 0..<20 where tree.selection != LocalFileWorkspace.join(tree.root, "composer.json") {
            tree.moveSelection(by: 1)
        }
        #expect(tree.activateSelection() == LocalFileWorkspace.join(tree.root, "composer.json"))
    }

    @Test func aProjectWithUnsavedFilesStaysInTheList() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let project = try #require(model.selectedProjectID)
        let document = try #require(model.openFile(folders[0].appending(path: "README.md").path))
        #expect(await eventually { document.content == .text })
        document.startEditing()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "x")
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        #expect(await eventually { !sessions[0].isLive })
        #expect(model.unsavedDocuments(of: project).map(\.key) == [document.key])
        #expect(!model.removeProject(project))
        #expect(model.projects.project(project) != nil)
        await document.load()
        #expect(model.removeProject(project))
        #expect(model.documents.documents.isEmpty)
    }

    @Test func findFileSearchesOneWorkspaceWithoutGeneratedFolders() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha", "Beta"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        // The fixture was just written: let the watcher's first events pass.
        try await Task.sleep(for: .seconds(1))
        let search = try #require(model.fileSearch)
        #expect(search.indexState == .none, "no index before the user searches")
        search.query = "str"
        #expect(await eventually { if case .ready = search.indexState { true } else { false } })
        // `Str.php` is in vendor: skipped.
        #expect(!search.results.contains { $0.path.contains("vendor") })
        search.query = "billingcontroller"
        #expect(await eventually { search.results.first?.path == FileFixtures.controller })
        #expect(search.indexesBuilt == 1)
        // Beta's search is a different one and has built nothing.
        model.activate(sessions[1])
        #expect(model.fileSearch !== search)
        #expect(model.fileSearch?.indexesBuilt == 0)
        model.findFile()
        #expect(model.shell.sidePanelTab == .files)
        #expect(model.shell.fileSearchFocusRequest == 1)
    }

    // MARK: 06.3–06.5, 06.10

    @Test func aFileOpensReadOnlyAndSavesItsEncodingAndLineEndings() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let file = folders[0].appending(path: "notes.txt")
        try Data("one\r\ntwo\r\n".utf8).write(to: file)
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        #expect(!document.isEditing)
        #expect(document.format == TextFileFormat(encoding: .utf8, lineEnding: .crlf))
        #expect(model.documents.isEditorShown(for: model.files?.workspace))
        // Nothing changed: nothing is written.
        #expect(await document.save() == .notSaved)
        document.startEditing()
        #expect(document.isEditing)
        document.storage.replaceCharacters(in: NSRange(location: 10, length: 0), with: "three\n")
        #expect(document.isDirty)
        #expect(await document.save() == .saved)
        #expect(try Data(contentsOf: file) == Data("one\r\ntwo\r\nthree\r\n".utf8))
        #expect(!document.isDirty)
        // Read back from disk: the same text.
        await document.load()
        #expect(document.storage.string == "one\r\ntwo\r\nthree\r\n")
    }

    @Test func anExternalChangeIsAConflictNeverASilentOverwrite() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let file = folders[0].appending(path: "routes/api.php")
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        document.startEditing()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// mine\n")
        try Data("<?php // theirs\n".utf8).write(to: file)
        // The watcher reports it; the buffer keeps the user's text.
        #expect(await eventually { document.diskState == .changed })
        #expect(document.storage.string.hasPrefix("// mine"))
        #expect(await document.save() == .conflict)
        #expect(try String(contentsOf: file, encoding: .utf8) == "<?php // theirs\n")
        // Overwrite is an explicit choice.
        #expect(await document.overwrite() == .saved)
        #expect(try String(contentsOf: file, encoding: .utf8).hasPrefix("// mine"))
        #expect(document.diskState == .inSync)
    }

    @Test func anUnchangedBufferFollowsTheFile() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let file = folders[0].appending(path: "README.md")
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        try Data("# Changed elsewhere\n".utf8).write(to: file)
        #expect(await eventually { document.storage.string == "# Changed elsewhere\n" })
        #expect(document.diskState == .inSync)
    }

    @Test func deletedDeniedBinaryAndLargeFilesSayWhat() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let root = folders[0]
        // Deleted while open with changes: kept, saved again only on request.
        let deleted = try #require(model.openFile(root.appending(path: "deploy.sh").path))
        #expect(await eventually { deleted.content == .text })
        deleted.startEditing()
        deleted.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "# kept\n")
        try FileManager.default.removeItem(at: root.appending(path: "deploy.sh"))
        #expect(await eventually { deleted.diskState == .deleted })
        #expect(await deleted.save() == .conflict)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "deploy.sh").path))
        #expect(await deleted.saveRecreating() == .saved)
        #expect(try String(contentsOf: root.appending(path: "deploy.sh"), encoding: .utf8).hasPrefix("# kept"))

        let closed = root.appending(path: "closed.txt")
        try Data("secret".utf8).write(to: closed)
        chmod(closed.path, 0)
        defer { chmod(closed.path, 0o644) }
        let denied = try #require(model.openFile(closed.path))
        #expect(await eventually { if case .failed = denied.content { true } else { false } })
        #expect(denied.editingRefusal != nil)

        let binary = root.appending(path: "logo.png")
        try Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x00]).write(to: binary)
        let image = try #require(model.openFile(binary.path))
        #expect(await eventually { image.content == .binary })
        #expect(image.editingRefusal != nil)

        let large = root.appending(path: "dump.sql")
        try await Task.detached {
            try Data(repeating: UInt8(ascii: "a"), count: FileOpenPolicy.fullTextLimit + 10).write(to: large)
        }.value
        let preview = try #require(model.openFile(large.path))
        #expect(await eventually { preview.content == .text })
        #expect(preview.isTruncated)
        #expect(preview.storage.length == FileOpenPolicy.previewLimit)
        #expect(preview.editingRefusal != nil)
        preview.startEditing()
        #expect(!preview.isEditing)
    }

    // MARK: 06.4, 06.6

    @Test func theSameRelativePathInTwoWorkspacesIsTwoDocuments() async throws {
        let (model, folders, sessions) = try await model(projects: ["Shared", "Worktree"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let first = try #require(model.openFile(folders[0].appending(path: FileFixtures.controller).path))
        #expect(await eventually { first.content == .text })
        first.startEditing()
        first.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// shared\n")
        // Another environment: the dirty buffer stays bound to its own file.
        model.activate(sessions[1])
        #expect(model.currentDocument == nil)
        let second = try #require(model.openFile(folders[1].appending(path: FileFixtures.controller).path))
        #expect(second !== first)
        #expect(second.relativePath == first.relativePath)
        #expect(await eventually { second.content == .text })
        second.startEditing()
        second.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// worktree\n")
        #expect(await second.save() == .saved)
        let firstFile = try String(contentsOf: folders[0].appending(path: FileFixtures.controller), encoding: .utf8)
        #expect(!firstFile.contains("// worktree") && !firstFile.contains("// shared"))
        // Back: the first buffer is as it was, still unsaved.
        model.activate(sessions[0])
        #expect(model.currentDocument === first)
        #expect(first.isDirty)
        #expect(first.storage.string.hasPrefix("// shared"))
        #expect(model.documents.dirtyDocuments.map(\.key) == [first.key])
        #expect(await first.save() == .saved)
        let secondFile = try String(contentsOf: folders[1].appending(path: FileFixtures.controller), encoding: .utf8)
        #expect(secondFile.hasPrefix("// worktree"))
    }

    @Test func closingADirtyDocumentAsksFirst() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let document = try #require(model.openFile(folders[0].appending(path: "composer.json").path))
        #expect(await eventually { document.content == .text })
        document.startEditing()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: " ")
        model.requestClose(document)
        #expect(model.shell.closingDocument === document)
        #expect(model.documents.document(document.key) != nil)
        document.stopEditing()
        #expect(document.isEditing, "a dirty buffer stays in editing")
        model.closeDiscarding(document)
        #expect(model.documents.document(document.key) == nil)
        #expect(!model.documents.isEditorShown(for: model.files?.workspace))
    }

    // MARK: 06.8

    @Test func aWatcherStormListsTheShownFolderOnceInAWhile() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        model.showFileTree()
        let tree = try #require(model.fileTree)
        let storage = try #require(await entry(tree, "storage"))
        tree.toggle(storage)
        #expect(await eventually { tree.rows.contains { $0.id.hasSuffix("storage/logs") } })
        try await Task.sleep(for: .milliseconds(500))
        let listingsBefore = tree.listingsStarted
        let reportsBefore = model.fileChangeReports
        let burst = folders[0].appending(path: "storage/burst")
        // Written off the main thread, as another program would.
        try await Task.detached {
            try FileManager.default.createDirectory(at: burst, withIntermediateDirectories: true)
            for number in 0..<3000 {
                try Data("x".utf8).write(to: burst.appending(path: "file-\(number).log"))
            }
        }.value
        let expected = LocalFileWorkspace.join(tree.root, "storage/burst")
        #expect(await eventually { tree.rows.contains { $0.id == expected } })
        try await Task.sleep(for: .seconds(1))
        let reports = model.fileChangeReports - reportsBefore
        let listings = tree.listingsStarted - listingsBefore
        print("WATCHER-STORM 3000 files: \(reports) reports, \(listings) listings")
        // Coalesced: a handful of reports, and only `storage` is listed again
        // (the burst folder itself is not expanded).
        #expect(reports < 30)
        #expect(listings <= reports)
        #expect(!tree.rows.contains { $0.id.hasPrefix(expected + "/") })
    }

    // MARK: 06.9

    @Test func aPathGoesIntoTheTerminalWithoutEnter() async throws {
        let (model, folders, _) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        let project = try #require(model.selectedProjectID)
        let folder = folders[0]
        let item = try model.addResolvedSession(title: "keys", in: project) { run in
            ResolvedLaunch(
                executable: "/usr/bin/python3", arguments: ["-I", FixturePaths.fixture("keybytes.py")],
                workingDirectory: folder.path, environment: FixtureLaunch.environment(for: run))
        }
        model.activate(item)
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(await eventually { terminal.text.contains("KEYBYTES-READY") })
        #expect(model.pathTarget === item)
        model.insertPath(folder.appending(path: FileFixtures.controller).path, asMention: true)
        let mention = Array("@\(FileFixtures.controller) ".utf8).map { String(format: "%02x", $0) }.joined(
            separator: " ")
        #expect(await eventually { received(terminal).contains(mention) }, "got \(received(terminal))")
        #expect(!received(terminal).contains("0d") && !received(terminal).contains("0a"))
        #expect(AppModel.pathText("my file.php", asMention: false) == "my\\ file.php ")
        #expect(AppModel.pathText("my file.php", asMention: true) == "@\"my file.php\" ")
        #expect(AppModel.pathText("bad\nname", asMention: true) == "$'bad\\nname' ")
        model.runtime.write(Array("QUIT".utf8), to: item.run)
    }

    private func received(_ terminal: RunTerminal) -> String {
        terminal.lines.filter { $0.hasPrefix("RX ") }.map { String($0.dropFirst(3)) }.joined(separator: " ")
    }

    @Test func saveActsOnlyFromTheEditor() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let file = folders[0].appending(path: "composer.json")
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        document.startEditing()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: " ")
        model.shell.isEditorFocused = false
        model.saveFocusedDocument()
        try await Task.sleep(for: .milliseconds(300))
        #expect(document.isDirty, "Cmd+S from a terminal saves nothing")
        model.shell.isEditorFocused = true
        model.saveFocusedDocument()
        #expect(await eventually { !document.isDirty })
        #expect(try Data(contentsOf: file).first == UInt8(ascii: " "))
    }

    // MARK: 06.11

    /// The highlighting draws the token colours as dynamic temporary
    /// attributes: switching the window to dark draws the dark values, with
    /// no new parse and no change of the text or its undo history.
    @Test func aThemeSwitchRecoloursAnOpenFileWithoutAParse() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let document = try #require(model.openFile(folders[0].appending(path: FileFixtures.controller).path))
        #expect(await eventually { document.highlight == .ready })
        #expect(await !document.highlighterRanOnMainThread())
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 500), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = NSHostingView(
            rootView: CodeTextView(
                document: document, isEditable: false, highlightRevision: document.highlightRevision,
                highlight: document.highlight, onFocusChange: { _ in }))
        window.orderFront(nil)
        #expect(await eventually { findTextView(in: window.contentView) != nil })
        let textView = try #require(findTextView(in: window.contentView))
        let keyword = (document.storage.string as NSString).range(of: "final")
        let layoutManager = try #require(textView.layoutManager)
        func colour() -> NSColor? {
            layoutManager.temporaryAttribute(.foregroundColor, atCharacterIndex: keyword.location, effectiveRange: nil)
                as? NSColor
        }
        #expect(await eventually { colour() === DesignTokens.syntaxKeyword.nsColor })
        let parses = await document.parseCount()
        let text = document.storage.string
        let light = try pixels(of: textView)
        #expect(light.contains(DesignTokens.syntaxKeyword.light))
        #expect(!light.contains(DesignTokens.syntaxKeyword.dark))

        window.appearance = NSAppearance(named: .darkAqua)
        try await Task.sleep(for: .milliseconds(200))
        let dark = try pixels(of: textView)
        #expect(dark.contains(DesignTokens.syntaxKeyword.dark))
        #expect(!dark.contains(DesignTokens.syntaxKeyword.light))
        #expect(await document.parseCount() == parses)
        #expect(document.storage.string == text)
        #expect(colour() === DesignTokens.syntaxKeyword.nsColor)
        #expect(!document.undoManager.canUndo)
    }

    /// A document that is not shown drops its syntax tree (the memory of a
    /// large file); shown again, it is parsed and coloured again.
    @Test func aHiddenDocumentDropsItsTreeAndParsesWhenShown() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let document = try #require(model.openFile(folders[0].appending(path: FileFixtures.controller).path))
        #expect(await eventually { document.highlight == .ready })
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        func show() {
            window.contentView = NSHostingView(
                rootView: CodeTextView(
                    document: document, isEditable: false, highlightRevision: document.highlightRevision,
                    highlight: document.highlight, onFocusChange: { _ in }))
        }
        show()
        #expect(await eventually { findTextView(in: window.contentView) != nil })
        let parses = await document.parseCount()
        window.contentView = nil
        #expect(await eventually { document.highlight == .parsing })
        try await Task.sleep(for: .milliseconds(200))
        #expect(await !document.highlighterHasTree())
        show()
        #expect(await eventually { document.highlight == .ready })
        #expect(await document.highlighterHasTree())
        #expect(await document.parseCount() == parses + 1)
    }

    @Test func aFileAboveTheLimitIsShownPlainWithTheReason() async throws {
        let (model, folders, sessions) = try await model(projects: ["Alpha"])
        defer { Task { await cleanUp(model, folders) } }
        model.activate(sessions[0])
        let file = folders[0].appending(path: "big.json")
        try await Task.detached {
            let item = "{\"id\": 1, \"name\": \"payment\"},\n"
            let count = SyntaxHighlighter.sizeLimit / item.utf8.count + 10
            try Data(("[\n" + String(repeating: item, count: count) + "{}]\n").utf8).write(to: file)
        }.value
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        guard case .plain(let reason?) = document.highlight else {
            Issue.record("highlighted: \(document.highlight)")
            return
        }
        #expect(reason.hasPrefix("Not highlighted"))
        #expect(await document.parseCount() == 0)
    }

    private func findTextView(in view: NSView?) -> EditorTextView? {
        guard let view else { return nil }
        if let textView = view as? EditorTextView { return textView }
        for child in view.subviews {
            if let found = findTextView(in: child) { return found }
        }
        return nil
    }

    /// The view drawn into an sRGB bitmap, its bytes copied row by row.
    private func pixels(of view: NSView) throws -> Pixels {
        let rect = view.visibleRect
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: rect))
        view.cacheDisplay(in: rect, to: bitmap)
        let srgb = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
        let data = try #require(srgb.bitmapData)
        let rowLength = srgb.pixelsWide * srgb.samplesPerPixel
        var bytes: [UInt8] = []
        bytes.reserveCapacity(rowLength * srgb.pixelsHigh)
        for y in 0..<srgb.pixelsHigh {
            bytes.append(contentsOf: UnsafeBufferPointer(start: data + y * srgb.bytesPerRow, count: rowLength))
        }
        return Pixels(bytes: bytes, stride: srgb.samplesPerPixel)
    }

    struct Pixels {
        let bytes: [UInt8]
        let stride: Int

        /// Whether any pixel is within a few levels of `colour`.
        func contains(_ colour: RGBA) -> Bool {
            let target = [colour.red, colour.green, colour.blue].map { Int(($0 * 255).rounded()) }
            var index = 0
            while index + 2 < bytes.count {
                if abs(Int(bytes[index]) - target[0]) < 12 && abs(Int(bytes[index + 1]) - target[1]) < 12
                    && abs(Int(bytes[index + 2]) - target[2]) < 12
                {
                    return true
                }
                index += stride
            }
            return false
        }
    }
}
