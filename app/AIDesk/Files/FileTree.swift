import AIDeskCore
import Foundation
import Observation

/// The lazy tree of one workspace's folder (06.1, 06.2).
///
/// Only the root and the folders the user expanded are listed, one listing
/// per folder, off the main thread. Generated folders (`vendor`,
/// `node_modules`) are shown and can be expanded like any other; nothing is
/// loaded in bulk. A symbolic link to a folder above it in its branch is
/// shown, but not expanded (`SymlinkCycle`).
@MainActor
@Observable
final class FileTree {
    /// What one listing holds.
    enum Listing {
        case loading
        case loaded([FileEntry])
        case failed(FileProblem)
    }

    /// A row of the flattened tree, as the side panel draws it.
    struct Row: Identifiable, Equatable {
        enum Kind: Equatable {
            /// The workspace's own folder, the tree's first row (phase 11).
            case root(isExpanded: Bool)
            case entry(FileEntry, isExpanded: Bool, leadsBack: Bool)
            /// Under an expanded folder while it is listed.
            case loading
            /// Under a folder that could not be listed.
            case problem(String)
            case empty
            /// A folder with more entries than are drawn.
            case more(Int)
        }

        let id: String
        let depth: Int
        let kind: Kind
    }

    /// At most this many entries of one folder are drawn; the rest are
    /// counted in a row ("12 345 more — use Find File").
    static let rowLimitPerFolder = 2000

    let workspace: WorkspaceID
    let files: LocalFileWorkspace
    var root: String { files.root }
    private(set) var listings: [String: Listing] = [:]
    private(set) var expanded: Set<String> = []
    private(set) var rows: [Row] = []
    var selection: String?
    /// The root row is open: its contents are shown one level deeper.
    private(set) var isRootExpanded = true
    /// Listings started, for the tests of 06.2 / 06.8: nothing is listed
    /// that the user did not open.
    private(set) var listingsStarted = 0
    @ObservationIgnored private var generation: [String: Int] = [:]

    init(workspace: WorkspaceID, root: String) {
        self.workspace = workspace
        files = LocalFileWorkspace(workspace: workspace, root: root)
    }

    /// The root's listing; nil before it is loaded.
    var rootListing: Listing? { listings[root] }

    /// Lists the root once.
    func start() {
        if listings[root] == nil { load(root) }
    }

    /// Opens or closes a folder.
    func toggle(_ entry: FileEntry) {
        guard entry.isDirectory, !leadsBack(entry) else { return }
        if expanded.contains(entry.path) {
            expanded.remove(entry.path)
        } else {
            expanded.insert(entry.path)
            if listings[entry.path] == nil { load(entry.path) }
        }
        rebuildRows()
    }

    func isExpanded(_ path: String) -> Bool { expanded.contains(path) }

    /// Whether a drawn row's path is a folder (the root is).
    func isFolder(_ path: String) -> Bool {
        path == root || entryRows.first { $0.path == path }?.isDirectory == true
    }

    /// Opens or closes the root row.
    func toggleRoot() {
        isRootExpanded.toggle()
        rebuildRows()
    }

    /// Shows an item made or renamed from the tree's menu: its folder is
    /// listed again at once, the folders down to it open, and it is selected.
    func reveal(_ path: String) {
        var folders: [String] = []
        var folder = (path as NSString).deletingLastPathComponent
        while folder.count > root.count, folder.hasPrefix(root + "/") {
            folders.append(folder)
            folder = (folder as NSString).deletingLastPathComponent
        }
        isRootExpanded = true
        for folder in folders.reversed() {
            expanded.insert(folder)
            load(folder)
        }
        load((path as NSString).deletingLastPathComponent)
        selection = path
        rebuildRows()
    }

    /// The canonical paths of the folders listed, for the watcher.
    var listedCanonicalFolders: Set<String> {
        Set(listings.keys.map(canonical))
    }

    /// Lists again the folders the watcher reported (canonical paths),
    /// keeping what is expanded.
    func refresh(canonicalFolders: Set<String>) {
        for path in listings.keys where canonicalFolders.contains(canonical(path)) {
            load(path)
        }
    }

    /// Lists every folder shown again (after the system dropped events).
    func refreshAll() {
        for path in listings.keys { load(path) }
    }

    // MARK: Keyboard (UX.md: every main action from the keyboard)

    /// The entries drawn, in order.
    private var entryRows: [FileEntry] {
        rows.compactMap { row in
            if case .entry(let entry, _, _) = row.kind { return entry }
            return nil
        }
    }

