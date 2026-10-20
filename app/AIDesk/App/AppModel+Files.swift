import AIDeskCore
import Foundation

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

    /// "Shared folder" now; "Worktree <branch>" with phase 07.
    var environment: String {
        kind == .shared ? "Shared folder" : "Worktree"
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
        if context != files {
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
            return FilesContext(
                workspace: item.session.workspaceID, root: canonicalFolder(item.workingDirectory), kind: .shared,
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
    /// time a project without a session is shown.
    func sharedWorkspace(of project: Project) -> WorkspaceID {
        if let known = workspaceIDs[project.id] { return known }
        let id: WorkspaceID = ids.makeID()
        workspaceIDs[project.id] = id
        persistence.save(Workspace(id: id, projectID: project.id, kind: .shared, workingDirectory: project.rootPath))
        return id
    }

    /// The shown workspace's folder, once its tree was shown, and the
    /// folders of open documents.
    func updateWatchedFolders() {
        var folders = documents.watchedFolders
        if let root = files?.root, fileTree?.rootListing != nil {
            folders = folders.filter { !$0.hasPrefix(root + "/") && $0 != root }
            folders.insert(root)
        }
        fileWatcher?.watch(Array(folders))
    }

    /// One report of the watcher: only listed folders are read again, only
    /// open documents are checked, the search's index is dropped when a
    /// file it lists was created, removed or renamed (06.8).
    func filesChanged(_ report: FileWatcher.Report) {
        fileChangeReports += 1
        let tree = fileTree
        let batch = FileChangeBatch.make(
            changedPaths: report.paths, namesChanged: report.namesChanged, mustRescan: report.mustRescan,
            listed: tree?.listedCanonicalFolders ?? [], documents: documents.openPaths, searchRoot: files?.root)
        if report.mustRescan {
            tree?.refreshAll()
        } else if !batch.directories.isEmpty {
            tree?.refresh(canonicalFolders: batch.directories)
        }
        for document in documents.documents(atCanonicalPaths: batch.documents) {
            Task { await document.checkDisk() }
        }
        if batch.searchIndexIsStale { fileSearch?.markStale() }
    }

    /// "Find File" (Cmd+P): the side panel's Files tab, its search field focused.
    func findFile() {
        shell.sidePanelTab = .files
        if !shell.isSidePanelShown(split: isSplitOpen) { shell.toggleSidePanel(split: isSplitOpen) }
        shell.fileSearchFocusRequest += 1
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

    /// The document the editor shows for the shown workspace.
    var currentDocument: TextDocument? {
        documents.selectedDocument(of: files?.workspace)
    }

    /// Closes a document; a dirty one is asked about first (06.6).
    func requestClose(_ document: TextDocument) {
        if document.isDirty {
            shell.closingDocument = document
        } else {
            documents.close(document)
            updateWatchedFolders()
        }
    }

    /// The unsaved documents of a project's workspaces.
    func unsavedDocuments(of project: ProjectID) -> [TextDocument] {
        var workspaces = Set(sessions(of: project).map(\.session.workspaceID))
        if let shared = workspaceIDs[project] { workspaces.insert(shared) }
        return documents.dirtyDocuments.filter { workspaces.contains($0.key.workspace) }
    }

    /// Closes the documents of a project that is removed; it has no unsaved ones.
    func closeDocuments(of project: ProjectID) {
        var workspaces = Set(sessions(of: project).map(\.session.workspaceID))
        if let shared = workspaceIDs[project] { workspaces.insert(shared) }
        for workspace in workspaces {
            for document in documents.tabs(of: workspace) { documents.close(document) }
            fileTrees[workspace] = nil
            fileSearches[workspace]?.cancel()
            fileSearches[workspace] = nil
        }
    }

    func closeDiscarding(_ document: TextDocument) {
        documents.close(document)
        updateWatchedFolders()
    }

    /// Saves the document whose text view has the keyboard focus (Cmd+S
    /// saves only from the editor, `UX.md`).
    func saveFocusedDocument() {
        guard shell.isEditorFocused, let document = currentDocument, document.isDirty else { return }
        Task { await document.save() }
    }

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
