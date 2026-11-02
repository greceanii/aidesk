import AIDeskCore
import Foundation
import Observation

/// The open documents of every workspace (06.4, 06.6).
///
/// A document is found by its key — workspace and canonical path — so the
/// same relative path in two workspaces is two documents, and each
/// workspace keeps its own file tabs, its selected file and whether its
/// editor is shown. Showing another session or project changes which
/// workspace the window shows, never a document.
@MainActor
@Observable
final class DocumentStore {
    private(set) var documents: [DocumentKey: TextDocument] = [:]
    /// The file tabs of each workspace, in the order they were opened.
    private(set) var tabs: [WorkspaceID: [DocumentKey]] = [:]
    private(set) var selected: [WorkspaceID: DocumentKey] = [:]
    /// Workspaces whose editor the user hid ("Full Terminal").
    var hiddenEditors: Set<WorkspaceID> = [] {
        didSet { onDiffVisibilityChange?() }
    }
    /// The diff each workspace shows in its one diff tab (phase 07).
    private(set) var diffs: [WorkspaceID: DiffDocument] = [:] {
        didSet { onDiffVisibilityChange?() }
    }
    /// Workspaces whose editor shows the diff tab rather than a file.
    private(set) var diffSelected: Set<WorkspaceID> = [] {
        didSet { onDiffVisibilityChange?() }
    }
    /// A diff was shown, hidden, opened or closed: the model runs the
    /// workspace's status only while its diff is on screen (07.9).
    @ObservationIgnored var onDiffVisibilityChange: (() -> Void)?
    /// Save as you type (Settings → Editor, phase 10).
    @ObservationIgnored var settings = EditorSettings(store: nil)
    /// Where the documents keep their unwritten text; nil keeps none.
    @ObservationIgnored var drafts: DraftStore?
    /// Files this app wrote, with the version written and when: the
    /// watcher's report of such a write lists no folder again (10.11).
    @ObservationIgnored private var ownWrites: [String: (version: FileVersion, at: ContinuousClock.Instant)] = [:]
    /// How long a write of the app's own is told apart in the watcher's reports.
    static let ownWriteWindow = Duration.seconds(3)

    func document(_ key: DocumentKey?) -> TextDocument? {
        key.flatMap { documents[$0] }
    }

    func tabs(of workspace: WorkspaceID?) -> [TextDocument] {
        guard let workspace else { return [] }
        return (tabs[workspace] ?? []).compactMap { documents[$0] }
    }

    func selectedDocument(of workspace: WorkspaceID?) -> TextDocument? {
        guard let workspace else { return nil }
        return document(selected[workspace])
    }

    /// The diff the editor shows instead of a file, if its tab is selected.
    func selectedDiff(of workspace: WorkspaceID?) -> DiffDocument? {
        guard let workspace, diffSelected.contains(workspace) else { return nil }
        return diffs[workspace]
    }

    /// The workspace's diff is on screen: its tab selected, the editor not hidden.
    func isDiffShown(for workspace: WorkspaceID) -> Bool {
        selectedDiff(of: workspace) != nil && !hiddenEditors.contains(workspace)
    }

    /// The editor island shows: the workspace has an open file or diff and
    /// the user did not hide it.
    func isEditorShown(for workspace: WorkspaceID?) -> Bool {
        guard let workspace else { return false }
        return (!(tabs[workspace] ?? []).isEmpty || diffs[workspace] != nil) && !hiddenEditors.contains(workspace)
    }

    /// Shows a diff in the workspace's diff tab, replacing the one there.
    func showDiff(_ diff: DiffDocument) {
        let workspace = diff.key.workspace
        diffs[workspace] = diff
        diffSelected.insert(workspace)
        hiddenEditors.remove(workspace)
    }

    func selectDiff(of workspace: WorkspaceID) {
        guard diffs[workspace] != nil else { return }
        leave(selected[workspace], for: nil)
        diffSelected.insert(workspace)
        hiddenEditors.remove(workspace)
    }

    func closeDiff(of workspace: WorkspaceID) {
        diffs[workspace] = nil
        diffSelected.remove(workspace)
    }

    /// Every document with unsaved changes, in any workspace (Quit asks about them).
    var dirtyDocuments: [TextDocument] {
        documents.values.filter(\.isDirty).sorted { $0.openedPath < $1.openedPath }
    }

