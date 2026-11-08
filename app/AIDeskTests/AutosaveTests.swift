import AIDeskCore
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AIDesk

/// Save as you type (phase 10, 10.11) and drafts (10.7), through the app's
/// model on fixture projects in temporary folders (ADR-013).
@MainActor
@Suite(.serialized)
struct AutosaveTests {
    /// A model with one fixture project and a shell session in it; drafts
    /// go to `data` when given. The caller removes the folders.
    private func model(
        delay: Double = 1.0, store: any SessionStore = InMemorySessionStore(), data: URL? = nil,
        folder: URL? = nil
    ) async throws -> (AppModel, URL, SessionItem) {
        let paths = data.map { AppPaths(root: $0, caches: $0.appending(path: "Caches")) }
        let model = AppModel(store: store, recordings: paths)
        model.editorSettings.setAutosave(true)
        model.editorSettings.setDelay(delay)
        await model.loadProjects()
        let folder = try folder ?? FileFixtures.project(named: "Alpha")
        let project =
            model.projects.projects.first { $0.rootPath == folder.path }?.id
            ?? model.addProject(directory: folder.path).id
        let session = try model.addResolvedSession(title: "shell", in: project) {
            FixtureLaunch.zsh("silent.sh", in: folder.path, run: $0)
        }
        model.activate(session)
        return (model, folder, session)
    }

    private func cleanUp(_ model: AppModel, _ folders: [URL]) async {
        model.fileWatcher?.stop()
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        for folder in folders { try? FileManager.default.removeItem(at: folder) }
    }

    private func type(_ text: String, into document: TextDocument, at location: Int = 0) {
        document.storage.replaceCharacters(in: NSRange(location: location, length: 0), with: text)
    }

    private func contents(_ file: URL) throws -> String { try String(contentsOf: file, encoding: .utf8) }

