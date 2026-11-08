import AIDeskCore
import AppKit
import Foundation
import OSLog

/// The workspace whose files the window shows (06.1): the folder of the
/// session in the main pane, or the selected project's folder when it has
/// no session. The tree, the search, the file tabs and the header all name
/// this one.
struct FilesContext: Equatable {
    let workspace: WorkspaceID
    /// The canonical folder.
    let root: String
    let kind: Workspace.Kind
    let projectName: String

    /// "Shared folder", or "Worktree · <folder name>" (phase 07).
    var environment: String {
        kind == .shared ? "Shared folder" : "Worktree · \((root as NSString).lastPathComponent)"
    }
}

/// Files, documents and the watcher (phase 06).
extension AppModel {
    var fileTree: FileTree? { files.flatMap { fileTrees[$0.workspace] } }
    var fileSearch: FileSearch? { files.flatMap { fileSearches[$0.workspace] } }

    /// Follows the navigation: the workspace of the main pane's session, its
    /// tree and the watched folders. Called at the end of every navigation
    /// action, outside view updates. The tree is listed only once it is
    /// shown (`showFileTree`).
    func updateFiles() {
        let context = currentFilesContext()
        let previous = files?.workspace
        if context != files {
            // Another workspace shown: its file left is written (10.11).
            if let old = files?.workspace, old != context?.workspace {
                for document in documents.tabs(of: old) where document.isDirty { Task { await document.flush() } }
            }
            let shownAgain = context.flatMap { $0.workspace != files?.workspace ? fileTrees[$0.workspace] : nil }
            if let old = files, old.workspace != context?.workspace { fileSearches[old.workspace]?.cancel() }
            files = context
            // Not watched while another workspace was shown: its listed
            // folders are read again and its search's index is dropped.
            if let shownAgain {
                shownAgain.refreshAll()
                fileSearches[shownAgain.workspace]?.markStale()
            }
        }
        if let context {
            if fileTrees[context.workspace] == nil {
                fileTrees[context.workspace] = FileTree(workspace: context.workspace, root: context.root)
                fileSearches[context.workspace] = FileSearch(root: context.root)
            }
        }
        updateGit(previous: previous)
        updateWatchedFolders()
    }

    /// The side panel shows the tree: its root is listed (once) and watched.
    func showFileTree() {
        guard let tree = fileTree else { return }
        tree.start()
        updateWatchedFolders()
    }

    private func currentFilesContext() -> FilesContext? {
        guard let project = selectedProject else { return nil }
        if let item = activeSession {
            let workspace = workspaces[item.session.workspaceID]
            // A worktree's folder, even when the run started elsewhere; the
            // shared folder is where the session's runs start.
            let folder = workspace?.kind == .worktree ? workspace?.workingDirectory : nil
            return FilesContext(
                workspace: item.session.workspaceID, root: canonicalFolder(folder ?? item.workingDirectory),
                kind: workspace?.kind ?? .shared, projectName: project.name)
        }
        // A worktree chosen in the tree, with no session of its own shown.
        if let chosen = chosenWorkspaceByProject[project.id].flatMap({ workspaces[$0] }),
            chosen.projectID == project.id, chosen.kind == .worktree
        {
            return FilesContext(
                workspace: chosen.id, root: canonicalFolder(chosen.workingDirectory), kind: .worktree,
                projectName: project.name)
        }
        return FilesContext(
            workspace: sharedWorkspace(of: project), root: canonicalFolder(project.rootPath), kind: .shared,
            projectName: project.name)
    }

    private func canonicalFolder(_ path: String) -> String {
        LocalFileWorkspace.canonicalPath(path) ?? path
    }

    /// The project's shared-folder workspace, made (and saved) the first
    /// time a project is shown or gets a session.
    func sharedWorkspace(of project: Project) -> WorkspaceID {
        if let known = workspaceIDs[project.id] { return known }
        let id: WorkspaceID = ids.makeID()
        workspaceIDs[project.id] = id
        let workspace = Workspace(id: id, projectID: project.id, kind: .shared, workingDirectory: project.rootPath)
        workspaces[id] = workspace
        persistence.save(workspace)
        return id
    }

