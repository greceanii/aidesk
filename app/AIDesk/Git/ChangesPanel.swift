import AIDeskCore
import SwiftUI

/// The side panel's Changes tab (07.6): the shown workspace's branch and its
/// changes, in the groups Git keeps apart — conflicts, staged, changed in
/// the work tree, untracked. A click shows a change's diff in the editor.
///
/// Read-only: nothing here stages, commits or discards (user decision
/// 2026-10-20); the agents or the user commit in a terminal.
struct ChangesPanel: View {
    let model: AppModel

    var body: some View {
        Group {
            if let context = model.files, let git = model.shownGit {
                VStack(alignment: .leading, spacing: 0) {
                    ChangesHeader(model: model, context: context, git: git)
                    Rectangle().fill(DesignTokens.separator).frame(height: 1)
                    ChangesBody(model: model, git: git)
                }
                // A short state (no Git, a banner) keeps the panel's full height.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                Text("Choose a project to see its changes.")
                    .foregroundStyle(DesignTokens.textMuted)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("changes-panel")
        .onAppear { model.updateGitInterest() }
        .onDisappear { model.updateGitInterest() }
    }
}

/// Whose changes these are: the environment, its branch, a refresh.
private struct ChangesHeader: View {
    let model: AppModel
    let context: FilesContext
    let git: WorkspaceGit

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(context.environment)
                        .font(DesignTokens.bodyFont.weight(.semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .layoutPriority(1)
                        .accessibilityIdentifier("changes-environment")
                    RepositoryPicker(model: model)
                }
                Text(branchLine)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(context.root)
                    .accessibilityIdentifier("changes-branch")
            }
            Spacer(minLength: 4)
            if git.isRefreshing {
                ProgressView().controlSize(.small)
            }
            Button {
                git.refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .help("Read the status again (it also follows file changes by itself)")
            .accessibilityLabel("Refresh Changes")
            .accessibilityIdentifier("changes-refresh")
            ViewOptionsButton(model: model)
        }
        .padding(.horizontal, DesignTokens.space10)
        .padding(.top, DesignTokens.space8)
        .padding(.bottom, DesignTokens.space6)
    }

    /// "⎇ main · ↑2 ↓1 · 12 changes".
    private var branchLine: String {
        var parts: [String] = []
        if let head = git.status?.head ?? git.head { parts.append("⎇ " + head.title) }
        if let status = git.status {
            if status.isUnborn { parts.append("no commits yet") }
            if status.ahead > 0 || status.behind > 0 { parts.append("↑\(status.ahead) ↓\(status.behind)") }
            let count = status.changes.count + status.omittedChanges
            parts.append(count == 0 ? "no changes" : count == 1 ? "1 change" : "\(count) changes")
        }
        return parts.isEmpty ? (context.root as NSString).abbreviatingWithTildeInPath : parts.joined(separator: " · ")
    }
}

/// Which repository inside the project's folder the tab shows (phase 11,
/// P2.A): only when the folder holds two or more.
private struct RepositoryPicker: View {
    let model: AppModel

