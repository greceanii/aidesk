import AIDeskCore
import AppKit
import SwiftUI

/// The popup of all sessions (03.4, 03.5; `UX.md`, "Popup of all sessions").
///
/// "All N" (Cmd+E) lists the sessions of one project; Cmd+K lists matching
/// projects and the sessions of every project. Search covers metadata only:
/// the title, the agent, the folder, the worktree and the project, and since
/// phase 08 the notes, searched in the store (`searchTitlesAndNotes`); never
/// the terminal text. The rows
/// are created lazily as they scroll into view, so 1000 records are 1000
/// small rows at most and never a terminal.
///
/// Keyboard: the search field keeps the focus; ↑ / ↓ move the highlighted
/// row, Return chooses it, Escape closes. A click outside closes the popup
/// (it is a transient popover); the filters and the search do not. Choosing
/// a session shows it as the active tab and focuses its terminal; closing
/// without a choice leaves the focus where it was.
struct SessionListPopup: View {
    let model: AppModel
    let scope: SessionListScope
    @State private var query = ""
    @State private var filter: SessionScope = .all
    @State private var highlighted: Row.ID?
    /// Sessions whose notes match the query, from the store, with the
    /// query they answer (a newer query ignores them until its own arrive).
    @State private var noteMatches: (query: String, notes: [SessionID: String]) = ("", [:])

    enum Row: Identifiable {
        case project(Project)
        case session(SessionItem)

        var id: String {
            switch self {
            case .project(let project): "project-\(project.id)"
            case .session(let item): "session-\(item.id)"
            }
        }
    }

