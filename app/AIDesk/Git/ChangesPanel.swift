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
                Text(context.environment)
                    .font(DesignTokens.bodyFont.weight(.semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(1)
                    .accessibilityIdentifier("changes-environment")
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
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .help("Read the status again (it also follows file changes by itself)")
            .accessibilityLabel("Refresh Changes")
            .accessibilityIdentifier("changes-refresh")
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 6)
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
            note("This folder is not in a Git repository.")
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
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DesignTokens.secondaryFont.weight(.semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(detail)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

/// The groups and their rows; a group with nothing in it is left out.
private struct ChangesList: View {
    let model: AppModel
    let status: GitStatus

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
                                .font(DesignTokens.secondaryFont.weight(.semibold))
                                .foregroundStyle(DesignTokens.textMuted)
                                .padding(.horizontal, 6)
                                .padding(.top, 8)
                                .padding(.bottom, 2)
                                .accessibilityIdentifier("changes-group-\(group.rawValue)")
                            ForEach(changes, id: \.path) { change in
                                ChangeRow(
                                    change: change, group: group,
                                    isSelected: open?.path == change.path && open?.group == group
                                )
                                .onTapGesture { model.openDiff(change, in: group) }
                                .contextMenu { ChangeActions(model: model, change: change, group: group) }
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
}

/// "M  BillingController.php  src/Http" in the status colour.
private struct ChangeRow: View {
    let change: GitChange
    let group: GitChangeGroup
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    private var kind: GitChange.Kind { GitStatus.kind(of: change, in: group) ?? .modified }

    var body: some View {
        content
            .padding(.horizontal, 6)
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
        return HStack(spacing: 6) {
            Text(Self.letter(kind))
                .font(DesignTokens.markFont.weight(.semibold))
                .foregroundStyle(colour)
                .frame(width: 12)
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
            Text(folder)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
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