    @Test func aPauseInTypingWritesTheFileOnceKeepingItsFormatAndUndo() async throws {
        let (model, folder, _) = try await model(delay: 1.0)
        defer { Task { await cleanUp(model, [folder.deletingLastPathComponent()]) } }
        let file = folder.appending(path: "notes.txt")
        try Data("one\r\ntwo\r\n".utf8).write(to: file)
        chmod(file.path, 0o640)
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        #expect(document.isEditable)
        // Typed in bursts shorter than the pause: one write after the last.
        for index in 0..<5 {
            type("x", into: document, at: 3 + index)
            try await Task.sleep(for: .milliseconds(150))
        }
        #expect(document.writes == 0, "nothing is written while typing goes on")
        #expect(await eventually(.seconds(4)) { document.writes == 1 })
        #expect(try Data(contentsOf: file) == Data("onexxxxx\r\ntwo\r\n".utf8))
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o640)
        #expect(!document.isDirty)
        #expect(document.savedAt != nil)
        // The own write reloads nothing: no second write, the text as typed.
        try await Task.sleep(for: .seconds(1.5))
        #expect(document.writes == 1)
        #expect(document.storage.string == "onexxxxx\r\ntwo\r\n")
        // A buffer typed back to what is on disk writes nothing.
        type("y", into: document)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 1), with: "")
        try await Task.sleep(for: .seconds(1.6))
        #expect(document.writes == 1)
    }

    /// ⌘Z goes back across autosaves while the file is open; the undo is
    /// saved as any edit.
    @Test func undoReachesAcrossAutosaves() async throws {
        let (model, folder, _) = try await model(delay: 1.0)
        defer { Task { await cleanUp(model, [folder.deletingLastPathComponent()]) } }
        let file = folder.appending(path: "README.md")
        let original = try contents(file)
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(
            rootView: CodeTextView(
                document: document, isEditable: document.isEditable, highlightRevision: document.highlightRevision,
                highlight: document.highlight, findRevision: 0, reveal: nil, onFocusChange: { _ in }))
        #expect(await eventually { textView(in: window.contentView) != nil })
        let text = try #require(textView(in: window.contentView))
        text.setSelectedRange(NSRange(location: 0, length: 0))
        text.insertText("# typed\n", replacementRange: text.selectedRange())
        #expect(await eventually(.seconds(4)) { document.writes == 1 })
        #expect(try contents(file).hasPrefix("# typed\n"))
        #expect(document.undoManager.canUndo, "an autosave keeps the undo history")
        document.undoManager.undo()
        #expect(document.storage.string == original)
        #expect(await eventually(.seconds(4)) { document.writes == 2 })
        #expect(try contents(file) == original)
    }

    private func textView(in view: NSView?) -> EditorTextView? {
        guard let view else { return nil }
        if let found = view as? EditorTextView { return found }
        return view.subviews.lazy.compactMap { textView(in: $0) }.first
    }

    @Test func theFocusLeavingAFileSwitchAndACloseWriteAtOnce() async throws {
        let (model, folder, _) = try await model(delay: 2.0)
        defer { Task { await cleanUp(model, [folder.deletingLastPathComponent()]) } }
        let readme = folder.appending(path: "README.md")
        let composer = folder.appending(path: "composer.json")
        let first = try #require(model.openFile(readme.path))
        #expect(await eventually { first.content == .text })
        type("a", into: first)
        model.editorFocusChanged(false, document: first)
        #expect(await eventually(.seconds(1)) { first.writes == 1 }, "the focus left: written before the pause")
        type("b", into: first)
        let second = try #require(model.openFile(composer.path))
        #expect(await eventually(.seconds(1)) { first.writes == 2 }, "another file shown: the first is written")
        #expect(try contents(readme).hasPrefix("ba"))
        #expect(await eventually { second.content == .text })
        type(" ", into: second)
        model.requestClose(second)
        #expect(await eventually(.seconds(1)) { model.documents.document(second.key) == nil })
        #expect(model.shell.closingDocument == nil, "a written file closes without a question")
        #expect(try Data(contentsOf: composer).first == UInt8(ascii: " "))
        // The window closing and Quit write what waits.
        type("c", into: first)
        await model.documents.flushAll()
        #expect(try contents(readme).hasPrefix("cba"))
    }

    /// An agent's change on disk is never written over: the conflict, the
    /// autosave of that file paused, the user's text kept.
    @Test func aFileAnAgentChangedIsNeverOverwritten() async throws {
        let (model, folder, _) = try await model(delay: 1.0)
        defer { Task { await cleanUp(model, [folder.deletingLastPathComponent()]) } }
        let file = folder.appending(path: "routes/api.php")
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        type("// mine\n", into: document)
        try Data("<?php // the agent's\n".utf8).write(to: file)
        #expect(await eventually { document.diskState == .changed })
        type("// more\n", into: document)
        await model.documents.flushAll()
        try await Task.sleep(for: .seconds(1.5))
        #expect(try contents(file) == "<?php // the agent's\n")
        #expect(document.writes == 0)
        #expect(document.storage.string.hasPrefix("// more\n// mine\n"))
        #expect(document.unwrittenReason == "the file changed on disk")
        // Quit and close ask about it (the flush cannot write it).
        #expect(!(await document.flush()))
        // The user's explicit choice.
        #expect(await document.overwrite() == .saved)
        #expect(try contents(file).hasPrefix("// more\n// mine\n"))
    }

    /// A write that fails is shown and not retried in a loop; the text
    /// stays in the buffer and in its draft.
    @Test func aDeniedWriteIsShownOnceAndKeptAsADraft() async throws {
        let data = try FileFixtures.project(named: "data").deletingLastPathComponent()
        let (model, folder, _) = try await model(delay: 1.0, data: data)
        let src = folder.appending(path: "src")
        defer {
            chmod(src.path, 0o755)
            Task { await cleanUp(model, [folder.deletingLastPathComponent(), data]) }
        }
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        let file = src.appending(path: "a.php")
        try Data("<?php\n".utf8).write(to: file)
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        chmod(src.path, 0o555)
        type("// typed\n", into: document)
        #expect(await eventually(.seconds(4)) { document.failedWrites == 1 })
        #expect(document.problem?.contains("permission") == true)
        try await Task.sleep(for: .seconds(2.5))
        #expect(document.failedWrites == 1, "no retry loop")
        await document.draftsWritten()
        let drafts = DraftStore(folder: data.appending(path: "drafts")).all()
        #expect(drafts.map(\.text) == ["// typed\n<?php\n"])
        // The next edit tries once more; with the folder writable it saves and the draft goes.
        chmod(src.path, 0o755)
        type(" ", into: document)
        #expect(await eventually(.seconds(4)) { document.writes == 1 })
        await document.draftsWritten()
        #expect(DraftStore(folder: data.appending(path: "drafts")).all().isEmpty)
        #expect(document.problem == nil)
    }

    @Test func revertToTheOpenedVersionPutsBackTheTextAtOpening() async throws {
        let (model, folder, _) = try await model(delay: 1.0)
        defer { Task { await cleanUp(model, [folder.deletingLastPathComponent()]) } }
        let file = folder.appending(path: "README.md")
        let original = try contents(file)
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        type("# one\n", into: document)
        #expect(await eventually(.seconds(4)) { document.writes == 1 })
        type("# two\n", into: document)
        #expect(await eventually(.seconds(4)) { document.writes == 2 })
        await document.revertToOpened()
        #expect(try contents(file) == original)
        #expect(document.storage.string == original)
        #expect(!document.isDirty)
    }

    /// The app's own write lists no folder again and keeps the search's
    /// index; another program's write still does.
    @Test func ownWritesCauseNoStormOfTreeUpdates() async throws {
        let (model, folder, _) = try await model(delay: 1.0)
        defer { Task { await cleanUp(model, [folder.deletingLastPathComponent()]) } }
        model.showFileTree()
        let tree = try #require(model.fileTree)
        #expect(await eventually { tree.rootListing != nil })
        // The fixture was just written: its events pass first.
        try await Task.sleep(for: .seconds(1.5))
        let document = try #require(model.openFile(folder.appending(path: "README.md").path))
        #expect(await eventually { document.content == .text })
        let listingsBefore = tree.listingsStarted
        for round in 1...3 {
            type("\(round)", into: document)
            #expect(await eventually(.seconds(4)) { document.writes == round })
        }
        try await Task.sleep(for: .seconds(1.5))
        #expect(model.ownWriteReports > 0, "the watcher reported the writes")
        #expect(tree.listingsStarted == listingsBefore, "own writes listed the folder again")
        try Data("new".utf8).write(to: folder.appending(path: "other.txt"))
        #expect(await eventually { tree.listingsStarted > listingsBefore })
    }

    // MARK: Drafts (10.7)

    /// Edit Anyway let the text be typed, so a crash must not lose it; the
    /// choice itself is not kept, so it comes back without writing anything.
    @Test func aDraftOfALinkOutsideComesBackReadOnly() async throws {
        let data = try FileFixtures.project(named: "data").deletingLastPathComponent()
        let outside = try FileFixtures.project(named: "outside").deletingLastPathComponent()
        let store = InMemorySessionStore()
        let (first, folder, _) = try await model(store: store, data: data)
        let projects = folder.deletingLastPathComponent()
        defer { Task { await cleanUp(first, [projects, data, outside]) } }
        first.editorSettings.setAutosave(false)
        let target = outside.appending(path: "notes.txt")
        try "text\n".write(to: target, atomically: true, encoding: .utf8)
        let link = folder.appending(path: "notes-link.txt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let document = try #require(first.openFile(link.path))
        document.draftInterval = .milliseconds(100)
        #expect(await eventually { document.content == .text })
        document.allowEditingOutsideTheProject()
        type("unsaved ", into: document)
        #expect(await eventually { document.draftWrites == 1 })
        await document.draftsWritten()
        await first.persistence.flush()
        first.fileWatcher?.stop()

        let (second, _, _) = try await model(store: store, data: data, folder: folder)
        defer { Task { await cleanUp(second, []) } }
        #expect(second.recoveredDrafts == 1)
        let restored = try #require(second.documents.documents.values.first { $0.fileName == "notes-link.txt" })
        #expect(await eventually { restored.content == .text })
        #expect(restored.recoveredDraft != nil)
        #expect(restored.isGuardedLink, "the choice lasted as long as the document was open")
        #expect(try contents(target) == "text\n")
    }

    /// What a crash left unwritten comes back with the file, to restore or
    /// discard; a file changed meanwhile makes the restore a conflict.
    @Test func aDraftComesBackAfterACrashWithRestoreAndDiscard() async throws {
        let data = try FileFixtures.project(named: "data").deletingLastPathComponent()
        let store = InMemorySessionStore()
        let (first, folder, _) = try await model(store: store, data: data)
        let projects = folder.deletingLastPathComponent()
        defer { Task { await cleanUp(first, [projects, data]) } }
        first.editorSettings.setAutosave(false)
        let readme = folder.appending(path: "README.md")
        let routes = folder.appending(path: "routes/api.php")
        let composer = folder.appending(path: "composer.json")
        let originalReadme = try contents(readme)
        for (file, text) in [(readme, "# unsaved\n"), (routes, "// unsaved\n"), (composer, " ")] {
            let document = try #require(first.openFile(file.path))
            document.draftInterval = .milliseconds(100)
            #expect(await eventually { document.content == .text })
            type(text, into: document)
            #expect(await eventually { document.draftWrites == 1 })
            await document.draftsWritten()
        }
        await first.persistence.flush()
        // "Crash": nothing of the first model writes again; an agent changes routes meanwhile.
        first.fileWatcher?.stop()
        try Data("<?php // the agent's\n".utf8).write(to: routes)

        let (second, _, _) = try await model(store: store, data: data, folder: folder)
        defer { Task { await cleanUp(second, []) } }
        #expect(second.recoveredDrafts == 3)
        let documents = second.documents.documents.values
        let restoredReadme = try #require(documents.first { $0.key.canonicalPath.hasSuffix("README.md") })
        let restoredRoutes = try #require(documents.first { $0.key.canonicalPath.hasSuffix("api.php") })
        let restoredComposer = try #require(documents.first { $0.key.canonicalPath.hasSuffix("composer.json") })
        #expect(await eventually { restoredReadme.content == .text && restoredRoutes.content == .text })
        #expect(await eventually { restoredComposer.content == .text })
        #expect(restoredReadme.recoveredDraft?.fileChanged == false)
        #expect(restoredReadme.storage.string.hasPrefix("# unsaved\n"))
        #expect(try contents(readme) == originalReadme, "nothing is written before the choice")
        #expect(restoredRoutes.recoveredDraft?.fileChanged == true)

        restoredReadme.restoreDraft()
        #expect(await eventually(.seconds(3)) { try! contents(readme).hasPrefix("# unsaved\n") })
        restoredRoutes.restoreDraft()
        #expect(restoredRoutes.diskState == .changed, "a file changed meanwhile is a conflict")
        try await Task.sleep(for: .seconds(1.5))
        #expect(try contents(routes) == "<?php // the agent's\n", "neither is lost: the file keeps the agent's")
        #expect(restoredRoutes.storage.string.hasPrefix("// unsaved\n"))
        restoredComposer.discardDraft()
        #expect(try Data(contentsOf: composer).first != UInt8(ascii: " "))
        #expect(restoredComposer.storage.string == (try contents(composer)))
        for document in documents { await document.draftsWritten() }
        let left = DraftStore(folder: data.appending(path: "drafts")).all()
        #expect(left.count == 1, "only the conflict keeps its draft")
        #expect(left.first?.canonicalPath.hasSuffix("api.php") == true)
    }
}