    /// The search runs here, once per query, filter or model change. The
    /// highlighted row is read only by `SessionRows`, so ↑ / ↓ redraw the
    /// list without searching 1000 records again.
    var body: some View {
        let inScope = sessionsInScope
        let projectNames = Dictionary(
            model.projects.projects.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let notes = noteMatches.query == query ? noteMatches.notes : [:]
        let matching = inScope.filter {
            filter.includes($0.visibility)
                && (SessionSearch.matches(fields($0, projectName: projectNames[$0.projectID]), query: query)
                    || notes[$0.id] != nil)
        }
        let rows = projectRows + matching.map(Row.session)
        // The phase 09 measurement waits for this before it draws (off otherwise).
        let _ = PerfProbe.popupFiltered(query)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .font(DesignTokens.bodyStrongFont)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .accessibilityLabel("Close")
                .accessibilityIdentifier("popup-close")
            }
            .padding([.horizontal, .top], 12)
            PopupSearchField(
                text: $query, placeholder: placeholder,
                onMove: { move(by: $0, in: rows) },
                onSubmit: { choose(rows.first { $0.id == highlighted }) },
                onCancel: close
            )
            .frame(height: DesignTokens.tabHeight)
            .accessibilityIdentifier("session-search")
            .padding(.horizontal, 12)
            .padding(.top, 8)
            HStack(spacing: 4) {
                ForEach(SessionScope.allCases, id: \.self) { scope in
                    FilterButton(
                        title: "\(scope.title) \(inScope.filter { scope.includes($0.visibility) }.count)",
                        isSelected: filter == scope
                    ) { filter = scope }
                    .accessibilityIdentifier("filter.\(scope.rawValue)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .separatorBelow()
            ColumnHeader()
                .separatorBelow()
            SessionRows(
                model: model, rows: rows, showsProject: scope == .everything, query: query, notes: notes,
                highlighted: $highlighted, choose: choose)
            HStack {
                Text(verbatim: "\(matching.count) of \(inScope.count) sessions")
                    .accessibilityIdentifier("session-count")
                Spacer()
                Text("↑↓ move · Return opens · Esc closes")
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(DesignTokens.textMuted)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(alignment: .top) {
                Rectangle().fill(DesignTokens.separator).frame(height: 1)
            }
        }
        .frame(width: 640, height: 470)
        .onChange(of: query, initial: true) { highlightFirst(in: rows) }
        // The notes are searched in the store after a short pause in typing.
        .task(id: query) {
            guard query.contains(where: { !$0.isWhitespace }) else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let found = await model.searchTitlesAndNotes(query)
            guard !Task.isCancelled else { return }
            let byNote = found.filter { $0.field == .note }.map { ($0.session, $0.text) }
            noteMatches = (query, Dictionary(byNote, uniquingKeysWith: { first, _ in first }))
        }
        .onChange(of: filter) { highlightFirst(in: rows) }
        // A container: an identifier on a plain stack would be given to
        // every child that has none, hiding theirs from UI tests.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session-popup")
    }

    // MARK: Content

    /// Newest activity first, the date the "Last activity" column shows
    /// (the second beta day, F20).
    private var sessionsInScope: [SessionItem] {
        let sessions =
            switch scope {
            case .project(let id): model.sessions(of: id)
            case .everything: model.sessions
            }
        return Self.byLastActivity(sessions)
    }

    static func byLastActivity(_ sessions: [SessionItem]) -> [SessionItem] {
        sessions.map { ($0, $0.lastActivity.date) }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// Cmd+K also finds projects, listed before the sessions; "History"
    /// lists sessions only.
    private var projectRows: [Row] {
        guard scope == .everything, filter != .history else { return [] }
        let words = query.split(whereSeparator: \.isWhitespace)
        return ProjectSection.sidebarOrder(of: model.projects.projects).compactMap(model.projects.project)
            .filter { project in
                words.allSatisfy {
                    project.name.localizedStandardContains($0) || project.rootPath.localizedStandardContains($0)
                }
            }
            .map(Row.project)
    }

    private var title: String {
        switch scope {
        case .project(let id): "\(model.projects.project(id)?.name ?? "Project") · All sessions"
        case .everything: "All projects · Search"
        }
    }

    private var placeholder: String {
        scope == .everything
            ? "Find a project, task, Claude, Codex or folder…" : "Find a task, Claude, Codex or folder…"
    }

    private func fields(_ item: SessionItem, projectName: String?) -> SessionSearchFields {
        SessionSearchFields(
            title: item.title, provider: item.provider, workingDirectory: item.workingDirectory,
            projectName: projectName ?? "", worktreeName: model.worktreeName(of: item.session.workspaceID),
            identifiers: [item.id.description] + [item.providerSessionRef?.value].compactMap { $0 })
    }

    // MARK: Keyboard

    private func highlightFirst(in rows: [Row]) {
        // On opening "All N" the active session is highlighted, so Return
        // keeps it; after a search the first match is.
        if query.isEmpty, filter == .all, case .project(let id) = scope, let active = model.activeSession(of: id) {
            highlighted = Row.session(active).id
        } else {
            highlighted = rows.first?.id
        }
    }

    private func move(by delta: Int, in rows: [Row]) {
        guard !rows.isEmpty else { return }
        let index = rows.firstIndex { $0.id == highlighted } ?? (delta > 0 ? -1 : rows.count)
        highlighted = rows[min(max(index + delta, 0), rows.count - 1)].id
    }

    private func choose(_ row: Row?) {
        guard let row else { return }
        switch row {
        case .project(let project): model.selectProject(project.id)
        case .session(let item): model.activate(item)
        }
        close()
    }

    private func close() {
        model.shell.sessionList = nil
    }
}

/// The popup's rows, with the highlighted one (↑ / ↓) kept in view.
private struct SessionRows: View {
    typealias Row = SessionListPopup.Row

    let model: AppModel
    let rows: [Row]
    let showsProject: Bool
    let query: String
    /// The note each session matched by, shown under its title.
    let notes: [SessionID: String]
    @Binding var highlighted: Row.ID?
    let choose: (Row?) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        rowView(row)
                            .id(row.id)
                    }
                }
            }
            .accessibilityIdentifier("session-list")
            .onChange(of: highlighted) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .overlay {
                if rows.isEmpty {
                    Text(query.isEmpty ? "No sessions here yet" : "Nothing matches “\(query)”")
                        .foregroundStyle(DesignTokens.textMuted)
                }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: Row) -> some View {
        let isHighlighted = row.id == highlighted
        switch row {
        case .project(let project):
            Button {
                choose(row)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .foregroundStyle(DesignTokens.textMuted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(project.name).fontWeight(.semibold).lineLimit(1)
                            .foregroundStyle(DesignTokens.textPrimary)
                        Text(project.rootPath.abbreviatingHome)
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textMuted)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    Spacer()
                    Text("Project").font(DesignTokens.secondaryFont).foregroundStyle(DesignTokens.textMuted)
                }
                .modifier(PopupRowStyle(highlighted: isHighlighted))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("project-result")
            .accessibilityLabel(project.name)
        case .session(let item):
            Button {
                choose(row)
            } label: {
                SessionRowContent(model: model, item: item, showsProject: showsProject, note: notes[item.id])
                    .modifier(PopupRowStyle(highlighted: isHighlighted))
            }
            .buttonStyle(.plain)
            // Delete lives here, with History, not in a tab's menu (F6).
            .islandContextMenu(model: model) {
                MenuEntry.button("Open") { choose(row) }
                MenuEntry.divider
                MenuEntry.button("Delete Session…", isEnabled: !item.isLive, isDestructive: true) {
                    model.shell.sessionList = nil
                    model.shell.deleting = item
                }
            }
            .accessibilityIdentifier("session-row")
            .accessibilityLabel(item.title)
            .accessibilityValue(
                "\(item.provider.displayName), \(item.statusLine)"
                    + (model.attentionItem(of: item) != nil ? ", needs attention" : "")
            )
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
    }
}

/// A session in the popup, on one line (phase 15, `SessionRow`): the state
/// dot, the agent's mark and the title; the environment; the state in
/// words; the last runtime event with its exact time in the tooltip. The
/// folder is in the tooltip.
struct SessionRowContent: View {
    let model: AppModel
    let item: SessionItem
    let showsProject: Bool
    /// The note the search found the session by (phase 08).
    var note: String?
    private static let format = ActivityTimeFormat()
    static let environmentWidth: CGFloat = 140
    static let stateWidth: CGFloat = 120
    static let timeWidth: CGFloat = 150

    var body: some View {
        let activity = item.lastActivity
        HStack(spacing: DesignTokens.space8) {
            HStack(spacing: DesignTokens.space6) {
                StatusDot(indicator: item.indicator, isUnread: model.attentionItem(of: item) != nil)
                AgentMark(provider: item.provider)
                if item.fullAccess { FullAccessMark().help("Codex · Full Access: no sandbox, no approvals") }
                Text(item.title)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                // The group it was in (F42): resuming puts the tab back there.
                if !item.hasTab, let group = model.historyGroup(of: item) {
                    TabGroupChip.label(name: group.name, color: group.color)
                        .fixedSize()
                        .help(
                            "In the group “\(group.name.isEmpty ? group.color.displayName : group.name)”: "
                                + "resuming puts the tab back into it"
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Group \(group.name.isEmpty ? group.color.displayName : group.name)")
                        .accessibilityIdentifier("session-row-group")
                }
                if let note {
                    Text("Note · \(note)")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityIdentifier("session-row-note")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help("\(item.provider.displayName) · \(item.title)\n\(item.workingDirectory)")
            Text(environment)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: Self.environmentWidth, alignment: .leading)
                .help(item.workingDirectory)
                .accessibilityIdentifier("session-row-environment")
            Text(stateText)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .frame(width: Self.stateWidth, alignment: .leading)
                .help(item.statusLine)
            Text(verbatim: "\(activity.label) · \(Self.format.short(activity.date, now: model.time.now().wall))")
                .font(DesignTokens.secondaryFont)
                .monospacedDigit()
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .frame(width: Self.timeWidth, alignment: .leading)
                .help("\(activity.label): \(Self.format.full(activity.date))")
                .accessibilityIdentifier("session-row-time")
        }
    }

    /// "Shared folder" or "Worktree · fix-cart"; in ⌘K with the project.
    private var environment: String {
        var parts: [String] = []
        if showsProject, let project = model.projects.project(item.projectID) { parts.append(project.name) }
        parts.append(model.environmentName(of: item.session.workspaceID))
        if item.visibility == .hidden { parts.append("tab closed") }
        if item.visibility == .archived { parts.append("archived") }
        return parts.joined(separator: " · ")
    }

    private var stateText: String {
        if let agent = item.agentShortDescription, item.agentStatus.state != .unknown { return agent }
        switch item.processStatus {
        case .running where item.leftoverProcesses > 0: return "leftovers running"
        case .ended: return item.lifecycle.state == .exited ? "exited (\(item.lifecycle.exitCode ?? -1))" : "ended"
        case .unknown where item.wasLostAtRestart: return "interrupted"
        default: return item.processStatus.rawValue
        }
    }
}

struct ColumnHeader: View {
    var body: some View {
        HStack(spacing: DesignTokens.space8) {
            Text("Session").frame(maxWidth: .infinity, alignment: .leading)
            Text("Environment").frame(width: SessionRowContent.environmentWidth, alignment: .leading)
            Text("State").frame(width: SessionRowContent.stateWidth, alignment: .leading)
            Text("Last activity").frame(width: SessionRowContent.timeWidth, alignment: .leading)
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textSecondary)
        .padding(.horizontal, DesignTokens.space12 + DesignTokens.rowSelectionInset / 2)
        .padding(.vertical, DesignTokens.space4)
    }
}

/// "All", "Open", "History": the chosen one has the selection colour.
struct FilterButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DesignTokens.secondaryFont)
                .monospacedDigit()
                .foregroundStyle(isSelected ? DesignTokens.textPrimary : DesignTokens.textMuted)
                .padding(.horizontal, DesignTokens.space8)
                .padding(.vertical, DesignTokens.space2)
                .background {
                    RowBackground(isSelected: isSelected, isHovered: isHovered)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A row of the popup: the highlighted row (↑ / ↓, Return) has the
/// selection colour, the row under the pointer the hover fill.
private struct PopupRowStyle: ViewModifier {
    let highlighted: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space2)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: highlighted, isHovered: isHovered))
            .contentShape(Rectangle())
            .padding(.horizontal, DesignTokens.rowSelectionInset)
            .onHover { isHovered = $0 }
    }
}

/// The popup's search field. An AppKit field, because the arrows, Return
/// and Escape have to reach the list while the text keeps the focus: the
/// field editor reports them as commands (`moveUp:`, `moveDown:`,
/// `insertNewline:`, `cancelOperation:`).
struct PopupSearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onMove: (Int) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.setAccessibilityIdentifier("session-search")
        // The field takes the focus once the popover's window exists.
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: PopupSearchField

        init(_ parent: PopupSearchField) { self.parent = parent }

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
