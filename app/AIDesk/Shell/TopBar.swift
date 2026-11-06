import AIDeskCore
import SwiftUI

/// The top bar (14.5): on `windowBackground` without a border, where a title
/// bar would be, as the IDE's main toolbar. It shows the selected project's
/// name, the shown workspace's environment, folder and branch (phase 07) and
/// the window's actions. Its empty part moves the window and zooms it on a double click
/// (`windowTitleBarBehaviour`).
struct TopBar: View {
    let model: AppModel
    let isFullScreen: Bool

    /// Room for the close, minimize and zoom buttons on the left.
    private static let windowControlsWidth: CGFloat = 78

    var body: some View {
        HStack(spacing: 4) {
            HeaderToggle(
                symbol: "sidebar.left", label: "Projects", isOn: model.shell.isSidebarVisible,
                identifier: "toggle-sidebar"
            ) { model.shell.isSidebarVisible.toggle() }
            .topBarControl("toggle-sidebar", shell: model.shell)
            if let project = model.selectedProject {
                ProjectTitle(model: model, project: project)
                    .padding(.leading, 6)
            }
            Spacer(minLength: 12)
            if let elsewhere = model.attentionElsewhere {
                AttentionBanner(model: model, item: elsewhere.item, entry: elsewhere.entry)
                    .layoutPriority(-1)
                Spacer(minLength: 12)
            }
            ToolIcons(model: model)
            if model.selectedProject != nil {
                NewSessionMenu(model: model, label: "Session")
                    .topBarControl("new-session", shell: model.shell)
                HeaderToggle(
                    symbol: "rectangle.split.2x1", label: "Split (⌘D, ⇧⌘D)", isOn: model.isSplitOpen,
                    identifier: "toggle-split"
                ) { model.isSplitOpen ? model.closeSplit() : model.openSplit() }
                .topBarControl("toggle-split", shell: model.shell)
            }
            HeaderToggle(
                symbol: "sidebar.right", label: "Side Panel (⌘B)",
                isOn: model.shell.isSidePanelShown(split: model.isSplitOpen), identifier: "toggle-side-panel"
            ) { model.shell.toggleSidePanel(split: model.isSplitOpen) }
            .topBarControl("toggle-side-panel", shell: model.shell)
        }
        .padding(.leading, isFullScreen ? 10 : Self.windowControlsWidth)
        .padding(.trailing, 10)
        .frame(height: DesignTokens.topBarHeight)
        .windowTitleBarBehaviour()
        // A repository row's branches and the right-click menus at the
        // pointer, and the branch actions of both popups (phase 11).
        .islandPopup(
            isPresented: model.shell.repositoryPopup != nil, edge: .bottom, alignsLeading: true,
            at: model.shell.repositoryPopup?.point, contentID: model.shell.repositoryPopup?.id,
            onClose: { model.shell.repositoryPopup = nil },
            content: {
                if let request = model.shell.repositoryPopup { BranchPopup(model: model, request: request) }
            }
        )
        .islandMenuHost(model: model)
        .branchDialogs(model: model)
    }
}

/// The oldest session that needs the user and is not on screen (`UX.md`:
/// "Claude in lumen-shop is waiting for a reply · Open"), in the feedback
/// colours of its reason. "Open" shows it; ⇧⌘U walks the whole queue.
struct AttentionBanner: View {
    let model: AppModel
    let item: SessionItem
    let entry: AttentionItem

    var body: some View {
        let kind = entry.reason.feedbackKind
        let project = model.projects.project(item.projectID)?.name ?? ""
        let text =
            "\(item.provider.displayName) in \(project) \(entry.reason.phrase(detail: item.agentStatus.detail))"
        FeedbackBanner(kind: kind, padding: EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 4)) {
            HStack(spacing: 6) {
                Image(systemName: "bell.fill")
                    .imageScale(.small)
                    .foregroundStyle(kind.foreground)
                Text(text)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help("\(text)\n\(item.title)")
                Button("Open") { model.open(item) }
                    .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                    .font(DesignTokens.secondaryFont.weight(.semibold))
                    .padding(.horizontal, 4)
                    .help("Show this session (⇧⌘U shows the next one)")
                    .accessibilityIdentifier("attention-open")
            }
        }
        .topBarControl("attention-banner", shell: model.shell)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text)
        .accessibilityIdentifier("attention-banner")
    }
}

