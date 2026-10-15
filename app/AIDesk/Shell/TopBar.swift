import AIDeskCore
import SwiftUI

/// The top bar (14.5): on `windowBackground` without a border, where a title
/// bar would be, as the IDE's main toolbar. It shows the selected project's
/// name and folder (the branch arrives with Git in phase 07) and the window's
/// actions. Its empty part moves the window and zooms it on a double click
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
                ProjectTitle(project: project)
                    .padding(.leading, 6)
            }
            Spacer(minLength: 12)
            if let elsewhere = model.attentionElsewhere {
                AttentionBanner(model: model, item: elsewhere.item, entry: elsewhere.entry)
                    .layoutPriority(-1)
                Spacer(minLength: 12)
            }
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
    }
}

/// The oldest session that needs the user and is not on screen (`UX.md`:
/// "Claude in AI Radar is waiting for a reply · Open"), in the feedback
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

/// The project's name and folder on one line: "AIDesk  ~/Sites/aidesk".
struct ProjectTitle: View {
    let project: Project

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(project.name)
                .font(DesignTokens.projectNameFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(project.name)
                .accessibilityIdentifier("project-title")
                .layoutPriority(1)
            Text(project.rootPath.abbreviatingHome)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
                .help(project.rootPath)
                .accessibilityIdentifier("project-path")
            if !FileManager.default.directoryExists(atPath: project.rootPath) {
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
                .frame(width: 28, height: 26)
        }
        .buttonStyle(HoverButtonStyle(isOn: isOn))
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "on" : "off")
        .accessibilityIdentifier(identifier)
    }
}

/// "+ Session": a shell, Claude Code or Codex in the project's folder.
struct NewSessionMenu: View {
    let model: AppModel
    var label: String?

    var body: some View {
        Menu {
            Button("Shell") { model.newSession(.shell) }
                .accessibilityIdentifier("new-shell")
            Button("Claude Code") { model.newSession(.claude) }
                .accessibilityIdentifier("new-claude")
            Button("Codex") { model.newSession(.codex) }
                .accessibilityIdentifier("new-codex")
        } label: {
            if let label {
                Label(label, systemImage: "plus")
            } else {
                Image(systemName: "plus")
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(label == nil ? .hidden : .visible)
        .fixedSize()
        .padding(.horizontal, 6)
        .frame(height: 26)
        .modifier(HoverBackground())
        .help("New session in this project (⌘T repeats the current agent)")
        .accessibilityLabel("New Session")
        .accessibilityIdentifier(label == nil ? "new-session-tab" : "new-session")
    }
}

/// The status bar (14.5): on `windowBackground` without a border, in
/// `textMuted`. The current session's agent, folder and process state on the
/// left; how many sessions run, in every project, on the right.
struct StatusBar: View {
    let model: AppModel

    var body: some View {
        let live = model.sessions.filter(\.isLive).count
        HStack(spacing: 12) {
            if let item = model.currentSession {
                Text(verbatim: "\(item.provider.displayName) · \(item.workingDirectory.abbreviatingHome)")
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(item.workingDirectory)
                Text(item.statusLine)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Text(verbatim: live == 0 ? "Nothing running" : live == 1 ? "1 session running" : "\(live) sessions running")
                .lineLimit(1)
                .accessibilityIdentifier("running-summary")
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, 12)
        .frame(height: DesignTokens.statusBarHeight)
    }
}
