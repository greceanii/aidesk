import AIDeskCore
import AppKit
import SwiftUI

/// The file tree of the shown workspace in the side panel (06.1, 06.2): its
/// folder and environment on top, "Find File" (Cmd+P), then the lazy tree
/// or the search results.
struct FilesPanel: View {
    let model: AppModel

    var body: some View {
        if let context = model.files, let tree = model.fileTree, let search = model.fileSearch {
            VStack(alignment: .leading, spacing: 0) {
                FilesHeader(context: context)
                FileSearchBox(model: model, search: search)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                Rectangle().fill(DesignTokens.separator).frame(height: 1)
                if search.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    FileTreeList(model: model, tree: tree)
                } else {
                    FileSearchResults(model: model, search: search)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("files-panel")
            .task(id: context.workspace) { model.showFileTree() }
            .fileDialogs(model: model)
        } else {
            Text("Choose a project to see its files.")
                .foregroundStyle(DesignTokens.textMuted)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Whose files these are: the project and the environment (06.1).
private struct FilesHeader: View {
    let context: FilesContext

    var body: some View {
        // The folder's path is on the tree's root row (phase 11).
        HStack(spacing: 4) {
            Text(context.projectName)
                .font(DesignTokens.bodyFont.weight(.semibold))
                .foregroundStyle(DesignTokens.textPrimary)
            Text("· \(context.environment)")
                .foregroundStyle(DesignTokens.textMuted)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

/// The search field: typing searches file names of this workspace only;
/// ↑ / ↓ move through the results, Return opens one, Escape clears.
private struct FileSearchBox: View {
    let model: AppModel
    @Bindable var search: FileSearch

    var body: some View {
        @Bindable var shell = model.shell
        FileSearchField(
            text: $search.query, focusRequest: shell.fileSearchFocusRequest, focusTaken: $shell.fileSearchFocusTaken,
            onMove: { model.moveFileSearchHighlight(by: $0) },
            onSubmit: {
                let results = search.results
                guard !results.isEmpty else { return }
                let index = min(model.shell.fileSearchHighlight, results.count - 1)
                model.openFile(LocalFileWorkspace.join(search.root, results[index].path))
                search.query = ""
            },
            onCancel: {
                search.query = ""
                model.shell.terminalFocusRequest += 1
            }
        )
        .frame(height: DesignTokens.rowHeight)
        .onChange(of: search.query) { model.shell.fileSearchHighlight = 0 }
    }
}

/// An AppKit search field, so the arrows, Return and Escape reach the panel
/// while the field keeps the focus (as the session popup's field).
private struct FileSearchField: NSViewRepresentable {
    @Binding var text: String
    let focusRequest: Int
    /// The last request a field took (`ShellState.fileSearchFocusTaken`).
    @Binding var focusTaken: Int
    let onMove: (Int) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = "Find File · ⌘P"
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.controlSize = .small
        field.setAccessibilityIdentifier("file-search")
        takeFocusIfRequested(field)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        takeFocusIfRequested(field)
    }

    /// Takes the keyboard focus for a request no field took yet; deferred,
    /// because a new field is put into the window after this update.
    private func takeFocusIfRequested(_ field: NSSearchField) {
        guard focusTaken != focusRequest else { return }
        focusTaken = focusRequest
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: FileSearchField

        init(_ parent: FileSearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)): parent.onMove(1)
            case #selector(NSResponder.moveUp(_:)): parent.onMove(-1)
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false
            }
            return true
        }
    }
}

/// The search results: the file name, then its folder.
private struct FileSearchResults: View {
    let model: AppModel
    let search: FileSearch

    var body: some View {
        let highlight = model.shell.fileSearchHighlight
        VStack(alignment: .leading, spacing: 0) {
            Text(status)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .accessibilityIdentifier("file-search-status")
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(search.results.enumerated()), id: \.element.path) { index, match in
                            SearchRow(
                                path: match.path, isHighlighted: index == min(highlight, search.results.count - 1)
                            )
                            .id(match.path)
                            .onTapGesture { model.openFile(LocalFileWorkspace.join(search.root, match.path)) }
                            .islandContextMenu(model: model) {
                                PathActions.entries(
                                    model: model, path: LocalFileWorkspace.join(search.root, match.path))
                            }
                            .copyReferences(
                                model: model, path: LocalFileWorkspace.join(search.root, match.path), isDirectory: false
                            )
                        }
                    }
                    .padding(.horizontal, DesignTokens.rowSelectionInset)
                }
                .onChange(of: highlight) { _, index in
                    guard search.results.indices.contains(index) else { return }
                    proxy.scrollTo(search.results[index].path)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("file-search-results")
    }

    private var status: String {
        switch search.indexState {
        case .none, .building: return "Listing the files of this folder…"
        case .failed(let reason): return "Not searched: \(reason)"
        case .ready(let files, let isComplete, let unreadable):
            var text = "\(search.results.count) of \(files) files"
            if !isComplete { text += " · stopped at \(files): narrow the folder" }
            if unreadable > 0 { text += " · \(unreadable) folders not readable" }
            return text + " · generated folders skipped"
        }
    }
}

private struct SearchRow: View {
    let path: String
    let isHighlighted: Bool
    @State private var isHovered = false

    var body: some View {
        let name = (path as NSString).lastPathComponent
        let folder = (path as NSString).deletingLastPathComponent
        HStack(spacing: 6) {
            Image(systemName: "doc.text")
                .imageScale(.small)
                .foregroundStyle(DesignTokens.fileTypeColor(of: name))
            Text(name)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            Text(folder)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(height: DesignTokens.rowHeight)
        .background { RowBackground(isSelected: isHighlighted, isHovered: isHovered) }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .help(path)
        // A button, as the tree's rows: VoiceOver and the UI tests read its
        // label (a plain combined group exposes none).
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("file-search-row")
        .accessibilityLabel(path)
        .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
    }
}

/// The lazy tree: only listed folders have rows.
private struct FileTreeList: View {
    let model: AppModel
    let tree: FileTree
    @FocusState private var isFocused: Bool

    var body: some View {
        if case .failed(let problem) = tree.rootListing {
            VStack(spacing: 8) {
                Image(systemName: "folder.badge.questionmark")
                    .foregroundStyle(DesignTokens.textMuted)
                Text("\(problem.description) AIDesk does not create or change the folder.")
                    .foregroundStyle(DesignTokens.textMuted)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("files-root-problem")
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView([.vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(tree.rows) { row in
                            TreeRow(model: model, tree: tree, row: row, onSelect: { isFocused = true })
                        }
                    }
                    .padding(.horizontal, DesignTokens.rowSelectionInset)
                    .padding(.vertical, 4)
                }
                .focusable()
                .focusEffectDisabled()
                .focused($isFocused)
                .onKeyPress(.downArrow) {
                    tree.moveSelection(by: 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    tree.moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    if let file = tree.expandSelection() { model.openFile(file) }
                    return .handled
                }
                .onKeyPress(.leftArrow) {
                    tree.collapseSelection()
                    return .handled
                }
                .onKeyPress(.return) {
                    if let file = tree.activateSelection() { model.openFile(file) }
                    return .handled
                }
                .onKeyPress(keys: ["c"]) { press in
                    guard press.modifiers == [.command, .shift] else { return .ignored }
                    model.copySelectedPath()
                    return .handled
                }
                .onKeyPress(keys: [.delete]) { press in
                    guard press.modifiers == .command, let path = tree.selection else { return .ignored }
                    model.requestDelete(path, isDirectory: tree.isFolder(path))
                    return .handled
                }
                .onChange(of: tree.selection) { _, selection in
                    if let selection { proxy.scrollTo(selection) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("file-tree")
        }
    }
}

private struct TreeRow: View {
    let model: AppModel
    let tree: FileTree
    let row: FileTree.Row
    let onSelect: () -> Void
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        HStack(spacing: 4) {
            content
            Spacer(minLength: 0)
        }
        .padding(.leading, CGFloat(row.depth) * 14 + 4)
        .padding(.trailing, 4)
        .frame(height: DesignTokens.rowHeight)
        .background { RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey) }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { activate() }
    }

    private var isSelected: Bool {
        if case .entry(let entry, _, _) = row.kind { return tree.selection == entry.path }
        return false
    }

    @ViewBuilder
    private var content: some View {
        switch row.kind {
        case .root(let isExpanded):
            RootLabel(root: tree.root, isExpanded: isExpanded)
                .islandContextMenu(model: model) {
                    PathActions.entries(model: model, path: tree.root, isDirectory: true, isRoot: true)
                }
                .copyReferences(model: model, path: tree.root, isDirectory: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("files-root")
                .accessibilityLabel("\((tree.root as NSString).lastPathComponent) \(tree.root)")
                .accessibilityValue(isExpanded ? "expanded" : "collapsed")
                .accessibilityAddTraits(.isButton)
        case .entry(let entry, let isExpanded, let leadsBack):
            EntryLabel(
                entry: entry, isExpanded: isExpanded, leadsBack: leadsBack,
                repository: entry.isDirectory ? model.nestedRepository(at: entry.path) : nil,
                markIndex: model.currentProjectID.flatMap { project in
                    model.nestedRepository(at: entry.path).map { model.markIndex(of: $0, in: project) }
                }
            )
            .islandContextMenu(model: model) {
                PathActions.entries(model: model, path: entry.path, isDirectory: entry.isDirectory)
            }
            .copyReferences(model: model, path: entry.path, isDirectory: entry.isDirectory)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(entry.isDirectory ? "tree-folder" : "tree-file")
            .accessibilityLabel(entry.name)
            .accessibilityValue(accessibilityValue(entry, isExpanded: isExpanded, leadsBack: leadsBack))
            .accessibilityAddTraits(.isButton)
        case .loading:
            Text("Loading…")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.leading, 18)
        case .problem(let text):
            Label(text, systemImage: "lock")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textWarning)
                .lineLimit(1)
                .help(text)
                .padding(.leading, 18)
                .accessibilityIdentifier("tree-problem")
        case .empty:
            Text("Empty folder")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.leading, 18)
        case .more(let count):
            Text("\(count) more — use Find File (⌘P)")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.leading, 18)
        }
    }

    private func activate() {
        if case .root = row.kind {
            onSelect()
            tree.toggleRoot()
            return
        }
        guard case .entry(let entry, _, _) = row.kind else { return }
        onSelect()
        tree.selection = entry.path
        if entry.isDirectory {
            tree.toggle(entry)
        } else if entry.kind == .file {
            model.openFile(entry.path)
        }
    }

    private func accessibilityValue(_ entry: FileEntry, isExpanded: Bool, leadsBack: Bool) -> String {
        var parts: [String] = []
        if entry.isDirectory { parts.append(isExpanded ? "expanded" : "collapsed") }
        if entry.isGenerated { parts.append("generated") }
        if entry.isSymbolicLink { parts.append(leadsBack ? "link to a folder above" : "link") }
        return parts.joined(separator: ", ")
    }
}

/// Chevron, icon and name of a tree row; generated folders are dimmed.
private struct EntryLabel: View {
    let entry: FileEntry
    let isExpanded: Bool
    let leadsBack: Bool
    /// A repository inside the project's folder is marked with its square
    /// and branch (phase 11, P2.A).
    var repository: ProjectRepository?
    var markIndex: Int?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .font(DesignTokens.disclosureFont)
                .foregroundStyle(DesignTokens.textMuted)
                .frame(width: 12)
                .opacity(entry.isDirectory && !leadsBack ? 1 : 0)
            if let markIndex { RepositorySquare(index: markIndex) }
            Image(systemName: icon)
                .imageScale(.small)
                .foregroundStyle(iconColor)
            Text(entry.name)
                .foregroundStyle(
                    entry.isGenerated || entry.kind == .other ? DesignTokens.textMuted : DesignTokens.textPrimary
                )
                .lineLimit(1)
                .truncationMode(.middle)
            if entry.isSymbolicLink {
                Image(systemName: leadsBack ? "arrow.uturn.up" : "arrow.turn.down.right")
                    .imageScale(.small)
                    .foregroundStyle(DesignTokens.textMuted)
                    .help(linkHelp)
            }
            if let head = repository?.head {
                Spacer(minLength: 4)
                Label(head.title, systemImage: "arrow.triangle.branch")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help("A repository of its own, on \(head.title)")
                    .accessibilityIdentifier("tree-repository-branch")
            }
        }
        .help(entry.isGenerated ? "\(entry.name) — generated; left out of Find File" : entry.path)
    }