    /// The shown workspace's folder, once its tree was shown, and the
    /// folders of open documents.
    func updateWatchedFolders() {
        var folders = documents.watchedFolders
        // The Changes tab or a diff needs the folder watched too (07.9).
        let git = shownGit
        if let root = files?.root, fileTree?.rootListing != nil || git?.wantsStatus == true {
            folders = folders.filter { !$0.hasPrefix(root + "/") && $0 != root }
            folders.insert(root)
        }
        if let git, git.wantsStatus || fileTree?.rootListing != nil {
            for state in listeningGitStates { folders.formUnion(state.watchedGitFolders) }
        }
        // A folder inside another watched one would only report twice (the
        // repository above a project holds the project's folder).
        let outermost = folders.filter { folder in
            !folders.contains { $0 != folder && GitPaths.contains($0, folder) }
        }
        fileWatcher?.watch(Array(outermost))
    }

    /// One report of the watcher: only listed folders are read again, only
    /// open documents are checked, the search's index is dropped when a
    /// file it lists was created, removed or renamed (06.8).
    ///
    /// A save of the app's own (10.11) — its temporary file and the rename
    /// onto the file — lists no folder and keeps the search's index; the
    /// open documents are still checked (a cheap comparison of versions that
    /// finds another program's write in the same moment) and Git still hears
    /// of the change.
    func filesChanged(_ report: FileWatcher.Report) {
        fileChangeReports += 1
        let tree = fileTree
        let foreign = report.paths.filter { !LocalFileWorkspace.isSaveTemporary($0) && !documents.isOwnWrite($0) }
        if !report.mustRescan && foreign.count < report.paths.count { ownWriteReports += 1 }
        let batch = FileChangeBatch.make(
            changedPaths: foreign, namesChanged: report.namesChanged, mustRescan: report.mustRescan,
            listed: tree?.listedCanonicalFolders ?? [], documents: documents.openPaths, searchRoot: files?.root)
        var documentPaths = batch.documents
        if !report.mustRescan {
            documentPaths.formUnion(report.paths.filter { documents.openPaths.contains($0) })
            // A folder above an open file was replaced, perhaps by a link (SEC-05).
            documentPaths.formUnion(documents.openPaths(under: report.paths))
        }
        if report.mustRescan {
            tree?.refreshAll()
        } else if !batch.directories.isEmpty {
            tree?.refresh(canonicalFolders: batch.directories)
        }
        for document in documents.documents(atCanonicalPaths: documentPaths) {
            Task { await document.checkDisk() }
        }
        if batch.searchIndexIsStale { fileSearch?.markStale() }
        for state in listeningGitStates { state.filesChanged(report.paths, rescan: report.mustRescan) }
        projectRepositories.filesChanged(report.paths, rescan: report.mustRescan, git: git)
    }

    /// The Mac woke from sleep (10.8): the watcher may have missed changes
    /// while it slept, so every open document is compared with its file (a
    /// changed one follows the disk or becomes a conflict), the shown tree
    /// is listed again, the search's index is dropped and the shown Git
    /// status runs again. The terminals need nothing: their programs slept
    /// with the Mac and the PTYs are still open.
    func systemDidWake() {
        checkHiddenUntil()
        for document in documents.documents.values { Task { await document.checkDisk() } }
        fileTree?.refreshAll()
        fileSearch?.markStale()
        for state in listeningGitStates { state.filesChanged([], rescan: true) }
        updateWorktreeList()
        projectRepositories.reload(git: git)
    }

    /// "Find File" (Cmd+P): the side panel's Files tab, its search field focused.
    func findFile() {
        shell.sidePanelTab = .files
        if !shell.isSidePanelShown(split: isSplitOpen) { shell.toggleSidePanel(split: isSplitOpen) }
        shell.fileSearchFocusRequest += 1
    }

    // MARK: Find in Files, Go to File (phase 21, F33)

    /// Shift+Cmd+O: Find File's search in a popup over the window.
    func showGoToFile() {
        guard fileSearch != nil else { return }
        shell.showsFindInFiles = false
        shell.goToFileFocusRequest += 1
        shell.showsGoToFile = true
    }

    /// Shift+Cmd+F: the popup over the window, for the shown workspace's
    /// files; the editor's selection on one line becomes the query.
    func showFindInFiles() {
        guard files != nil else { return }
        let editor = NSApp.keyWindow?.firstResponder as? EditorTextView
        let selection = editor.map { ($0.string as NSString).substring(with: $0.selectedRange()) }
        findInFiles.opened(selection: selection)
        shell.showsGoToFile = false
        shell.showsFindInFiles = true
    }

