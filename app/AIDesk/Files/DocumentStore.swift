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

    /// Opens a file of a workspace, or selects it when it is open. The key
    /// is the canonical path: a link and its target are one document.
    @discardableResult
    func open(_ path: String, in files: LocalFileWorkspace) -> TextDocument {
        let canonical = LocalFileWorkspace.canonicalPath(path) ?? path
        // The folder canonical too (`/var` is `/private/var`), the file's own
        // name kept: a link opened from the tree keeps its name.
        let folder = (path as NSString).deletingLastPathComponent
        let path = LocalFileWorkspace.join(
            LocalFileWorkspace.canonicalPath(folder) ?? folder, (path as NSString).lastPathComponent)
        let key = DocumentKey(workspace: files.workspace, canonicalPath: canonical)
        hiddenEditors.remove(files.workspace)
        diffSelected.remove(files.workspace)
        selected[files.workspace] = key
        if let open = documents[key] { return open }
        let document = TextDocument(key: key, openedPath: path, files: files)
        documents[key] = document
        tabs[files.workspace, default: []].append(key)
        Task { await document.load() }
        return document
    }

    func select(_ document: TextDocument) {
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

    func documents(atCanonicalPaths paths: Set<String>) -> [TextDocument] {
        documents.values.filter { paths.contains($0.key.canonicalPath) }
    }
}