/// The diagnostics export (phase 10, 10.9) on fixture data that holds
/// secrets everywhere the app keeps text: none of it reaches the report.
@MainActor
@Suite(.serialized)
struct DiagnosticsExportTests {
    @Test func theReportHoldsVersionsAndCountersOnly() async throws {
        let secret = "sk-ant-api03-FIXTURESECRET0123456789"
        let folder = try FileFixtures.project(named: "client-acme \(secret)")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let model = AppModel()
        await model.loadProjects()
        let project = model.addProject(directory: folder.path).id
        model.projects.rename(project, to: "Acme Confidential")
        var launch: ResolvedLaunch?
        let item = try model.addResolvedSession(title: "Rotate \(secret)", in: project) { run in
            var resolved = FixtureLaunch.zsh("print-context.sh", in: folder.path, run: run)
            resolved.environment["FIXTURE_VALUE"] = "TOPSECRET-OUTPUT-\(secret)"
            launch = resolved
            return resolved
        }
        #expect(launch != nil)
        model.activate(item)
        #expect(await eventually { !item.isLive })
        model.addNote("call the bank, PIN 4321", about: nil, in: item)
        model.persistence.problem = "metadata.sqlite at \(folder.path) could not be written: \(secret)"
        let document = try #require(model.openFile(folder.appending(path: "README.md").path))
        #expect(await eventually { document.content == .text })

        let text = await DiagnosticsExport.report(of: model).text
        for leak in [
            secret, "FIXTURESECRET", "TOPSECRET", "Acme", "acme", "Rotate", "PIN 4321", "README", folder.path,
            NSHomeDirectory(), "PATH", "HOME", "metadata.sqlite",
        ] {
            #expect(!text.contains(leak), "\(leak) is in the report")
        }
        for expected in [
            "AIDesk: ", "macOS: ", "terminal engine: SwiftTerm", "projects: 1", "sessions: 1", "open files: 1",
        ] {
            #expect(text.contains(expected), "\(expected) is missing")
        }
        #expect(text.contains("store problem: present"))
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }

    /// A27 (phase 11): the report gives the app's own resources and those of
    /// the terminals' programs apart, the programs counted from the live runs.
    @Test func theReportSeparatesTheAppFromTheTerminalsPrograms() async throws {
        let folder = try FileFixtures.project(named: "resources")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let model = AppModel()
        await model.loadProjects()
        let project = model.addProject(directory: folder.path).id
        let item = try model.addResolvedSession(title: "Waits", in: project) { run in
            FixtureLaunch.zsh("silent.sh", in: folder.path, run: run)
        }
        #expect(await eventually { item.isLive && model.runtime.lifecycle(of: item.run)?.leader != nil })
        let report = await DiagnosticsExport.report(of: model)
        let app = try #require(report.sections.first { $0.title == "Resources of AIDesk itself" })
        let programs = try #require(report.sections.first { $0.title.hasPrefix("Resources of the terminals") })
        #expect(app.items.contains { $0.name == "footprint" })
        let count = try #require(programs.items.first { $0.name == "processes" }.flatMap { Int($0.value) })
        #expect(count >= 1, "the fixture's shell")
        #expect(programs.items.contains { $0.name == "resident" && $0.value != "Zero KB" })
        #expect(report.text.contains("recordings age limit: 90 days"))
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        let after = await DiagnosticsExport.report(of: model)
        #expect(after.text.contains("processes: 0"))
    }
}

