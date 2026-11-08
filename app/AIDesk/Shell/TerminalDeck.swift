import AIDeskCore
import SwiftUI

/// One pane: a header with the session and its actions, then its terminal.
///
/// The pane shows its own session, terminal, focus, folder and status; the
/// model never puts one session in both panes of a split, so a terminal view
/// has one parent (03.9). With the split open, the focused pane is marked by
/// a 2 pt `accent` line and the `selectionActiveMuted` header (14.9).
struct TerminalPane: View {
    let model: AppModel
    let project: Project
    let role: TerminalPaneRole
    let item: SessionItem?

    var body: some View {
        let focused = model.isSplitOpen && model.shell.focusedPane == role
        VStack(spacing: 0) {
            PaneHeader(model: model, project: project, role: role, item: item)
                .background(focused ? AnyShapeStyle(DesignTokens.selectionActiveMuted) : AnyShapeStyle(.clear))
                .overlay(alignment: .top) {
                    if focused {
                        Rectangle().fill(DesignTokens.accent).frame(height: 2)
                    }
                }
                .separatorBelow()
            if let item {
                if let focus = model.historyFocus[item.id] {
                    // A run's recording opened from the timeline (phase 08);
                    // a live terminal keeps running behind it.
                    HistoryPane(model: model, item: item, role: role, focus: focus)
                } else if let surface = model.surface(for: item) {
                    // A run of this launch; once it ended, its output is read-only.
                    if item.hasEndedRun { RunBanner(model: model, item: item, mode: .ended) }
                    TerminalHostView(
                        surface: surface, role: role, caption: "Terminal: \(item.title)",
                        focusesOnAttach: model.shell.focusedPane == role,
                        focusRequest: model.shell.focusedPane == role ? model.shell.terminalFocusRequest : nil
                    )
                    .overlay(alignment: .topLeading) {
                        // The commands the agent suggests to run with `!` (F26).
                        if let scanner = model.suggestedCommands(of: item) {
                            SuggestedCommandButtons(model: model, item: item, scanner: scanner, role: role)
                        }
                    }
                } else if item.isResolving || item.problem != nil || item.launchWasCancelled {
                    // No terminal: the launch is resolved, failed or was cancelled.
                    if !item.isResolving { RunBanner(model: model, item: item, mode: .ended) }
                    Text(item.stateDescription)
                        .foregroundStyle(DesignTokens.textMuted)
                        .multilineTextAlignment(.center)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("launch-problem")
                } else {
                    // A run of an earlier launch: its recording, read-only (phase 05).
                    HistoryPane(model: model, item: item, role: role)
                }
            } else {
                EmptyPane(model: model, project: project, role: role)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pane.\(role.rawValue)")
    }
}

/// The pane's session, folder and state; its actions menu; for the second
/// pane, the session picker and the close button.
struct PaneHeader: View {
    let model: AppModel
    let project: Project
    let role: TerminalPaneRole
    let item: SessionItem?

    var body: some View {
        HStack(spacing: 8) {
            if role == .secondary {
                SecondaryPicker(model: model, project: project, item: item)
            } else if let item {
                Text(verbatim: "\(item.provider.displayName) · \(item.title)")
                    .fontWeight(.medium)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(item.title)
                    .accessibilityIdentifier("pane-title")
            }
            if let item {
                if item.fullAccess {
                    FeedbackChip(kind: .warning, text: "Full Access · no sandbox, no approvals")
                        .help(
                            "Started as Codex — Full Access: Codex runs commands without its sandbox and never asks"
                                + " (--sandbox danger-full-access --ask-for-approval never)"
                        )
                        .accessibilityIdentifier(role == .primary ? "full-access-chip" : "full-access-chip.secondary")
                }
                if model.showsHistory(of: item) {
                    FeedbackChip(kind: .info, text: "History")
                        .help("The saved output of an earlier run, read-only")
                        .accessibilityIdentifier(role == .primary ? "history-chip" : "history-chip.secondary")
                } else if item.resumed != nil, item.isLive {
                    FeedbackChip(kind: .info, text: "Resumed")
                        .help("This run continues the agent's earlier conversation (provider resume)")
                        .accessibilityIdentifier(role == .primary ? "resumed-chip" : "resumed-chip.secondary")
                }
                Text(item.workingDirectory.abbreviatingHome)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(item.workingDirectory)
                Spacer(minLength: 4)
                StatusDot(indicator: item.indicator, isUnread: model.attentionItem(of: item) != nil)
                if item.agentDescription != nil {
                    // With the task's time while a confirmed task runs (phase 08).
                    AgentStateText(model: model, item: item)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .accessibilityIdentifier(role == .primary ? "agent-state" : "agent-state.secondary")
                }
                Text(item.stateDescription)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(item.stateDescription)
                    .accessibilityIdentifier(role == .primary ? "run-state" : "run-state.secondary")
                PaneActionIcons(model: model, role: role, item: item)
                IslandMenuButton {
                    SessionActions.entries(model: model, item: item)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(
                            width: DesignTokens.iconButtonSize + DesignTokens.space2,
                            height: DesignTokens.iconButtonSize
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .help("Session actions")
                .accessibilityLabel("Session Actions")
                .accessibilityIdentifier(role == .primary ? "session-actions" : "session-actions.secondary")
            } else {
                Spacer()
            }
            if role == .secondary {
                Button {
                    model.closeSplit()
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .help("Close the second pane; its session keeps running (⇧⌘D)")
                .accessibilityLabel("Close Split")
                .accessibilityIdentifier("close-split")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: DesignTokens.barHeight)
    }

}

/// The pane header's actions as icons (phase 11, P5.C), beside its ⋯ menu:
/// Stop (asks first, as the menu's), Resume while the agent's
/// conversation can continue, Split in the main pane.
private struct PaneActionIcons: View {
    let model: AppModel
    let role: TerminalPaneRole
    let item: SessionItem

    var body: some View {
        if item.isLive {
            icon("stop.circle", "Stop Session…", "pane-stop") {
                model.shell.stopping = .init(item: item, forced: false)
            }
        } else if model.canResume(item) {
            icon("arrow.uturn.forward", "Resume \(item.provider.displayName) Conversation", "pane-resume") {
                model.startNewRun(item, resuming: true)
            }
        }
        if role == .primary, !model.isSplitOpen {
            icon("rectangle.split.2x1", "Split (⌘D)", "pane-split") { model.openSplit() }
        }
    }

    private func icon(_ symbol: String, _ label: String, _ identifier: String, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
        }
        .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(role == .primary ? identifier : identifier + ".secondary")
    }
}

/// The second pane's session: any session of the project except the one in
/// the main pane. A closed or archived one gets its tab back.
struct SecondaryPicker: View {
    let model: AppModel
    let project: Project
    let item: SessionItem?

    var body: some View {
        let main = model.activeSession(of: project.id)?.id
        let choices = model.sessions(of: project.id).filter { $0.id != main && $0.visibility != .archived }
        IslandMenuButton(alignsLeading: true) {
            for choice in choices {
                MenuEntry.button(choice.title) { model.showInSecondPane(choice) }
            }
            if choices.isEmpty { MenuEntry.note("No other session") }
        } label: {
            HStack(spacing: DesignTokens.space4) {
                Text(item.map { "\($0.provider.displayName) · \($0.title)" } ?? "Choose a session")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(DesignTokens.disclosureFont)
                    .foregroundStyle(DesignTokens.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 220, alignment: .leading)
        .help("The session in the second pane")
        .accessibilityIdentifier("secondary-picker")
    }
}

/// A pane without a session: the project has none, every tab is closed, or
/// the second pane waits for a choice. New sessions start only from here,
/// never by themselves.
struct EmptyPane: View {
    let model: AppModel
    let project: Project
    let role: TerminalPaneRole

    var body: some View {
        let total = model.sessions(of: project.id).count
        // An environment chosen in the projects island (phase 15): sessions start there.
        let environment = role == .primary ? model.chosenEnvironment(of: project.id) : nil
        VStack(spacing: 10) {
            Text(environment.map(Self.message(for:)) ?? message(total: total))
                .foregroundStyle(DesignTokens.textMuted)
                .multilineTextAlignment(.center)
            HStack {
                ForEach(SessionProvider.allCases, id: \.self) { provider in
                    Button(provider.displayName) {
                        model.newSession(provider, in: project.id, workspace: environment?.id, pane: role)
                    }
                    .accessibilityIdentifier(
                        role == .primary ? "new-\(provider.rawValue)" : "new-\(provider.rawValue).secondary")
                }
            }
            if total > 0 {
                Button(String("All \(total) Sessions…")) { model.shell.sessionList = .project(project.id) }
                    .buttonStyle(.plain)
                    .foregroundStyle(DesignTokens.textLink)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static func message(for environment: Workspace) -> String {
        let name =
            environment.kind == .worktree
            ? (environment.workingDirectory as NSString).lastPathComponent : "the main folder"
        return "No session in \(name) yet. Start one in its folder:"
    }

    private func message(total: Int) -> String {
        if role == .secondary { return "Choose a session for the second pane, or start one here." }
        if total == 0 { return "No sessions in \(project.name) yet. Start one in its folder:" }
        return "Every tab is closed. Their sessions keep running and are listed in All \(total)."
    }
}