    /// Opens a result's file at its line, its first match selected; false
    /// when the result is of another workspace than the one shown now.
    @discardableResult
    func openFindResult(_ match: FileContentMatch, root: String) -> Bool {
        guard files?.root == root else { return false }
        guard let document = openFile(LocalFileWorkspace.join(root, match.path)) else { return false }
        let first = match.lineRanges.first
        document.revealLine(match.line, column: first?.location ?? 0, length: first?.length ?? 0)
        return true
    }

    /// ↑ / ↓ in the search field: the previous or next result.
    func moveFileSearchHighlight(by delta: Int) {
        let last = max(0, (fileSearch?.results.count ?? 0) - 1)
        shell.fileSearchHighlight = min(max(0, shell.fileSearchHighlight + delta), last)
    }

    /// Shows or hides the editor island; the files stay open.
    func toggleEditor() {
        guard let workspace = files?.workspace else { return }
        if documents.hiddenEditors.contains(workspace) {
            documents.hiddenEditors.remove(workspace)
        } else {
            documents.hiddenEditors.insert(workspace)
            shell.terminalFocusRequest += 1
        }
    }

    // MARK: Documents

    /// Opens a file of the shown workspace read-only and shows the editor.
    @discardableResult
    func openFile(_ path: String) -> TextDocument? {
        guard let tree = fileTree else { return nil }
        let document = documents.open(path, in: tree.files)
        tree.selection = path
        updateWatchedFolders()
        return document
    }

    // MARK: Markdown (phase 21, F32)

    /// Code, Split or Preview for a Markdown file; Split the first time.
    func markdownMode(of document: TextDocument) -> MarkdownViewMode {
        markdownModes.mode(for: document.openedPath)
    }

    func setMarkdownMode(_ mode: MarkdownViewMode, of document: TextDocument) {
        if markdownModes.set(mode, for: document.openedPath) { persistence.save(markdownModes.saved) }
    }

    /// A link clicked in the preview: a web page opens in the browser, a
    /// file of the project in the editor; anything else is refused, with why.
    func openMarkdownLink(_ link: String, from document: TextDocument) -> String? {
        switch MarkdownTarget.resolve(link, from: document.openedPath, root: document.root) {
        case .web(let url):
            NSWorkspace.shared.open(url)
            return nil
        case .projectFile(let path):
            guard FileManager.default.fileExists(atPath: path), !FileManager.default.directoryExists(atPath: path)
            else { return "\((path as NSString).lastPathComponent) is not a file of the project." }
            guard openFile(path) != nil else { return "The file could not be opened." }
            return nil
        case .refused(let reason):
            return reason
        }
    }

    /// A link clicked in a session's terminal (F1): a web or mail address
    /// opens in its app; a file of the shown workspace opens in the editor,
    /// any other file or folder is shown in Finder. Nothing is run.
    func openTerminalLink(_ link: String, from item: SessionItem) {
        switch TerminalLink.target(link, directory: item.workingDirectory) {
        case .web(let url):
            NSWorkspace.shared.open(url)
        case .file(let path):
            if let root = fileTree?.root, path.hasPrefix(root.hasSuffix("/") ? root : root + "/"),
                !FileManager.default.directoryExists(atPath: path)
            {
                openFile(path)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
            }
        case nil:
            Logger(subsystem: Self.bundleIdentifier, category: "terminal").notice(
                "a terminal link that is neither an address nor an existing file was ignored")
        }
    }

    /// The document the editor shows for the shown workspace.
    var currentDocument: TextDocument? {
        documents.selectedDocument(of: files?.workspace)
    }

    /// Closes a document: what waits is written first (10.11); one that
    /// could not be written (a conflict, a failed write) is asked about.
    func requestClose(_ document: TextDocument) {
        Task {
            let clean = await document.flush()
            if clean || !document.isDirty {
                documents.close(document)
                updateWatchedFolders()
            } else {
                shell.closingDocument = document
            }
        }
    }

    /// The unsaved documents of a project's workspaces.
    func unsavedDocuments(of project: ProjectID) -> [TextDocument] {
        let workspaces = workspaceIDs(of: project)
        return documents.dirtyDocuments.filter { workspaces.contains($0.key.workspace) }
    }