/// The project's name and the shown workspace on one line (07.8): "AIDesk
/// [Worktree · fix-cart] ~/Sites/aidesk.worktrees/fix-cart ⎇ fix/cart" —
/// the same folder as the tree, the editor and the session's pane.
struct ProjectTitle: View {
    let model: AppModel
    let project: Project

    var body: some View {
        let context = model.files
        let folder = context?.root ?? project.rootPath
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(project.name)
                .font(DesignTokens.bodyStrongFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(project.name)
                .accessibilityIdentifier("project-title")
                .layoutPriority(1)
            if let context, context.kind == .worktree {
                FeedbackChip(kind: .info, text: context.environment)
                    .fixedSize()
                    .accessibilityIdentifier("project-environment")
            }
            Text(folder.abbreviatingHome)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
                .help(folder)
                .accessibilityIdentifier("project-path")
            if !model.branchRepositories.isEmpty {
                BranchButton(model: model)
            }
            if !FileManager.default.directoryExists(atPath: folder) {
                // Nothing is recreated: new sessions fail with this reason (`UX.md`, errors).
                Label("Folder not found", systemImage: "exclamationmark.triangle.fill")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textWarning)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("project-missing")
            }
        }
    }
}

/// An icon button of the top bar that shows a panel or the split; the
/// accent colour marks what is shown.
struct HeaderToggle: View {
    let symbol: String
    let label: String
    let isOn: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(
                    width: DesignTokens.iconButtonSize + DesignTokens.space6,
                    height: DesignTokens.iconButtonSize + DesignTokens.space4)
        }
        .buttonStyle(HoverButtonStyle(isOn: isOn))
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "on" : "off")
        .accessibilityIdentifier(identifier)
    }
}

/// The top bar's tool icons (phase 11, P5.C): Search (⌘K), Branches
/// (⌥⌘B), Attention with a dot while a session waits (⇧⌘U), Settings (⌘,).
/// Monochrome; each names itself and its shortcut in its tooltip.
private struct ToolIcons: View {
    let model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: DesignTokens.space2) {
            ToolIcon(symbol: "magnifyingglass", label: "Search Projects and Sessions (⌘K)", identifier: "tool-search") {
                model.shell.isSidebarVisible = true
                model.shell.sessionList = model.shell.sessionList == .everything ? nil : .everything
            }
            if !model.branchRepositories.isEmpty {
                ToolIcon(symbol: "arrow.triangle.branch", label: "Branches (⌥⌘B)", identifier: "tool-branches") {
                    model.showBranches()
                }
            }
            let waiting = model.attention.items.count
            ToolIcon(
                symbol: "bell", label: waiting == 0 ? "No session waits" : "Show the next waiting session (⇧⌘U)",
                identifier: "tool-attention", hasDot: waiting > 0, value: "\(waiting)"
            ) { model.showNextAttention() }
            .disabled(waiting == 0)
            ToolIcon(symbol: "gearshape", label: "Settings (⌘,)", identifier: "tool-settings") { openSettings() }
        }
    }
}

private struct ToolIcon: View {
    let symbol: String
    let label: String
    let identifier: String
    var hasDot = false
    var value = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(
                    width: DesignTokens.iconButtonSize + DesignTokens.space6,
                    height: DesignTokens.iconButtonSize + DesignTokens.space4
                )
                .overlay(alignment: .topTrailing) {
                    if hasDot {
                        Circle()
                            .fill(DesignTokens.statusWarning)
                            .frame(width: DesignTokens.statusDotSize, height: DesignTokens.statusDotSize)
                            .offset(x: -DesignTokens.space2, y: DesignTokens.space2)
                    }
                }
        }
        .buttonStyle(HoverButtonStyle())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityIdentifier(identifier)
    }
}

/// "+ Session": a shell, Claude Code or Codex in the project's shared
/// folder, in one of its attached worktrees, or in a worktree chosen or
/// created in a sheet (phase 07).
struct NewSessionMenu: View {
    let model: AppModel
    var label: String?

