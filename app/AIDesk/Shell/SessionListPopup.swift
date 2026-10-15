import AIDeskCore
import AppKit
import SwiftUI

/// The popup of all sessions (03.4, 03.5; `UX.md`, "Popup of all sessions").
///
/// "All N" (Cmd+E) lists the sessions of one project; Cmd+K lists matching
/// projects and the sessions of every project. Search covers metadata only:
/// the title, the agent, the folder, the worktree and the project. The rows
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

    var body: some View {
        let inScope = sessionsInScope
        let matching = inScope.filter {
            filter.includes($0.visibility) && SessionSearch.matches(fields($0), query: query)
        }
        let rows = projectRows + matching.map(Row.session)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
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
            .frame(height: 28)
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
            Divider()
            ColumnHeader()
            Divider()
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
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            HStack {
                Text(verbatim: "\(matching.count) of \(inScope.count) sessions")
                    .accessibilityIdentifier("session-count")
                Spacer()
                Text("↑↓ move · Return opens · Esc closes")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .frame(width: 620, height: 470)
        .onChange(of: query, initial: true) { highlightFirst(in: rows) }
        .onChange(of: filter) { highlightFirst(in: rows) }
        // A container: an identifier on a plain stack would be given to
        // every child that has none, hiding theirs from UI tests.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session-popup")
    }

    // MARK: Content

    private var sessionsInScope: [SessionItem] {
        switch scope {
        case .project(let id): model.sessions(of: id)
        case .everything: model.sessions
        }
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

    private func fields(_ item: SessionItem) -> SessionSearchFields {
        SessionSearchFields(
            title: item.title, provider: item.provider, workingDirectory: item.workingDirectory,
            projectName: model.projects.project(item.projectID)?.name ?? "")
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
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(project.name).fontWeight(.semibold).lineLimit(1)
                        Text(project.rootPath.abbreviatingHome)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    Spacer()
                    Text("Project").font(.caption).foregroundStyle(.secondary)
                }
                .rowStyle(highlighted: isHighlighted)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("project-result")
            .accessibilityLabel(project.name)
        case .session(let item):
            Button {
                choose(row)
            } label: {
                SessionRowContent(model: model, item: item, showsProject: scope == .everything)
                    .rowStyle(highlighted: isHighlighted)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("session-row")
            .accessibilityLabel(item.title)
            .accessibilityValue("\(item.provider.displayName), \(item.stateDescription)")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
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

/// A session in the popup: the title, the agent and folder, the process
/// state and the last runtime event with its exact time in the tooltip.
struct SessionRowContent: View {
    let model: AppModel
    let item: SessionItem
    let showsProject: Bool
    private static let format = ActivityTimeFormat()

    var body: some View {
        let activity = item.lastActivity
        HStack(spacing: 8) {
            StatusDot(status: item.processStatus)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(environment)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .help("\(item.title)\n\(item.workingDirectory)")
            Spacer(minLength: 8)
            Text(stateText)
                .font(.caption)
                .lineLimit(1)
                .frame(width: 110, alignment: .leading)
                .help(item.stateDescription)
            Text(verbatim: "\(activity.label) · \(Self.format.short(activity.date, now: model.time.now().wall))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)
                .help("\(activity.label): \(Self.format.full(activity.date))")
                .accessibilityIdentifier("session-row-time")
        }
    }

    private var environment: String {
        var parts = [item.provider.displayName]
        if showsProject, let project = model.projects.project(item.projectID) { parts.append(project.name) }
        parts.append(item.workingDirectory.abbreviatingHome)
        if item.visibility == .hidden { parts.append("tab closed") }
        if item.visibility == .archived { parts.append("archived") }
        return parts.joined(separator: " · ")
    }

    private var stateText: String {
        switch item.processStatus {
        case .running where item.leftoverProcesses > 0: "leftovers running"
        case .ended: item.lifecycle.state == .exited ? "exited (\(item.lifecycle.exitCode ?? -1))" : "ended"
        default: item.processStatus.rawValue
        }
    }
}

struct ColumnHeader: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("Session and environment").padding(.leading, 15)
            Spacer()
            Text("State").frame(width: 110, alignment: .leading)
            Text("Last runtime event").frame(width: 150, alignment: .leading)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

struct FilterButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor.opacity(0.18) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension View {
    fileprivate func rowStyle(highlighted: Bool) -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(highlighted ? Color.accentColor.opacity(0.18) : .clear)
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