    /// The shared folder, the attached worktrees and the sessions' workspaces of a project.
    func workspaceIDs(of project: ProjectID) -> Set<WorkspaceID> {
        var result = Set(sessions(of: project).map(\.session.workspaceID))
        if let shared = workspaceIDs[project] { result.insert(shared) }
        for workspace in workspaces.values where workspace.projectID == project { result.insert(workspace.id) }
        return result
    }

    /// Closes the documents of a project that is removed; it has no unsaved ones.
    func closeDocuments(of project: ProjectID) {
        for workspace in workspaceIDs(of: project) {
            documents.closeDiff(of: workspace)
            for document in documents.tabs(of: workspace) { documents.close(document) }
            fileTrees[workspace] = nil
            fileSearches[workspace]?.cancel()
            fileSearches[workspace] = nil
        }
    }

    func closeDiscarding(_ document: TextDocument) {
        document.discardForClose()
        documents.close(document)
        updateWatchedFolders()
    }

    /// Saves the document whose text view has the keyboard focus (Cmd+S
    /// saves only from the editor, `UX.md`), at once.
    func saveFocusedDocument() {
        guard shell.isEditorFocused, let document = currentDocument, document.isDirty else { return }
        Task { await document.save() }
    }

    /// The text lost the focus (the terminal, another tab, another app):
    /// what waits is written (10.11).
    func editorFocusChanged(_ focused: Bool, document: TextDocument) {
        shell.isEditorFocused = focused
        if !focused, document.isDirty { Task { await document.flush() } }
    }

    /// Opens every file with a draft of an earlier launch (10.7) in its
    /// workspace, with the draft shown over it and Restore Changes /
    /// Discard. A draft of a workspace that is gone stays on disk.
    func restoreDrafts() async {
        guard let drafts = documents.drafts else { return }
        // At launch no document writes a draft yet: a temporary file is a
        // write a crash cut.
        let found = await Task.detached(priority: .utility) {
            drafts.removeLeftovers()
            return drafts.all()
        }.value
        for draft in found {
            guard let key = draft.key, let workspace = workspaces[key.workspace] else { continue }
            let root = canonicalFolder(workspace.workingDirectory)
            // A link in the folder that leads outside it counts: Edit Anyway
            // lets such a file be typed in, and its draft comes back read-only.
            guard
                LocalFileWorkspace.relativePath(key.canonicalPath, in: root) != nil
                    || LocalFileWorkspace.relativePath(draft.openedPath, in: root) != nil
            else { continue }
            documents.open(
                draft.openedPath, in: LocalFileWorkspace(workspace: workspace.id, root: root), draft: draft)
            recoveredDrafts += 1
        }
        if recoveredDrafts > 0 { updateWatchedFolders() }
    }

    /// The documents that could not be written (Quit and closing ask about them).
    var unwrittenDocuments: [TextDocument] { documents.dirtyDocuments }

    // MARK: Paths into the terminal (06.9)

    /// The session a path would be inserted into: the focused pane's, when
    /// its program runs.
    var pathTarget: SessionItem? {
        guard let item = currentSession, item.isLive, runtime.terminal(for: item.run) != nil else { return nil }
        return item
    }

    /// Inserts a file's path into the focused session's input, as a paste
    /// and without Enter, then gives the terminal the focus: `@path` for an
    /// agent's file mention, or a shell-escaped path. Paths inside the
    /// session's folder are relative to it.
    func insertPath(_ path: String, asMention: Bool) {
        guard let item = pathTarget, let terminal = runtime.terminal(for: item.run) else { return }
        let folder = canonicalFolder(item.workingDirectory)
        let canonical = canonicalFolder(path)
        let shown = LocalFileWorkspace.relativePath(canonical, in: folder) ?? path
        terminal.paste(Self.pathText(shown, asMention: asMention))
        shell.terminalFocusRequest += 1
    }

    /// `@src/a.php ` or `src/my\ file.php `: always ending with a space,
    /// never with a line break.
    nonisolated static func pathText(_ path: String, asMention: Bool) -> String {
        // A control character must never reach the program raw: the
        // shell-escaped form writes it as an escape.
        let hasControl = path.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
        guard asMention, !hasControl else { return DroppedFiles.text(forPaths: [path]) ?? "" }
        let quoted = path.contains(where: \.isWhitespace) ? "\"\(path)\"" : path
        return "@" + quoted + " "
    }
}