    var body: some View {
        IslandMenuButton(alignsLeading: label == nil) {
            MenuEntry.header("Shared folder")
            MenuEntry.button("Shell", identifier: "new-shell") { model.newSession(.shell) }
            MenuEntry.button("Claude Code", identifier: "new-claude") { model.newSession(.claude) }
            MenuEntry.button("Codex", identifier: "new-codex") { model.newSession(.codex) }
            MenuEntry.button("Codex — Full Access", identifier: "new-codex-full-access") {
                model.newSession(.codex, fullAccess: true)
            }
            if let project = model.selectedProject {
                let worktrees = model.worktrees(of: project.id)
                if !worktrees.isEmpty {
                    MenuEntry.divider
                    MenuEntry.header("Worktrees")
                    for workspace in worktrees {
                        let missing = model.isMissingWorktree(workspace.id)
                        MenuEntry.submenu(menuTitle(workspace, missing: missing), isEnabled: !missing) {
                            for provider in SessionProvider.allCases {
                                MenuEntry.button(provider.displayName) {
                                    model.newSession(provider, in: project.id, workspace: workspace.id)
                                }
                            }
                            MenuEntry.button("Codex — Full Access") {
                                model.newSession(.codex, in: project.id, workspace: workspace.id, fullAccess: true)
                            }
                        }
                    }
                }
                MenuEntry.divider
                MenuEntry.button("New Session in Worktree…", identifier: "new-worktree-session") {
                    model.shell.worktreeSheet = project.id
                }
            }
        } label: {
            HStack(spacing: DesignTokens.space4) {
                Image(systemName: "plus")
                if let label {
                    Text(label)
                    Image(systemName: "chevron.down")
                        .font(DesignTokens.disclosureFont)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .modifier(HoverBackground())
        .help("New session in this project: its shared folder or a worktree (⌘T repeats the current agent)")
        .accessibilityLabel("New Session")
        .accessibilityIdentifier(label == nil ? "new-session-tab" : "new-session")
    }

    /// "Worktree · fix-cart (fix/cart)", or that its folder is gone.
    private func menuTitle(_ workspace: Workspace, missing: Bool) -> String {
        var title = model.environmentName(of: workspace.id)
        if let branch = workspace.worktreeBranch { title += " (\(branch))" }
        return missing ? title + " — folder not found" : title
    }
}

/// The status bar (14.5): on `windowBackground` without a border, in
/// `textMuted`. The current session's agent, folder and process state on the
/// left; how many sessions run, in every project, on the right.
struct StatusBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            if let item = model.currentSession {
                Text(verbatim: "\(item.provider.displayName) · \(item.workingDirectory.abbreviatingHome)")
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(item.workingDirectory)
                // The agent's state with its task time (phase 08), then the process's.
                AgentStateText(model: model, item: item, withProcess: true)
                    .lineLimit(1)
                    .accessibilityIdentifier("status-line")
            }
            Spacer(minLength: 12)
            RunningSummary(model: model)
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, 12)
        .frame(height: DesignTokens.statusBarHeight)
    }
}

/// "N sessions running": a view of its own, so a switch of the shown
/// session does not count every session again (phase 09: 1000 saved ones).
private struct RunningSummary: View {
    let model: AppModel

    var body: some View {
        let live = model.sessions.filter(\.isLive).count
        Text(verbatim: live == 0 ? "Nothing running" : live == 1 ? "1 session running" : "\(live) sessions running")
            .lineLimit(1)
            .accessibilityIdentifier("running-summary")
    }
}

/// The shown folder's branch (phase 07); since phase 11 (P3.A) a button
/// that opens the branch popup, as ⌥⌘B does.
private struct BranchButton: View {
    let model: AppModel
    @State private var isHovered = false

    var body: some View {
        let head = model.workspaceGit?.head
        Button {
            model.showBranches()
        } label: {
            label(head)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Branches (⌥⌘B)")
        .accessibilityLabel("Branches")
        .accessibilityValue(head?.title ?? "")
        .accessibilityIdentifier("project-branch")
        .islandPopup(
            isPresented: model.shell.isBranchPopupShown, edge: .bottom, alignsLeading: true, drawsChrome: false,
            onClose: { model.shell.isBranchPopupShown = false },
            content: { BranchPopup(model: model, opening: model.shell.branchPopupOpening) }
        )
    }

    private func label(_ head: GitHead?) -> some View {
        let isLit = isHovered || model.shell.isBranchPopupShown
        return HStack(spacing: DesignTokens.space4) {
            Image(systemName: "arrow.triangle.branch")
            Text(head?.title ?? "Branches")
                .lineLimit(1)
                .truncationMode(.middle)
            Image(systemName: "chevron.down")
                .font(DesignTokens.disclosureFont)
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, DesignTokens.space4)
        .padding(.vertical, DesignTokens.space2)
        .background {
            RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                .fill(isLit ? AnyShapeStyle(DesignTokens.hoverBackground) : AnyShapeStyle(.clear))
        }
        .contentShape(Rectangle())
    }
}
