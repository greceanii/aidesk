import AIDeskCore
import SwiftUI

/// The project list (03.1): search of everything, pinned projects, groups
/// and the projects without a group. Selecting a project shows its tabs; it
/// never starts or stops a session (03.7).
struct ProjectSidebar: View {
    let model: AppModel
    @State private var collapsedGroups: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            SearchEverythingButton(model: model)
                .padding([.horizontal, .top], 10)
                .padding(.bottom, 6)
            if let problem = model.projects.problem {
                ProblemBanner(text: problem) { model.projects.problem = nil }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }
            List(selection: selection) {
                ForEach(model.projects.sections) { section in
                    Section(isExpanded: expanded(section)) {
                        ForEach(section.projects) { project in
                            ProjectRow(model: model, project: project)
                                .tag(project.id)
                        }
                    } header: {
                        Text(section.title)
                            .lineLimit(1)
                            .help(section.title)
                    }
                }
            }
            .listStyle(.sidebar)
            .accessibilityIdentifier("projects")
            Divider()
            SidebarFooter(model: model)
        }
    }

    private var selection: Binding<ProjectID?> {
        Binding(
            get: { model.currentProjectID },
            set: { id in if let id { model.selectProject(id) } })
    }

    /// Groups can be collapsed, as in the mockup; pinned and ungrouped projects stay open.
    private func expanded(_ section: ProjectSection) -> Binding<Bool> {
        guard case .group(let name) = section.kind else { return .constant(true) }
        return Binding(
            get: { !collapsedGroups.contains(name) },
            set: { open in
                if open { collapsedGroups.remove(name) } else { collapsedGroups.insert(name) }
            })
    }
}

/// One project: its name, its sessions and how many run (03.11). The
/// attention badge joins it in phase 04.
struct ProjectRow: View {
    let model: AppModel
    let project: Project

    var body: some View {
        let total = model.sessions(of: project.id).count
        let live = model.liveSessionCount(of: project.id)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: project.isFavorite ? "pin.fill" : "folder")
                    .foregroundStyle(.secondary)
                    .imageScale(.small)
                Text(project.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Text(summary(total: total, live: live))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .help("\(project.name)\n\(project.rootPath)")
        .contextMenu { ProjectActions(model: model, project: project) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("project-row")
        .accessibilityLabel(project.name)
        .accessibilityValue(summary(total: total, live: live))
    }

    private func summary(total: Int, live: Int) -> String {
        guard total > 0 else { return "no sessions" }
        let sessions = total == 1 ? "1 session" : "\(total) sessions"
        return live > 0 ? "\(sessions) · \(live) running" : sessions
    }
}

/// Cmd+K: the popup of every project and session, anchored here.
struct SearchEverythingButton: View {
    let model: AppModel

    var body: some View {
        Button {
            model.shell.sessionList = model.shell.sessionList == .everything ? nil : .everything
        } label: {
            HStack {
                Image(systemName: "magnifyingglass")
                Text("Search")
                Spacer()
                Text("⌘K").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
        .accessibilityIdentifier("search-everything")
        .help("Search projects and sessions (⌘K)")
        .popover(isPresented: isPresented, arrowEdge: .trailing) {
            SessionListPopup(model: model, scope: .everything)
        }
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { model.shell.sessionList == .everything },
            set: { if !$0, model.shell.sessionList == .everything { model.shell.sessionList = nil } })
    }
}

struct SidebarFooter: View {
    let model: AppModel

    var body: some View {
        let live = model.sessions.filter(\.isLive).count
        HStack {
            Text(verbatim: live == 0 ? "Nothing running" : live == 1 ? "1 session running" : "\(live) sessions running")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityIdentifier("running-summary")
            Spacer()
            Button {
                ProjectPicker.addProject(to: model)
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("Add a project folder")
            .accessibilityLabel("Add Project")
            .accessibilityIdentifier("add-project")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

/// A problem the user has to see, such as an unsaved project list.
struct ProblemBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Dismiss")
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(.orange.opacity(0.12)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("problem-banner")
    }
}