/// After sleep (phase 10, 10.8) the watcher may have missed what changed:
/// the wake compares every open file with the disk and lists the tree again.
@MainActor
@Suite(.serialized)
struct WakeTests {
    @Test func aWakeFindsWhatChangedWhileTheWatcherSlept() async throws {
        let folder = try FileFixtures.project(named: "Alpha")
        let model = AppModel()
        model.editorSettings.setAutosave(false)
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
        let clean = try #require(model.openFile(folder.appending(path: "README.md").path))
        let edited = try #require(model.openFile(folder.appending(path: "composer.json").path))
        #expect(await eventually { clean.content == .text && edited.content == .text })
        edited.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: " ")
        // The events of the sleep never arrive.
        model.fileWatcher?.stop()
        try Data("# changed while asleep\n".utf8).write(to: folder.appending(path: "README.md"))
        try Data("{}\n".utf8).write(to: folder.appending(path: "composer.json"))
        try Data("new".utf8).write(to: folder.appending(path: "slept.txt"))
        try await Task.sleep(for: .seconds(1))
        #expect(clean.storage.string != "# changed while asleep\n")
        let listings = tree.listingsStarted

        model.systemDidWake()
        #expect(await eventually { clean.storage.string == "# changed while asleep\n" })
        #expect(await eventually { edited.diskState == .changed }, "an edited file becomes a conflict")
        #expect(edited.storage.string.hasPrefix(" "))
        #expect(await eventually { tree.listingsStarted > listings })
        #expect(await eventually { tree.rows.contains { $0.id.hasSuffix("/slept.txt") } })
    }
}
