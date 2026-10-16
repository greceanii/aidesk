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
    var hiddenEditors: Set<WorkspaceID> = []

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

    /// The editor island shows: the workspace has an open file and the user
    /// did not hide it.
    func isEditorShown(for workspace: WorkspaceID?) -> Bool {
        guard let workspace else { return false }
        return !(tabs[workspace] ?? []).isEmpty && !hiddenEditors.contains(workspace)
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
