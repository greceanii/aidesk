import AIDeskCore
import SwiftUI

/// The terminals of the selected project: the main pane, and the second pane
/// while the split is open (03.9). Each pane has its own session, terminal,
/// focus, folder and status; the model never puts one session in both, so a
/// terminal view has one parent.
struct TerminalDeck: View {
    let model: AppModel
    let project: Project

    var body: some View {
        if model.isSplitOpen {
            HSplitView {
                TerminalPane(model: model, project: project, role: .primary, item: model.activeSession)
                    .frame(minWidth: 240)
                TerminalPane(model: model, project: project, role: .secondary, item: model.secondarySession)
                    .frame(minWidth: 240)
            }
        } else {
            TerminalPane(model: model, project: project, role: .primary, item: model.activeSession)
        }
    }
}

/// One pane: a header with the session and its actions, then its terminal.
struct TerminalPane: View {
    let model: AppModel
    let project: Project
    let role: TerminalPaneRole
    let item: SessionItem?

    var body: some View {
        let focused = model.isSplitOpen && model.shell.focusedPane == role
        VStack(spacing: 0) {
            PaneHeader(model: model, project: project, role: role, item: item)
                .background(focused ? Color.accentColor.opacity(0.08) : .clear)
                .overlay(alignment: .top) {
                    Rectangle().fill(focused ? Color.accentColor : .clear).frame(height: 2)
                }
            Divider()
            if let item {
                if let surface = model.surface(for: item) {
                    TerminalHostView(
                        surface: surface, role: role, caption: "Terminal: \(item.title)",
                        focusesOnAttach: model.shell.focusedPane == role,
                        focusRequest: model.shell.focusedPane == role ? model.shell.terminalFocusRequest : nil)
                } else {
                    // No terminal: the launch failed, was cancelled, or a record never ran.
                    Text(item.stateDescription)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("launch-problem")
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
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(item.title)
                    .accessibilityIdentifier("pane-title")
            }
            if let item {
                Text(item.workingDirectory.abbreviatingHome)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(item.workingDirectory)
                Spacer(minLength: 4)
                StatusDot(status: item.processStatus)
                Text(item.stateDescription)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(item.stateDescription)
                    .accessibilityIdentifier(role == .primary ? "run-state" : "run-state.secondary")
                Menu {
                    SessionActions(model: model, item: item)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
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
                }
                .buttonStyle(.borderless)
                .help("Close the second pane; its session keeps running (⇧⌘D)")
                .accessibilityLabel("Close Split")
                .accessibilityIdentifier("close-split")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(minHeight: 30)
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
        Menu {
            ForEach(choices) { choice in
                Button(choice.title) { model.showInSecondPane(choice) }
            }
            if choices.isEmpty { Text("No other session") }
        } label: {
            Text(item.map { "\($0.provider.displayName) · \($0.title)" } ?? "Choose a session")
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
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
        VStack(spacing: 10) {
            Text(message(total: total))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                ForEach(SessionProvider.allCases, id: \.self) { provider in
                    Button(provider.displayName) { model.newSession(provider, in: project.id, pane: role) }
                        .accessibilityIdentifier(
                            role == .primary ? "new-\(provider.rawValue)" : "new-\(provider.rawValue).secondary")
                }
            }
            if total > 0 {
                Button(String("All \(total) Sessions…")) { model.shell.sessionList = .project(project.id) }
                    .buttonStyle(.link)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func message(total: Int) -> String {
        if role == .secondary { return "Choose a session for the second pane, or start one here." }
        if total == 0 { return "No sessions in \(project.name) yet. Start one in its folder:" }
        return "Every tab is closed. Their sessions keep running and are listed in All \(total)."
    }
}