    var body: some View {
        if let project = model.currentProjectID, let workspace = model.files?.workspace,
            workspace == model.workspaceIDs[project],
            !model.projectRepositories.shownRepositories(of: project).isEmpty
        {
            let list = model.projectRepositories.shownRepositories(of: project)
            // A folder that is no repository itself shows none until one is chosen.
            let shown = model.changesRepository
            Menu {
                ForEach(list) { repository in
                    Toggle(
                        isOn: Binding(
                            get: { repository.id == shown?.id },
                            set: { _ in
                                model.chooseChangesRepository(
                                    repository.holdsProjectFolder ? nil : repository.id, for: workspace)
                            })
                    ) {
                        Text(repository.name + (repository.head.map { "  ⎇ " + $0.title } ?? ""))
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    if let shown { RepositorySquare(index: model.markIndex(of: shown, in: project)) }
                    Text(shown?.name ?? "Choose a repository")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .fixedSize(horizontal: false, vertical: true)
            .help("The repository whose changes are shown")
            .accessibilityLabel("Repository")
            .accessibilityValue(shown?.name ?? "none")
            .accessibilityIdentifier("changes-repository")
        }
    }
}

/// A repository's colour square (phase 11): its mark colour, beside its name.
struct RepositorySquare: View {
    let index: Int
    var size: CGFloat = 8

    var body: some View {
        RoundedRectangle(cornerRadius: DesignTokens.controlRadius / 2)
            .fill(DesignTokens.markColor(index))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// View Options (phase 15): Group By → Directory, kept per project. No
/// shortcut: ⌃P belongs to the shell and Claude Code.
private struct ViewOptionsButton: View {
    let model: AppModel

    var body: some View {
        let project = model.currentProjectID
        let isGrouped = model.changesGrouping.isGrouped(project)
        Menu {
            Section("Group By") {
                Toggle(
                    "Directory",
                    isOn: Binding(
                        get: { isGrouped },
                        set: { isOn in project.map { model.changesGrouping.setGrouped($0, isOn) } }))
            }
        } label: {
            Image(systemName: "eye")
                .foregroundStyle(isGrouped ? DesignTokens.accent : DesignTokens.textMuted)
                .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
        }
        .menuStyle(.button)
        .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius, isOn: isGrouped))
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(project == nil)
        .help("View Options")
        .accessibilityLabel("View Options")
        .accessibilityValue(isGrouped ? "grouped by directory" : "flat")
        .accessibilityIdentifier("changes-view-options")
    }
}

private struct ChangesBody: View {
    let model: AppModel
    let git: WorkspaceGit

    var body: some View {
        switch git.state {
        case .unknown, .checking:
            note("Looking for Git…")
        case .gitMissing:
            note(GitProblem.gitNotFound.description)
        case .noRepository:
            banner(
                .info, "This folder is not in a Git repository.",
                "Changes and diffs appear when the folder is in a Git repository. AIDesk never runs git init.",
                id: "changes-no-repository")
        case .folderMissing:
            banner(
                .warning, "The folder is gone",
                "\(git.folder) was deleted or moved outside AIDesk. Nothing is recreated; its sessions and open "
                    + "files stay as they are. A removed worktree's record goes with `git worktree prune` in a "
                    + "terminal.", id: "changes-missing")
        case .failed(let reason):
            banner(.error, "Git failed", reason, id: "changes-failed")
        case .repository:
            VStack(alignment: .leading, spacing: 0) {
                if let other = git.otherRepository {
                    banner(
                        .warning, "Another repository",
                        "This folder now belongs to the repository at \(other). The sessions stay bound to the "
                            + "folder.", id: "changes-other-repository")
                }
                if let problem = git.statusProblem {
                    banner(.error, "The status could not be read", problem, id: "changes-problem")
                }
                if let status = git.status {
                    ChangesList(model: model, status: status)
                } else {
                    note("Reading the status…")
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(DesignTokens.textMuted)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("changes-note")
    }

    private func banner(_ kind: FeedbackKind, _ title: String, _ detail: String, id: String) -> some View {
        FeedbackBanner(kind: kind) {
            HStack(alignment: .top, spacing: DesignTokens.space6) {
                Image(systemName: kind.symbol)
                    .foregroundStyle(kind.foreground)
                VStack(alignment: .leading, spacing: DesignTokens.space2) {
                    Text(title)
                        .font(DesignTokens.secondaryStrongFont)
                        .foregroundStyle(DesignTokens.textPrimary)
                    Text(detail)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DesignTokens.space8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

/// The groups and their rows; a group with nothing in it is left out.
/// Grouped by directory, each group's files sit in a folder tree.
private struct ChangesList: View {
    let model: AppModel
    let status: GitStatus
    /// Folded folders, as "group/path".
    @State private var folded: Set<String> = []

    var body: some View {
        if status.isClean {
            Text("No changes in this work tree.")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(10)
                .accessibilityIdentifier("changes-clean")
        } else {
            let open = model.files.flatMap { model.documents.diffs[$0.workspace] }?.key
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(GitChangeGroup.allCases, id: \.self) { group in
                        let changes = status.changes(in: group)
                        if !changes.isEmpty {
                            Text("\(group.title) · \(changes.count)")
                                .font(DesignTokens.secondaryStrongFont)
                                .foregroundStyle(DesignTokens.textMuted)
                                .padding(.horizontal, DesignTokens.space6)
                                .padding(.top, DesignTokens.space8)
                                .padding(.bottom, DesignTokens.space2)
                                .accessibilityIdentifier("changes-group-\(group.rawValue)")
                            if isGrouped {
                                ForEach(ChangeTree(changes).rows(folded: folded(in: group))) { item in
                                    switch item {
                                    case .folder(let folder, let depth):
                                        ChangeFolderRow(
                                            folder: folder, depth: depth,
                                            isOpen: !folded.contains(key(group, folder.path))
                                        ) { toggle(group, folder.path) }
                                    case .change(let change, let depth):
                                        changeRow(change, group: group, open: open, depth: depth)
                                    }
                                }
                            } else {
                                ForEach(changes, id: \.path) { change in
                                    changeRow(change, group: group, open: open, depth: nil)
                                }
                            }
                        }
                    }
                    if status.omittedChanges > 0 {
                        Text("… \(status.omittedChanges) more changes not listed (use a terminal)")
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textMuted)
                            .padding(6)
                    }
                }
                .padding(.horizontal, DesignTokens.rowSelectionInset)
                .padding(.bottom, 8)
            }
            .accessibilityIdentifier("changes-list")
        }
    }

    private var isGrouped: Bool { model.changesGrouping.isGrouped(model.currentProjectID) }

    private func changeRow(_ change: GitChange, group: GitChangeGroup, open: DiffDocument.Key?, depth: Int?)
        -> some View
    {
        ChangeRow(
            change: change, group: group, isSelected: open?.path == change.path && open?.group == group, depth: depth
        )
        .onTapGesture { model.openDiff(change, in: group) }
        .contextMenu { ChangeActions(model: model, change: change, group: group) }
    }

    private func key(_ group: GitChangeGroup, _ path: String) -> String { group.rawValue + "/" + path }

    private func folded(in group: GitChangeGroup) -> Set<String> {
        let prefix = group.rawValue + "/"
        return Set(folded.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
    }

    private func toggle(_ group: GitChangeGroup, _ path: String) {
        let key = key(group, path)
        if folded.contains(key) { folded.remove(key) } else { folded.insert(key) }
    }
}

/// A folder of the grouped Changes list: chevron, folder, its joined name
/// and how many changes it holds; a click folds it.
private struct ChangeFolderRow: View {
    let folder: ChangeTree.Folder
    let depth: Int
    let isOpen: Bool
    let toggle: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: DesignTokens.space4) {
            Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                .font(DesignTokens.disclosureFont)
                .foregroundStyle(DesignTokens.textMuted)
                .frame(width: DesignTokens.space10)
            Image(systemName: "folder")
                .foregroundStyle(DesignTokens.textLink)
                .imageScale(.small)
            Text(folder.name)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(verbatim: "\(folder.count)")
                .font(DesignTokens.secondaryFont)
                .monospacedDigit()
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(.leading, DesignTokens.space6 + CGFloat(depth) * DesignTokens.treeIndent)
        .padding(.trailing, DesignTokens.space6)
        .frame(height: DesignTokens.rowHeight)
        .background(RowBackground(isSelected: false, isHovered: isHovered))
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: toggle)
        .help(folder.path)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("change-folder-row")
        .accessibilityLabel(folder.path)
        .accessibilityValue("\(folder.count) changes, \(isOpen ? "open" : "folded")")
    }
}

/// "M  BillingController.php  src/Http" in the status colour.
private struct ChangeRow: View {
    let change: GitChange
    let group: GitChangeGroup
    let isSelected: Bool
    /// The tree level when grouped by directory: the folder is then left out.
    var depth: Int?
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    private var kind: GitChange.Kind { GitStatus.kind(of: change, in: group) ?? .modified }

    var body: some View {
        content
            .padding(.leading, DesignTokens.space6 + CGFloat(depth.map { $0 + 1 } ?? 0) * DesignTokens.treeIndent)
            .padding(.trailing, DesignTokens.space6)
            .frame(height: DesignTokens.rowHeight)
            .background(RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .help(change.originalPath.map { "\($0) → \(change.path)" } ?? change.path)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("change-row")
            .accessibilityLabel(change.path)
            .accessibilityValue(accessibleValue)
    }

    private var content: some View {
        let colour: ThemeColor = DesignTokens.fileStatusColor(for: kind)
        let folder = (change.path as NSString).deletingLastPathComponent
        return HStack(spacing: DesignTokens.space6) {
            Text(Self.letter(kind))
                .font(DesignTokens.markFont.weight(.semibold))
                .foregroundStyle(colour)
                .frame(width: DesignTokens.space12)
            Text(change.fileName)
                .foregroundStyle(colour)
                .strikethrough(kind == .deleted)
                .lineLimit(1)
                .layoutPriority(1)
            if let original = change.originalPath, group == .staged {
                Text("← " + (original as NSString).lastPathComponent)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
            }
            if depth == nil {
                Text(folder)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(isSelected ? DesignTokens.textMuted : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer(minLength: 0)
        }
    }

    private var accessibleValue: String {
        let shown = isSelected ? ", shown" : ""
        return Self.word(kind) + ", " + group.title + shown
    }

    static func letter(_ kind: GitChange.Kind) -> String {
        switch kind {
        case .added: "A"
        case .modified: "M"
        case .deleted: "D"
        case .renamed: "R"
        case .copied: "C"
        case .typeChanged: "T"
        case .untracked: "?"
        case .conflicted: "U"
        }
    }

    static func word(_ kind: GitChange.Kind) -> String {
        switch kind {
        case .added: "added"
        case .modified: "modified"
        case .deleted: "deleted"
        case .renamed: "renamed"
        case .copied: "copied"
        case .typeChanged: "type changed"
        case .untracked: "untracked"
        case .conflicted: "conflict"
        }
    }
}

/// A change's menu: its diff, the file, its path. Nothing that changes Git.
private struct ChangeActions: View {
    let model: AppModel
    let change: GitChange
    let group: GitChangeGroup

    var body: some View {
        let path = model.shownGit?.location.map { LocalFileWorkspace.join($0.topLevel, change.path) }
        let exists = path.map { FileManager.default.fileExists(atPath: $0) } ?? false
        Button("Show Diff") { model.openDiff(change, in: group) }
        Button("Open File") { model.openChangedFile(change) }
            .disabled(!exists)
        Divider()
        Button("Copy Path") { path.map(FileActions.copy) }
        Button("Copy Relative Path") { FileActions.copy(change.path) }
        Button("Show in Finder") { path.map(FileActions.reveal) }
            .disabled(!exists)
    }
}
