import AIDeskCore
import SwiftUI

/// The project list (03.1): search of everything, pinned projects, groups
/// and the projects without a group. Selecting a project shows its tabs; it
/// never starts or stops a session (03.7).
///
/// An island with the IDE's list rows (14.8): no vibrant sidebar material,
/// a rounded selection inset from the island's edge, a hover fill.
struct ProjectSidebar: View {
    let model: AppModel
    @State private var collapsedGroups: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            SearchEverythingButton(model: model)
                .padding([.horizontal, .top], 8)
                .padding(.bottom, 6)
            if let problem = model.persistence.problem {
                ProblemBanner(text: problem) { model.persistence.problem = nil }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
            }
            if let problem = model.projects.problem {
                ProblemBanner(text: problem) { model.projects.problem = nil }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !model.attention.items.isEmpty {
                        SectionHeader(title: "Attention", isCollapsible: false, isExpanded: true) {}
                        ForEach(model.attention.items, id: \.session) { entry in
                            if let item = model.session(entry.session) {
                                AttentionRow(model: model, item: item, entry: entry)
                            }
                        }
                    }
                    ForEach(model.projects.sections) { section in
                        SectionHeader(
                            title: section.title, isCollapsible: isGroup(section), isExpanded: isExpanded(section)
                        ) { toggle(section) }
                        if isExpanded(section) {
                            ForEach(section.projects) { project in
                                ProjectRow(
                                    model: model, project: project, isSelected: project.id == model.currentProjectID)
                            }
                        }
                    }
                }
                .padding(.bottom, 6)
            }
            .accessibilityIdentifier("projects")
            SidebarFooter(model: model)
        }
    }

    private func isGroup(_ section: ProjectSection) -> Bool {
        if case .group = section.kind { return true }
        return false
    }

    /// Groups can be collapsed, as in the mockup; pinned and ungrouped projects stay open.
    private func isExpanded(_ section: ProjectSection) -> Bool {
        guard case .group(let name) = section.kind else { return true }
        return !collapsedGroups.contains(name)
    }

    private func toggle(_ section: ProjectSection) {
        guard case .group(let name) = section.kind else { return }
        if collapsedGroups.contains(name) { collapsedGroups.remove(name) } else { collapsedGroups.insert(name) }
    }
}

/// "Pinned", a group's name, or "Projects".
private struct SectionHeader: View {
    let title: String
    let isCollapsible: Bool
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            if isCollapsible {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(DesignTokens.disclosureFont)
                    .frame(width: 10)
            }
            Text(title)
                .lineLimit(1)
                .help(title)
        }
        .font(DesignTokens.secondaryFont.weight(.semibold))
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { if isCollapsible { toggle() } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCollapsible ? .isButton : .isHeader)
    }
}

/// One project: its name, its sessions and how many run (03.11), and how
/// many of its sessions need the user (phase 04), in the colours of the most
/// urgent reason. The second line follows the mockup; the row is at least
/// `rowHeight` high.
struct ProjectRow: View {
    let model: AppModel
    let project: Project
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        let total = model.sessions(of: project.id).count
        let live = model.liveSessionCount(of: project.id)
        let attention = model.attentionItems(in: project.id)
        Button {
            model.selectProject(project.id)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Image(systemName: project.isFavorite ? "pin.fill" : "folder")
                        .foregroundStyle(DesignTokens.textMuted)
                        .imageScale(.small)
                        .frame(width: 14)
                    Text(project.name)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    if let urgent = attention.first {
                        AttentionBadge(count: attention.count, kind: urgent.reason.feedbackKind)
                            .help(attention.count == 1 ? "1 session needs you" : "\(attention.count) sessions need you")
                    }
                }
                Text(summary(total: total, live: live))
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
                    .padding(.leading, 20)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help("\(project.name)\n\(project.rootPath)")
        .contextMenu { ProjectActions(model: model, project: project) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("project-row")
        .accessibilityLabel(project.name)
        .accessibilityValue(summary(total: total, live: live, attention: attention.count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func summary(total: Int, live: Int, attention: Int = 0) -> String {
        guard total > 0 else { return "no sessions" }
        let sessions = total == 1 ? "1 session" : "\(total) sessions"
        var text = live > 0 ? "\(sessions) · \(live) running" : sessions
        if attention > 0 { text += " · \(attention) need\(attention == 1 ? "s" : "") attention" }
        return text
    }
}

/// A session that needs the user, in the Attention section: every project's,
/// oldest first (`UX.md`, "Attention and notifications"). A click opens it.
struct AttentionRow: View {
    let model: AppModel
    let item: SessionItem
    let entry: AttentionItem
    @State private var isHovered = false
    private static let format = ActivityTimeFormat()

    var body: some View {
        let project = model.projects.project(item.projectID)?.name ?? ""
        let reason = entry.reason.phrase(detail: item.agentStatus.detail)
        let short =
            entry.reason == .inputRequired || entry.reason == .taskCompleted
            ? item.agentShortDescription ?? reason : entry.reason.shortPhrase
        Button {
            model.open(item)
        } label: {
            HStack(alignment: .top, spacing: 6) {
                StatusDot(indicator: item.indicator, isUnread: true)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(item.title)
                            .foregroundStyle(DesignTokens.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        Text(Self.format.short(entry.since, now: model.time.now().wall))
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textMuted)
                            .lineLimit(1)
                            .fixedSize()
                            .help(Self.format.full(entry.since))
                    }
                    Text(verbatim: "\(project) · \(short)")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help("\(item.provider.displayName) in \(project) \(reason)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: false, isHovered: isHovered))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Open") { model.open(item) }
            Button("Mark as Read") { model.markRead(item.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("attention-row")
        .accessibilityLabel(item.title)
        .accessibilityValue("\(project), \(item.provider.displayName) \(reason)")
    }
}

/// Cmd+K: the popup of every project and session, anchored here.
struct SearchEverythingButton: View {
    let model: AppModel
    @State private var isHovered = false

    var body: some View {
        Button {
            model.shell.toggleSessionList(.everything)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                Text("Search")
                Spacer()
                Text("⌘K").foregroundStyle(DesignTokens.textSecondary)
            }
            .foregroundStyle(DesignTokens.textMuted)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background {
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .fill(isHovered ? DesignTokens.hoverBackground : DesignTokens.insetBackground)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityIdentifier("search-everything")
        .help("Search projects and sessions (⌘K)")
        .islandPopup(
            isPresented: model.shell.sessionList == .everything, edge: .trailing,
            onClose: { model.shell.sessionListClosedByOutsideClick() },
            content: { SessionListPopup(model: model, scope: .everything) })
    }
}

struct SidebarFooter: View {
    let model: AppModel

    var body: some View {
        HStack {
            Button {
                ProjectPicker.addProject(to: model)
            } label: {
                Label("Add Project", systemImage: "plus")
                    .padding(.horizontal, 6)
                    .frame(height: 24)
            }
            .buttonStyle(HoverButtonStyle())
            .help("Add a project folder")
            .accessibilityLabel("Add Project")
            .accessibilityIdentifier("add-project")
            .disabled(!model.projects.isLoaded)
            Spacer()
        }
        .font(DesignTokens.secondaryFont)
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }
}

/// A problem the user has to see, such as an unsaved project list.
struct ProblemBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        FeedbackBanner(kind: .warning) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(DesignTokens.textWarning)
                Text(text)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                Button(action: dismiss) { Image(systemName: "xmark") }
                    .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                    .accessibilityLabel("Dismiss")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("problem-banner")
    }
}
