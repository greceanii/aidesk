import AIDeskCore
import SwiftUI

/// The project list (03.1): search of everything, pinned projects, groups
/// and the projects without a group. Selecting a project shows its tabs; it
/// never starts or stops a session (03.7).
///
/// The top island of the left column (phase 15, `ProjectsIsland`): list
/// rows with a rounded selection inset from the island's edge, a hover
/// fill; a project with other worktrees has a tree of them. The sessions
/// that need the user are in the Attention island under it.
struct ProjectSidebar: View {
    let model: AppModel
    @State private var collapsedGroups: Set<String> = []
    /// Projects whose worktree tree is folded.
    @State private var foldedTrees: Set<ProjectID> = []
    /// The "Hidden" group is folded unless opened.
    @State private var showsHiddenProjects = false
    /// Projects whose "Other worktrees" group is open (phase 11).
    @State private var openOtherWorktrees: Set<ProjectID> = []

    var body: some View {
        VStack(spacing: 0) {
            SearchEverythingButton(model: model)
                .padding([.horizontal, .top], DesignTokens.space8)
                .padding(.bottom, DesignTokens.space6)
            if let problem = model.persistence.problem {
                ProblemBanner(text: problem) { model.persistence.problem = nil }
                    .padding(.horizontal, DesignTokens.space8)
                    .padding(.bottom, DesignTokens.space6)
            }
            if let problem = model.projects.problem {
                ProblemBanner(text: problem) { model.projects.problem = nil }
                    .padding(.horizontal, DesignTokens.space8)
                    .padding(.bottom, DesignTokens.space6)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if model.projects.isLoaded, model.projects.projects.isEmpty {
                        SectionHeader(title: "Projects")
                        Text("No projects yet.")
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textSecondary)
                            .padding(.horizontal, DesignTokens.space12)
                    }
                    let hidden = model.sidebarVisibility.hiddenProjects
                    ForEach(model.projects.sections) { section in
                        let shown = section.projects.filter { !hidden.contains($0.id) }
                        if !shown.isEmpty {
                            SectionHeader(
                                title: section.title, count: isGroup(section) ? shown.count : nil,
                                isCollapsible: isGroup(section), isExpanded: isExpanded(section)
                            ) { toggle(section) }
                            if isExpanded(section) {
                                ForEach(shown) { project in
                                    projectRows(project)
                                }
                            }
                        }
                    }
                    // Hidden projects (gate 3): one folded group at the end; their sessions keep running.
                    let hiddenProjects = ProjectSection.sidebarOrder(of: model.projects.projects)
                        .filter(hidden.contains).compactMap(model.projects.project)
                    if !hiddenProjects.isEmpty {
                        SectionHeader(
                            title: "Hidden", count: hiddenProjects.count, isCollapsible: true,
                            isExpanded: showsHiddenProjects
                        ) { showsHiddenProjects.toggle() }
                        if showsHiddenProjects {
                            ForEach(hiddenProjects) { project in
                                projectRows(project)
                            }
                        }
                    }
                }
                .padding(.bottom, DesignTokens.space6)
            }
            .accessibilityIdentifier("projects")
            SidebarFooter(model: model)
                .overlay(alignment: .top) {
                    Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
                }
        }
    }

    /// A project's row and, unfolded, its tree: the worktrees of its
    /// repository, or — when its folder holds two or more repositories
    /// (phase 11, P2.A) — those repositories, then the worktrees elsewhere
    /// in a folded "Other worktrees" group.
    @ViewBuilder private func projectRows(_ project: Project) -> some View {
        let repositories = model.projectRepositories.shownRepositories(of: project.id)
        let entries = model.worktreeEntries(of: project.id)
        let others = repositories.isEmpty ? entries : entries.filter { !$0.isProjectFolder }
        let isCurrent = project.id == model.currentProjectID
        // The environment the window shows: the active session's, or the one chosen in the tree.
        let shownWorkspace = isCurrent ? model.currentWorkspaceID : nil
        let isFolded = foldedTrees.contains(project.id)
        // The current project is always marked; with its tree open the
        // shown environment's row has the selection and the project row
        // the quieter inactive colour.
        ProjectRow(
            model: model, project: project, isSelected: isCurrent,
            tree: repositories.isEmpty && entries.isEmpty ? nil : !isFolded
        ) {
            if foldedTrees.contains(project.id) {
                foldedTrees.remove(project.id)
            } else {
                foldedTrees.insert(project.id)
            }
        }
        if !isFolded {
            // Read once for the whole tree, not once per row.
            let attention = model.attentionItems(in: project.id)
            if repositories.isEmpty {
                ForEach(entries) { entry in
                    WorktreeRow(
                        model: model, project: project.id, entry: entry, projectAttention: attention,
                        isSelected: isCurrent && entry.workspace != nil && entry.workspace == shownWorkspace)
                }
            } else {
                let isProjectFolderShown = shownWorkspace != nil && shownWorkspace == model.workspaceIDs[project.id]
                let chosen = isProjectFolderShown ? model.changesRepository?.id : nil
                ForEach(repositories) { repository in
                    RepositoryRow(
                        model: model, project: project.id, repository: repository,
                        isSelected: repository.id == chosen)
                }
                if !others.isEmpty {
                    // Open while one of its worktrees is shown, so the selection is seen.
                    let showsOne = others.contains { $0.workspace != nil && $0.workspace == shownWorkspace }
                    let isOpen = showsOne || openOtherWorktrees.contains(project.id)
                    OtherWorktreesRow(count: others.count, isOpen: isOpen) {
                        if openOtherWorktrees.contains(project.id) {
                            openOtherWorktrees.remove(project.id)
                        } else {
                            openOtherWorktrees.insert(project.id)
                        }
                    }
                    .disabled(showsOne)
                    if isOpen {
                        ForEach(others) { entry in
                            WorktreeRow(
                                model: model, project: project.id, entry: entry, projectAttention: attention,
                                isSelected: isCurrent && entry.workspace != nil && entry.workspace == shownWorkspace)
                        }
                    }
                }
            }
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

/// "Pinned", a group's name with its count, "Projects", or "Attention" with
/// its count (`SectionHeader` of the system).
struct SectionHeader: View {
    let title: String
    var count: Int?
    var isCollapsible = false
    var isExpanded = true
    var toggle: () -> Void = {}

    var body: some View {
        HStack(spacing: DesignTokens.space4) {
            if isCollapsible {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(DesignTokens.disclosureFont)
                    .frame(width: DesignTokens.space10)
            }
            Text(title)
                .lineLimit(1)
                .help(title)
            if let count {
                Text(verbatim: "\(count)")
                    .font(DesignTokens.secondaryFont)
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .font(DesignTokens.secondaryStrongFont)
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, DesignTokens.space12)
        .padding(.top, DesignTokens.space10)
        .padding(.bottom, DesignTokens.space4)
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
/// `rowHeight` high. While a session works, the activity ring follows the
/// name (phase 15). A project with other worktrees has a chevron that folds
/// its tree; its badge shows only while folded, as the rows count them.
struct ProjectRow: View {
    let model: AppModel
    let project: Project
    let isSelected: Bool
    /// Nil without a worktree tree; true while the tree is unfolded.
    var tree: Bool?
    var toggleTree: () -> Void = {}
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        let sessions = model.sessions(of: project.id)
        let total = sessions.count
        let live = model.liveSessionCount(of: project.id)
        let attention = model.attentionItems(in: project.id)
        let isWorking = sessions.contains { $0.indicator == .working }
        Button {
            model.selectProject(project.id)
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.space2) {
                HStack(spacing: DesignTokens.space6) {
                    if let tree {
                        Image(systemName: tree ? "chevron.down" : "chevron.right")
                            .font(DesignTokens.disclosureFont)
                            .foregroundStyle(DesignTokens.textMuted)
                            .frame(width: DesignTokens.space10)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: toggleTree)
                            .accessibilityLabel(tree ? "Fold worktrees" : "Unfold worktrees")
                    }
                    // The project's colour (phase 11, P4.A); the name beside it tells it.
                    Image(systemName: project.isFavorite ? "pin.fill" : "folder")
                        .foregroundStyle(DesignTokens.markColor(model.projectColors.index(of: project.id)))
                        .imageScale(.small)
                        .frame(width: DesignTokens.space16)
                    Text(project.name)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if isWorking { ActivityRing() }
                    Spacer(minLength: DesignTokens.space4)
                    let hiddenWorktrees = model.hiddenWorktreeCount(of: project.id)
                    if hiddenWorktrees > 0 {
                        HiddenWorktreesToggle(model: model, project: project.id, count: hiddenWorktrees)
                    }
                    if tree != true, let urgent = attention.first {
                        AttentionBadge(count: attention.count, kind: urgent.reason.feedbackKind)
                            .help(attention.count == 1 ? "1 session needs you" : "\(attention.count) sessions need you")
                    }
                }
                Text(summary(total: total, live: live))
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(isSelected ? DesignTokens.textMuted : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .padding(
                        .leading, DesignTokens.space16 + DesignTokens.space6 + (tree == nil ? 0 : DesignTokens.space16))
            }
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(
                RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey && tree != true)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help("\(project.name)\n\(project.rootPath)")
        .contextMenu {
            ProjectActions(model: model, project: project)
            SidebarVisibilityActions(model: model, project: project.id)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("project-row")
        .accessibilityLabel(project.name)
        .accessibilityValue(summary(total: total, live: live, attention: attention.count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func summary(total: Int, live: Int, attention: Int = 0) -> String {
        Self.summary(total: total, live: live, attention: attention)
    }

    static func summary(total: Int, live: Int, attention: Int = 0) -> String {
        guard total > 0 else { return "no sessions" }
        let sessions = total == 1 ? "1 session" : "\(total) sessions"
        var text = live > 0 ? "\(sessions) · \(live) running" : sessions
        if attention > 0 { text += " · \(attention) need\(attention == 1 ? "s" : "") attention" }
        return text
    }
}

/// The project row's sign of hidden worktrees (gate 3): an eye with their
/// number; a click shows them in the tree for now, or leaves them out again.
struct HiddenWorktreesToggle: View {
    let model: AppModel
    let project: ProjectID
    let count: Int

    var body: some View {
        let shown = model.sidebarVisibility.showsHiddenWorktrees.contains(project)
        HStack(spacing: DesignTokens.space2) {
            Image(systemName: shown ? "eye" : "eye.slash")
            Text(verbatim: "\(count)").monospacedDigit()
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(shown ? DesignTokens.textLink : DesignTokens.textSecondary)
        .padding(.horizontal, DesignTokens.space4)
        .frame(height: DesignTokens.badgeHeight)
        .contentShape(Rectangle())
        .onTapGesture {
            if shown {
                model.sidebarVisibility.showsHiddenWorktrees.remove(project)
            } else {
                model.sidebarVisibility.showsHiddenWorktrees.insert(project)
            }
        }
        .help(
            shown
                ? "Leave out the hidden worktrees"
                : "\(count == 1 ? "1 hidden worktree" : "\(count) hidden worktrees") — show them"
        )
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(shown ? "Leave out hidden worktrees" : "Show hidden worktrees")
        .accessibilityValue("\(count)")
        .accessibilityIdentifier("hidden-worktrees")
    }
}

/// Hide or show a project, and its hidden worktrees (phase 15, gate 3).
struct SidebarVisibilityActions: View {
    let model: AppModel
    let project: ProjectID

    var body: some View {
        let visibility = model.sidebarVisibility
        let hiddenWorktrees = visibility.hiddenWorktrees[project]?.count ?? 0
        if hiddenWorktrees > 0 {
            let shown = visibility.showsHiddenWorktrees.contains(project)
            Button(shown ? "Leave Out Hidden Worktrees" : "Show Hidden Worktrees (\(hiddenWorktrees))") {
                if shown {
                    visibility.showsHiddenWorktrees.remove(project)
                } else {
                    visibility.showsHiddenWorktrees.insert(project)
                }
            }
        }
        Divider()
        ProjectColorMenu(colors: model.projectColors, project: project)
        Divider()
        let hidden = visibility.isHidden(project)
        Button(hidden ? "Unhide Project" : "Hide Project") { visibility.setHidden(project, !hidden) }
    }
}

/// The project's menu → Colour (phase 11, P4.A): Automatic or one of the
/// eight mark colours, checked at the current choice.
struct ProjectColorMenu: View {
    let colors: ProjectColors
    let project: ProjectID

    var body: some View {
        let chosen = colors.isChosen(project) ? colors.index(of: project) : nil
        Menu("Colour") {
            Toggle(
                "Automatic (\(ProjectColors.names[ProjectColors.automatic(for: project)]))",
                isOn: Binding(get: { chosen == nil }, set: { _ in colors.setIndex(nil, for: project) }))
            Divider()
            ForEach(ProjectColors.names.indices, id: \.self) { index in
                Toggle(
                    ProjectColors.names[index],
                    isOn: Binding(get: { chosen == index }, set: { _ in colors.setIndex(index, for: project) }))
            }
        }
    }
}

/// A row of a project's worktree tree (phase 15): the main folder or a
/// worktree, with its own sessions, activity and badge. Choosing it shows
/// its most recent session; nothing is attached or started.
struct WorktreeRow: View {
    let model: AppModel
    let project: ProjectID
    let entry: WorktreeEntry
    /// The project's attention items, most urgent first.
    let projectAttention: [AttentionItem]
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        let sessions = model.sessions(of: entry, in: project)
        let live = sessions.reduce(0) { $0 + ($1.isLive ? 1 : 0) }
        let ids = Set(sessions.map(\.id))
        let attention = projectAttention.filter { ids.contains($0.session) }
        let isWorking = sessions.contains { $0.indicator == .working }
        let isRemoving = model.worktreeLists.removing.contains(entry.id)
        let isHidden = model.sidebarVisibility.isHidden(worktree: entry.id, in: project)
        let summary =
            isRemoving
            ? "removing…"
            : entry.isMissing ? "folder not found" : ProjectRow.summary(total: sessions.count, live: live)
        Button {
            model.show(entry, in: project)
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.space2) {
                HStack(spacing: DesignTokens.space6) {
                    Image(systemName: !entry.isWorktree ? "folder" : isHidden ? "eye.slash" : "arrow.triangle.branch")
                        .foregroundStyle(DesignTokens.textMuted)
                        .imageScale(.small)
                        .frame(width: DesignTokens.space16)
                    Text(entry.name)
                        .foregroundStyle(
                            entry.isMissing || isHidden ? DesignTokens.textSecondary : DesignTokens.textPrimary
                        )
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if isWorking { ActivityRing() }
                    Spacer(minLength: DesignTokens.space4)
                    if isRemoving {
                        ProgressView().controlSize(.mini)
                    } else if isHidden {
                        // A hidden worktree shown for now: one click brings it back.
                        Image(systemName: "eye")
                            .foregroundStyle(DesignTokens.textLink)
                            .imageScale(.small)
                            .contentShape(Rectangle())
                            .onTapGesture { model.sidebarVisibility.setHidden(worktree: entry.id, in: project, false) }
                            .help("Unhide")
                            .accessibilityLabel("Unhide")
                    } else if let urgent = attention.first {
                        AttentionBadge(count: attention.count, kind: urgent.reason.feedbackKind)
                    }
                }
                Text(summary)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(isSelected ? DesignTokens.textMuted : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .padding(.leading, DesignTokens.space16 + DesignTokens.space6)
            }
            .padding(.leading, DesignTokens.space8 + DesignTokens.treeIndent + DesignTokens.space6)
            .padding(.trailing, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey))
            .opacity(isRemoving ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isRemoving)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help(isHidden ? "\(entry.id)\nHidden from the tree" : entry.id)
        .contextMenu { WorktreeActions(model: model, target: WorktreeTarget(project: project, entry: entry)) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("worktree-row")
        .accessibilityLabel(
            entry.isMain
                ? "\(entry.name), main folder"
                : entry.isProjectFolder
                    ? "\(entry.name), project folder" : "\(entry.name), \(isHidden ? "hidden worktree" : "worktree")"
        )
        .accessibilityValue(
            attention.isEmpty
                ? summary : "\(summary) · \(attention.count) need\(attention.count == 1 ? "s" : "") attention"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A repository inside the project's folder (phase 11, P2.A): its colour
/// square, name, and its branch (or commit) with its changes. Chosen, the
/// Changes tab shows that repository's changes; nothing starts.
struct RepositoryRow: View {
    let model: AppModel
    let project: ProjectID
    let repository: ProjectRepository
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        let detail = Self.detail(of: repository)
        Button {
            model.showRepository(repository, in: project)
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.space2) {
                HStack(spacing: DesignTokens.space6) {
                    RepositorySquare(index: model.markIndex(of: repository, in: project))
                        .frame(width: DesignTokens.space16)
                    Text(repository.name)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: DesignTokens.space4)
                }
                Text(detail)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(isSelected ? DesignTokens.textMuted : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, DesignTokens.space16 + DesignTokens.space6)
            }
            .padding(.leading, DesignTokens.space8 + DesignTokens.treeIndent + DesignTokens.space6)
            .padding(.trailing, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help(repository.id)
        .contextMenu {
            if let target = model.branchRepository(repository, in: project) {
                RepositoryBranchMenu(model: model, repository: target, branches: repository.branches)
                Divider()
            }
            Button("Show Changes") { model.showRepository(repository, in: project) }
            Button("Show in Finder") { FileActions.reveal(repository.id) }
            Button("Copy Path") { FileActions.copy(repository.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("repository-row")
        .accessibilityLabel("\(repository.name), repository")
        .accessibilityValue(detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// "f30c-site-icons · 3 changed", "067e5f5 · detached".
    static func detail(of repository: ProjectRepository) -> String {
        var parts: [String] = []
        switch repository.head {
        case .branch(let name): parts.append(name)
        case .detached(let commit): parts.append(commit + " · detached")
        case nil: parts.append((repository.id as NSString).abbreviatingWithTildeInPath)
        }
        if let changes = repository.changes, changes > 0 { parts.append("\(changes) changed") }
        return parts.joined(separator: " · ")
    }
}

/// "Other worktrees · 2" (phase 11, P2.A): the worktrees of the project's
/// repository that live elsewhere, folded under its repositories.
struct OtherWorktreesRow: View {
    let count: Int
    let isOpen: Bool
    let toggle: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: DesignTokens.space6) {
                Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                    .foregroundStyle(DesignTokens.textMuted)
                    .imageScale(.small)
                    .frame(width: DesignTokens.space16)
                Text("Other worktrees")
                    .foregroundStyle(DesignTokens.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DesignTokens.space4)
                Text("\(count)")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            .padding(.leading, DesignTokens.space8 + DesignTokens.treeIndent + DesignTokens.space6)
            .padding(.trailing, DesignTokens.space8)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: false, isHovered: isHovered, isActive: true))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help("Worktrees of the project's repository in other folders")
        .accessibilityIdentifier("other-worktrees")
        .accessibilityLabel("Other worktrees")
        .accessibilityValue("\(count)")
        .accessibilityAddTraits(.isButton)
    }
}

/// The bottom island of the left column (phase 15, `AttentionIsland`): the
/// sessions of every project that need the user, oldest first, with the
/// count in its header (`UX.md`, "Attention and notifications").
struct AttentionIsland: View {
    let model: AppModel

    var body: some View {
        let items = model.attention.items
        VStack(spacing: 0) {
            SectionHeader(title: "Attention", count: items.count)
                .padding(.bottom, DesignTokens.space2)
            if items.isEmpty {
                Text("No session needs you")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .padding(.horizontal, DesignTokens.space12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(items, id: \.session) { entry in
                            if let item = model.session(entry.session) {
                                AttentionRow(model: model, item: item, entry: entry)
                            }
                        }
                    }
                    .padding(.bottom, DesignTokens.space6)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("attention-island")
    }
}

/// A session that needs the user, in the Attention island: every project's,
/// oldest first (`UX.md`, "Attention and notifications"). A click opens it.
struct AttentionRow: View {
    let model: AppModel
    let item: SessionItem
    let entry: AttentionItem
    @State private var isHovered = false
    private static let format = ActivityTimeFormat()

    var body: some View {
        let project = model.projects.project(item.projectID)?.name ?? ""
        // A session in a worktree names it: "lumen-shop › fix-cart".
        let place = model.worktreeFolderName(of: item.session.workspaceID).map { "\(project) › \($0)" } ?? project
        let reason = entry.reason.phrase(detail: item.agentStatus.detail)
        let short =
            entry.reason == .inputRequired || entry.reason == .taskCompleted
            ? item.agentShortDescription ?? reason : entry.reason.shortPhrase
        Button {
            model.open(item)
        } label: {
            HStack(alignment: .top, spacing: DesignTokens.space6) {
                StatusDot(indicator: item.indicator, isUnread: true)
                    .padding(.top, DesignTokens.space2)
                VStack(alignment: .leading, spacing: DesignTokens.space2) {
                    HStack(spacing: DesignTokens.space4) {
                        Text(item.title)
                            .foregroundStyle(DesignTokens.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: DesignTokens.space4)
                        Text(Self.format.short(entry.since, now: model.time.now().wall))
                            .font(DesignTokens.secondaryFont)
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textSecondary)
                            .lineLimit(1)
                            .fixedSize()
                            .help(Self.format.full(entry.since))
                    }
                    Text(verbatim: "\(place) · \(short)")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help("\(item.provider.displayName) in \(project) \(reason)")
                }
            }
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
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
            HStack(spacing: DesignTokens.space6) {
                Image(systemName: "magnifyingglass")
                Text("Search")
                Spacer()
                Text("⌘K").foregroundStyle(DesignTokens.textSecondary)
            }
            .foregroundStyle(DesignTokens.textMuted)
            .padding(.horizontal, DesignTokens.space8)
            .frame(height: DesignTokens.iconButtonSize + DesignTokens.space6)
            .background {
                RoundedRectangle(cornerRadius: DesignTokens.tabRadius, style: .continuous)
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
                Label("Add Project…", systemImage: "folder.badge.plus")
                    .padding(.horizontal, DesignTokens.space6)
                    .frame(height: DesignTokens.rowHeight)
            }
            .buttonStyle(HoverButtonStyle())
            .help("Add a project folder")
            .accessibilityLabel("Add Project")
            .accessibilityIdentifier("add-project")
            .disabled(!model.projects.isLoaded)
            Spacer()
        }
        .font(DesignTokens.bodyFont)
        .foregroundStyle(DesignTokens.textPrimary)
        .padding(.horizontal, DesignTokens.space6)
        .padding(.vertical, DesignTokens.space4)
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