    /// A file switch saves the file left (10.11).
    private func leave(_ previous: DocumentKey?, for next: DocumentKey?) {
        guard let previous, previous != next, let document = documents[previous], document.isDirty else { return }
        Task { await document.flush() }
    }

    /// Writes what every document has waiting, where an autosave may
    /// (window close, Quit, the app leaving the front). The files are
    /// written side by side; each document keeps its own writes in order.
    func flushAll() async {
        await withTaskGroup(of: Void.self) { group in
            for document in dirtyDocuments { group.addTask { await document.flush() } }
        }
    }

    /// Whether the watcher's report of `path` is the app's own recent write:
    /// the file is still the version the app wrote. Another program's
    /// change, delete or rename of it in the same seconds is not.
    func isOwnWrite(_ path: String) -> Bool {
        guard let written = ownWrites[path] else { return false }
        guard ContinuousClock.now - written.at < Self.ownWriteWindow else {
            ownWrites[path] = nil
            return false
        }
        return LocalFileWorkspace.version(at: path) == written.version
    }

    /// Opens a file of a workspace, or selects it when it is open. The key
    /// is the canonical path: a link and its target are one document. A
    /// draft of an earlier launch is shown over the file once it is read.
    @discardableResult
    func open(_ path: String, in files: LocalFileWorkspace, draft: EditorDraft? = nil) -> TextDocument {
        let canonical = LocalFileWorkspace.canonicalPath(path) ?? path
        // The folder canonical too (`/var` is `/private/var`), the file's own
        // name kept: a link opened from the tree keeps its name.
        let folder = (path as NSString).deletingLastPathComponent
        let path = LocalFileWorkspace.join(
            LocalFileWorkspace.canonicalPath(folder) ?? folder, (path as NSString).lastPathComponent)
        let key = DocumentKey(workspace: files.workspace, canonicalPath: canonical)
        hiddenEditors.remove(files.workspace)
        diffSelected.remove(files.workspace)
        leave(selected[files.workspace], for: key)
        selected[files.workspace] = key
        if let open = documents[key] { return open }
        let document = TextDocument(key: key, openedPath: path, files: files)
        document.settings = settings
        document.drafts = drafts
        document.pendingDraft = draft
        document.onWrite = { [weak self] path, version in self?.ownWrites[path] = (version, ContinuousClock.now) }
        documents[key] = document
        tabs[files.workspace, default: []].append(key)
        Task { await document.load() }
        return document
    }

    func select(_ document: TextDocument) {
        leave(selected[document.key.workspace], for: document.key)
        selected[document.key.workspace] = document.key
        diffSelected.remove(document.key.workspace)
        hiddenEditors.remove(document.key.workspace)
    }

    /// Closes a document. The caller asks first when it is dirty (06.6).
    func close(_ document: TextDocument) {
        let workspace = document.key.workspace
        var list = tabs[workspace] ?? []
        let index = list.firstIndex(of: document.key)
        list.removeAll { $0 == document.key }
        tabs[workspace] = list
        documents[document.key] = nil
        if selected[workspace] == document.key {
            // The neighbour on the right, else on the left, as with session tabs.
            let next = index.flatMap { list.indices.contains($0) ? list[$0] : list.last }
            selected[workspace] = next
        }
        // The diff tab is what is left.
        if list.isEmpty, diffs[workspace] != nil { diffSelected.insert(workspace) }
    }

    /// Every open document's folder, for the watcher.
    var watchedFolders: Set<String> {
        Set(documents.keys.map { ($0.canonicalPath as NSString).deletingLastPathComponent })
    }

    /// Canonical paths of every open document.
    var openPaths: Set<String> {
        Set(documents.keys.map(\.canonicalPath))
    }

    /// The open paths with one of `changed` among the folders above them.
    func openPaths(under changed: [String]) -> Set<String> {
        let changed = Set(changed)
        return openPaths.filter { path in
            var folder = (path as NSString).deletingLastPathComponent
            while folder.count > 1 {
                if changed.contains(folder) { return true }
                folder = (folder as NSString).deletingLastPathComponent
            }
            return false
        }
    }

    func documents(atCanonicalPaths paths: Set<String>) -> [TextDocument] {
        documents.values.filter { paths.contains($0.key.canonicalPath) }
    }
}