    /// ↑ / ↓: the previous or next row.
    func moveSelection(by delta: Int) {
        let entries = entryRows
        guard !entries.isEmpty else { return }
        let current = entries.firstIndex { $0.path == selection } ?? (delta > 0 ? -1 : entries.count)
        selection = entries[min(max(current + delta, 0), entries.count - 1)].path
    }

    /// → : opens a folder, or goes into an open one. Returns a selected
    /// file, which the caller opens.
    func expandSelection() -> String? {
        guard let entry = entryRows.first(where: { $0.path == selection }) else { return nil }
        guard entry.isDirectory else { return entry.kind == .file ? entry.path : nil }
        if !expanded.contains(entry.path) {
            toggle(entry)
        } else {
            moveSelection(by: 1)
        }
        return nil
    }

    /// ← : closes a folder, or goes to the folder above.
    func collapseSelection() {
        guard let entry = entryRows.first(where: { $0.path == selection }) else { return }
        if entry.isDirectory && expanded.contains(entry.path) {
            toggle(entry)
            return
        }
        let parent = (entry.path as NSString).deletingLastPathComponent
        if parent != root && entryRows.contains(where: { $0.path == parent }) { selection = parent }
    }

    /// Return: opens a file (the path is returned) or opens / closes a folder.
    func activateSelection() -> String? {
        guard let entry = entryRows.first(where: { $0.path == selection }) else { return nil }
        if entry.isDirectory {
            toggle(entry)
            return nil
        }
        return entry.kind == .file ? entry.path : nil
    }

    // MARK: Loading

    private func load(_ directory: String) {
        let next = (generation[directory] ?? 0) + 1
        generation[directory] = next
        if listings[directory] == nil {
            listings[directory] = .loading
            rebuildRows()
        }
        listingsStarted += 1
        let files = files
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<[FileEntry], FileProblem> in
                do throws(FileProblem) {
                    return .success(try files.entries(in: directory))
                } catch {
                    return .failure(error)
                }
            }.value
            // A newer listing of the same folder replaced this one.
            guard generation[directory] == next else { return }
            switch result {
            case .success(let entries): listings[directory] = .loaded(entries)
            case .failure(let problem): listings[directory] = .failed(problem)
            }
            rebuildRows()
        }
    }

    private func canonical(_ path: String) -> String {
        path == root ? root : (LocalFileWorkspace.canonicalPath(path) ?? path)
    }

    // MARK: Rows

    /// A link to a folder that is the root, one above it, or one of the
    /// folders it is shown in.
    func leadsBack(_ entry: FileEntry) -> Bool {
        guard entry.isSymbolicLink, let target = entry.target else { return false }
        var branch = [root]
        var folder = (entry.path as NSString).deletingLastPathComponent
        while folder.count > root.count, folder.hasPrefix(root) {
            branch.append(canonical(folder))
            folder = (folder as NSString).deletingLastPathComponent
        }
        return SymlinkCycle.isCycle(target: target, branch: branch)
    }

    private func rebuildRows() {
        var result = [Row(id: root + "/…root", depth: 0, kind: .root(isExpanded: isRootExpanded))]
        if isRootExpanded { append(children: root, depth: 1, into: &result) }
        rows = result
    }

    private func append(children directory: String, depth: Int, into result: inout [Row]) {
        switch listings[directory] {
        case .none:
            return
        case .loading:
            result.append(Row(id: directory + "/…loading", depth: depth, kind: .loading))
        case .failed(let problem):
            result.append(Row(id: directory + "/…problem", depth: depth, kind: .problem(problem.description)))
        case .loaded(let entries):
            if entries.isEmpty, directory != root {
                result.append(Row(id: directory + "/…empty", depth: depth, kind: .empty))
            }
            for entry in entries.prefix(Self.rowLimitPerFolder) {
                let isOpen = expanded.contains(entry.path)
                let back = entry.isSymbolicLink && entry.isDirectory && leadsBack(entry)
                result.append(
                    Row(id: entry.path, depth: depth, kind: .entry(entry, isExpanded: isOpen, leadsBack: back)))
                if isOpen && entry.isDirectory { append(children: entry.path, depth: depth + 1, into: &result) }
            }
            if entries.count > Self.rowLimitPerFolder {
                result.append(
                    Row(id: directory + "/…more", depth: depth, kind: .more(entries.count - Self.rowLimitPerFolder)))
            }
        }
    }
}