    /// Folders blue, a file in the colour of its type (phase 11, P4.A).
    private var iconColor: ThemeColor {
        if entry.isDirectory { return entry.isGenerated ? DesignTokens.textMuted : DesignTokens.textLink }
        return entry.isGenerated ? DesignTokens.textMuted : DesignTokens.fileTypeColor(of: entry.name)
    }

    private var icon: String {
        switch entry.kind {
        case .directory: isExpanded ? "folder.fill" : "folder"
        case .file: "doc"
        case .other: "questionmark.square.dashed"
        }
    }

    private var linkHelp: String {
        guard let target = entry.target else { return "A link whose target is missing" }
        return leadsBack
            ? "A link to \(target.abbreviatingHome), a folder above it: not expanded, so the tree does not loop"
            : "A link to \(target.abbreviatingHome)"
    }
}

/// The tree's first row: the workspace's folder, its name and its path (phase 11).
private struct RootLabel: View {
    let root: String
    let isExpanded: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .font(DesignTokens.disclosureFont)
                .foregroundStyle(DesignTokens.textMuted)
                .frame(width: 12)
            Image(systemName: isExpanded ? "folder.fill" : "folder")
                .imageScale(.small)
                .foregroundStyle(DesignTokens.textLink)
            Text((root as NSString).lastPathComponent)
                .font(DesignTokens.bodyFont.weight(.semibold))
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            Text(root.abbreviatingHome)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
        }
        .help(root)
    }
}

extension View {
    /// The Copy Path/Reference… list of a row, open while
    /// `ShellState.copyingReference` is its path.
    fileprivate func copyReferences(model: AppModel, path: String, isDirectory: Bool) -> some View {
        popover(
            isPresented: Binding(
                get: { model.shell.copyingReference == path },
                set: { if !$0, model.shell.copyingReference == path { model.shell.copyingReference = nil } }),
            arrowEdge: .leading
        ) {
            CopyReferences(model: model, references: model.pathReferences(of: path, isDirectory: isDirectory))
        }
    }
}

/// Copy Path/Reference… (phase 11): each form of the path with its value;
/// a click copies it and closes the list.
private struct CopyReferences: View {
    let model: AppModel
    let references: PathReferences

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Copy")
                .font(DesignTokens.bodyFont.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
            ForEach(references.items) { item in
                Button {
                    FileActions.copy(item.value)
                    model.shell.copyingReference = nil
                } label: {
                    HStack(spacing: 12) {
                        Text(item.title)
                            .foregroundStyle(DesignTokens.textPrimary)
                            .frame(width: 170, alignment: .leading)
                        Text(item.value)
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textMuted)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: DesignTokens.rowHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background { HoverRow() }
                .help(item.value)
                .accessibilityIdentifier("copy-reference")
                .accessibilityLabel("\(item.title): \(item.value)")
            }
        }
        .padding(8)
        .frame(width: 520)
    }
}

/// A list row's hover background in a popover.
private struct HoverRow: View {
    @State private var isHovered = false

    var body: some View {
        RowBackground(isSelected: false, isHovered: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// What can be done to a path of the tree or the search.
@MainActor
private enum PathActions {
    /// `isRoot`: the workspace's own folder, without Rename or Delete.
    @MenuBuilder static func entries(model: AppModel, path: String, isDirectory: Bool = false, isRoot: Bool = false)
        -> [MenuEntry]
    {
        // A folder that is a repository: its branches (phase 11, the user, 2026-10-28).
        if isDirectory, let project = model.currentProjectID,
            let repository = model.projectRepositories.repository(at: path, in: project),
            model.branchRepositories.contains(where: { $0.id == repository.id })
        {
            // The top bar's branch popup with this repository's branches open (the user, 2026-10-28).
            MenuEntry.button("Branches…") { model.showBranches(opening: repository.id) }
            MenuEntry.divider
        }
        MenuEntry.submenu("New") {
            MenuEntry.button("File…") { model.requestNewItem(folder: false, at: path, isDirectory: isDirectory) }
            MenuEntry.button("Folder…") { model.requestNewItem(folder: true, at: path, isDirectory: isDirectory) }
        }
        MenuEntry.divider
        if !isDirectory {
            MenuEntry.button("Open") { model.openFile(path) }
        }
        let target = model.pathTarget
        MenuEntry.button(
            target.map { "Insert @Path in “\($0.title)”" } ?? "Insert @Path in Terminal", isEnabled: target != nil
        ) { model.insertPath(path, asMention: true) }
        MenuEntry.button(
            target.map { "Insert Path in “\($0.title)”" } ?? "Insert Path in Terminal", isEnabled: target != nil
        ) { model.insertPath(path, asMention: false) }
        MenuEntry.divider
        MenuEntry.button("Copy Path/Reference…", shortcut: KeyboardShortcut("c", modifiers: [.command, .shift])) {
            model.shell.copyingReference = path
        }
        MenuEntry.button("Show in Finder") { FileActions.reveal(path) }
        if !isRoot {
            MenuEntry.divider
            MenuEntry.button("Rename…") { model.requestRename(path, isDirectory: isDirectory) }
            MenuEntry.button("Delete…", shortcut: KeyboardShortcut(.delete, modifiers: .command), isDestructive: true) {
                model.requestDelete(path, isDirectory: isDirectory)
            }
        }
    }
}
