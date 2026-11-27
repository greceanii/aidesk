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
    /// The "Hidden" group is folded unless opened.
    @State private var showsHiddenProjects = false
    /// The project being dragged, set when the drag begins (F9). A drag has
    /// no end to report, so what the list shows follows `slot` only, and a
    /// cancelled drag leaves this set (`ReorderDrag`).
    @State private var dragged: ProjectID?
    /// Where it would land, in any section (F40), while the pointer is there.
    @State private var slot: SidebarDrop.ProjectSlot?
    /// A group being dragged by its header (F40), and the group it would
    /// land before; `before` nil is after the last group.
    @State private var draggedGroup: String?
    @State private var groupSlot: GroupSlot?
    @State private var rows = ReorderRows<ProjectID>()
    @State private var headers = ReorderRows<ProjectSection.Kind>()
    @State private var position = ScrollPosition()
    @State private var scrollY: CGFloat = 0
    @State private var listHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0

    nonisolated private static let space = "project-list"

    private struct GroupSlot: Equatable {
        var before: String?
    }

    /// The lines of the list in order, after the sections, the folded groups
    /// and the hidden projects.
    private var lines: [SidebarLine] {
        SidebarLine.lines(
            sections: listedSections, hidden: model.sidebarVisibility.hiddenProjects,
            showsHidden: showsHiddenProjects, isExpanded: isExpanded, naming: model.shell.namingProjectGroup)
    }

    /// The sections listed: while a project is dragged, an empty Pinned and
    /// Projects too, to be dropped into (F40).
    private var listedSections: [ProjectSection] {
        dragged != nil ? model.projects.dropSections : model.projects.shownSections
    }

    var body: some View {
        VStack(spacing: 0) {
            SearchEverythingButton(model: model)
                .padding([.horizontal, .top], DesignTokens.space8)
                .padding(.bottom, DesignTokens.space6)
            ProjectTabs(model: model)
                .padding(.horizontal, DesignTokens.space8)
                .padding(.bottom, DesignTokens.space2)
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
                    if model.projects.isLoaded, model.projects.showsInWork, lines.isEmpty {
                        InWorkEmpty()
                    } else if model.projects.isLoaded, model.projects.projects.isEmpty {
                        SectionHeader(title: "Projects")
                        Text("No projects yet.")
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textSecondary)
                            .padding(.horizontal, DesignTokens.space12)
                    }
                    // One flat list with explicit IDs (F24): with a ForEach per
                    // section, a row that changed section (pinned, unpinned,
                    // moved to a group) or a new project kept its old values in
                    // the lazy stack — the old icon, "Pin" in its menu, the
                    // selection — until a restart.
                    ForEach(lines) { line in
                        switch line {
                        case .header(let section, let count):
                            sectionHeader(section, count: count)
                        case .project(let project, let section, let isLast):
                            draggableRows(project, in: section, isLast: isLast)
                        case .hiddenHeader(let count):
                            // Hidden projects (gate 3): one folded group at the end; their sessions keep running.
                            SectionHeader(
                                title: "Hidden", count: count, isCollapsible: true, isExpanded: showsHiddenProjects
                            ) { showsHiddenProjects.toggle() }
                        case .hiddenProject(let project):
                            VStack(alignment: .leading, spacing: 0) { projectRows(project) }
                        case .nameField(let renaming):
                            ProjectGroupNameField(model: model, initial: renaming ?? "")
                        }
                    }
                }
                .padding(.bottom, DesignTokens.space6)
            }
            .coordinateSpace(.named(Self.space))
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentOffset.y
            } action: { _, new in
                scrollY = new
            }
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentSize.height
            } action: { _, new in
                contentHeight = new
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                listHeight = $0
            }
            .onDrop(
                of: [ReorderDrag.projectType],
                delegate: ReorderDropDelegate(
                    isDragging: { dragged != nil || draggedGroup != nil }, update: updateSlot,
                    exited: {
                        slot = nil
                        groupSlot = nil
                    },
                    drop: {
                        defer {
                            slot = nil
                            dragged = nil
                            groupSlot = nil
                            draggedGroup = nil
                        }
                        if let draggedGroup, let groupSlot {
                            model.projects.moveGroup(draggedGroup, before: groupSlot.before)
                            return true
                        }
                        guard let dragged, let slot else { return false }
                        model.projects.move(dragged, to: slot.section, before: slot.before)
                        return true
                    })
            )
            .accessibilityIdentifier("projects")
            SidebarFooter(model: model)
                .overlay(alignment: .top) {
                    Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
                }
        }
    }

    /// A row of a section with what moving it needs (F9): the row itself
    /// starts a drag, its tree follows it, and the accent line shows the place.
    private func draggableRows(_ project: Project, in section: ProjectSection, isLast: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            projectRows(project)
        }
        .opacity(isLifted(project.id, in: section.kind) ? 0.35 : 1)
        .overlay(alignment: .top) {
            if slot?.before == project.id { dropLine.offset(y: -1) }
        }
        .overlay(alignment: .bottom) {
            if isLast, slot == SidebarDrop.ProjectSlot(section: section.kind, before: nil) {
                dropLine.offset(y: 1)
            } else if isLast, groupSlot == GroupSlot(before: nil), section.kind == lastGroup {
                dropLine.offset(y: 1)
            }
        }
        .onDrag {
            dragged = project.id
            draggedGroup = nil
            return ReorderDrag.itemProvider(of: ReorderDrag.projectType)
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.space))
        } action: { frame in
            rows.set(project.id, frame.minY, frame.maxY)
        }
        .onDisappear { rows.spans[project.id] = nil }
    }

    private var dropLine: some View {
        Rectangle()
            .fill(DesignTokens.accent)
            .frame(height: DesignTokens.strokeFocus)
            .padding(.horizontal, DesignTokens.space8)
    }

    /// The place for the pointer (F40): a project lands in the section under
    /// it — into Pinned it pins, into a group it joins it — before the row
    /// there; a group lands between the groups.
    private func updateSlot(_ point: CGPoint) -> Bool {
        defer { scrollAtEdges(point.y) }
        let sections = listedSections
        let hidden = model.sidebarVisibility.hiddenProjects
        func shown(_ section: ProjectSection) -> [ProjectID] {
            section.projects.map(\.id).filter { !hidden.contains($0) }
        }
        if let draggedGroup {
            var names: [String] = []
            var spans: [String: ClosedRange<Double>] = [:]
            for section in sections {
                guard case .group(let name) = section.kind else { continue }
                names.append(name)
                guard let header = headers.spans[section.kind] else { continue }
                let bottom = shown(section).compactMap { rows.spans[$0]?.upperBound }.max() ?? header.upperBound
                spans[name] = header.lowerBound...max(header.upperBound, bottom)
            }
            groupSlot = GroupSlot(
                before: SidebarDrop.groupSlot(at: Double(point.y), groups: names, spans: spans, moving: draggedGroup))
            return true
        }
        guard let dragged else {
            slot = nil
            return false
        }
        let blocks = sections.map { section in
            SidebarDrop.Section(
                kind: section.kind, header: headers.spans[section.kind],
                rows: isExpanded(section) ? shown(section) : [])
        }
        slot = SidebarDrop.projectSlot(at: Double(point.y), sections: blocks, spans: rows.spans, moving: dragged)
        return slot != nil
    }

    /// A row dimmed while it is dragged, alone or with its group.
    private func isLifted(_ project: ProjectID, in section: ProjectSection.Kind) -> Bool {
        if let draggedGroup, groupSlot != nil { return section == .group(draggedGroup) }
        return slot != nil && dragged == project
    }

    /// The last group's kind: a group dropped after it shows the line there.
    private var lastGroup: ProjectSection.Kind? {
        model.projects.sections.last { section in
            if case .group = section.kind { return true }
            return false
        }?.kind
    }

    /// A section's header: a group's has its menu, is dragged to move the
    /// group, and lights up while a project would be dropped into it (F40).
    @ViewBuilder private func sectionHeader(_ section: ProjectSection, count: Int) -> some View {
        let header = SectionHeader(
            title: section.title, count: isGroup(section) && count > 0 ? count : nil,
            isCollapsible: isGroup(section), isExpanded: isExpanded(section)
        ) { toggle(section) }
        .background {
            // A group, or an empty section shown for the drag: it has no row to draw a line at.
            if let slot, slot.section == section.kind, isGroup(section) || section.projects.isEmpty,
                let dragged, ProjectSection.section(of: dragged, in: model.projects.sections)?.kind != section.kind
            {
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .fill(DesignTokens.selectionActiveMuted)
                    .padding(.horizontal, DesignTokens.rowSelectionInset)
            }
        }
        .overlay(alignment: .top) {
            if case .group(let name) = section.kind, groupSlot?.before == name {
                dropLine.offset(y: -1)
            } else if section.kind == .ungrouped, groupSlot == GroupSlot(before: nil), lastGroup == nil {
                dropLine.offset(y: -1)
            }
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.space))
        } action: { frame in
            headers.set(section.kind, frame.minY, frame.maxY)
        }
        .onDisappear { headers.spans[section.kind] = nil }
        if case .group(let name) = section.kind {
            header
                .opacity(draggedGroup == name && groupSlot != nil ? 0.35 : 1)
                .onDrag {
                    draggedGroup = name
                    dragged = nil
                    return ReorderDrag.itemProvider(of: ReorderDrag.projectType)
                }
                .islandContextMenu(model: model) { ProjectGroupActions.entries(model: model, name: name) }
                .accessibilityIdentifier("project-group-header")
        } else {
            header
        }
    }

    private func scrollAtEdges(_ y: CGFloat) {
        if y < ReorderDrag.edge, scrollY > 0 {
            position.scrollTo(y: max(0, scrollY - ReorderDrag.scrollStep))
        } else if y > listHeight - ReorderDrag.edge, scrollY < contentHeight - listHeight {
            position.scrollTo(y: min(contentHeight - listHeight, scrollY + ReorderDrag.scrollStep))
        }
    }

    /// A project's row and, unfolded, its tree: the worktrees of its
    /// repository, or — when its folder holds two or more repositories
    /// (phase 11, P2.A) — those repositories, each with its worktrees.
    @ViewBuilder private func projectRows(_ project: Project) -> some View {
        let repositories = model.projectRepositories.shownRepositories(of: project.id)
        let entries = model.worktreeEntries(of: project.id)
        let isCurrent = project.id == model.currentProjectID
        // The environment the window shows: the active session's, or the one chosen in the tree.
        let shownWorkspace = isCurrent ? model.currentWorkspaceID : nil
        // Folded or open as the user left it, across launches (F25).
        let isFolded = model.isFolded(project.id)
        // The current project is always marked; with its tree open the
        // shown environment's row has the selection and the project row
        // the quieter inactive colour.
        ProjectRow(
            model: model, project: project, isSelected: isCurrent,
            tree: repositories.isEmpty && entries.isEmpty ? nil : !isFolded
        ) {
            model.toggleFolded(project.id)
        }
        if !isFolded {
            // Read once for the whole tree, not once per row.
            let attention = model.attentionItems(in: project.id)
            if repositories.isEmpty {
                ForEach(TreeItem.keyed(entries, under: "\(project.id)")) { item in
                    WorktreeRow(
                        model: model, project: project.id, entry: item.value, projectAttention: attention,
                        isSelected: model.isShown(item.value, in: project.id))
                }
            } else {
                let isProjectFolderShown = shownWorkspace != nil && shownWorkspace == model.workspaceIDs[project.id]
                let chosen = isProjectFolderShown ? model.changesRepository?.id : nil
                ForEach(TreeItem.keyed(repositories, under: "\(project.id)")) { item in
                    // A repository is its main folder; its worktrees are nested
                    // under it (the user, 2026-10-28), open while one is shown.
                    let repository = item.value
                    let children = model.worktreeEntries(of: repository, in: project.id)
                    let showsOne = children.contains { model.isShown($0, in: project.id) }
                    let isOpen = showsOne || !model.isFolded(project.id, repository: repository.id)
                    RepositoryRow(
                        model: model, project: project.id, repository: repository,
                        isSelected: repository.id == chosen, tree: children.isEmpty ? nil : isOpen
                    ) {
                        model.toggleFolded(project.id, repository: repository.id)
                    }
                    if isOpen {
                        ForEach(TreeItem.keyed(children, under: item.id)) { child in
                            WorktreeRow(
                                model: model, project: project.id, entry: child.value, projectAttention: attention,
                                isSelected: model.isShown(child.value, in: project.id), depth: 2)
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

/// A tree row keyed by its project and its parent row: one folder can be in
/// several projects' trees (worktrees of one repository), and the lazy stack
/// drops a row whose ID another row has (the user, 2026-10-28).
struct TreeItem<Value: Identifiable<String>>: Identifiable {
    let id: String
    let value: Value

    static func keyed(_ values: [Value], under parent: String) -> [TreeItem] {
        values.map { TreeItem(id: parent + "|" + $0.id, value: $0) }
    }
}

/// One line of the project list: a section's header or a project with its
/// tree. The ID says what the line is, never where it is, so a project that
/// moves to another section stays the same line with its new values (F24).
enum SidebarLine: Identifiable {
    case header(ProjectSection, count: Int)
    case project(Project, section: ProjectSection, isLast: Bool)
    case hiddenHeader(count: Int)
    case hiddenProject(Project)
    /// The name field of a new group, or over the header of `renaming` (F40).
    case nameField(renaming: String?)

    var id: String {
        switch self {
        case .header(let section, _): "section|\(section.kind)"
        case .project(let project, _, _): "project|\(project.id)"
        case .hiddenHeader: "hidden"
        case .hiddenProject(let project): "project|\(project.id)"
        case .nameField: "group-name-field"
        }
    }

    /// The hidden projects are listed under "Hidden", in the sidebar's order
    /// (the sections' own). A section that is not expanded (`isExpanded`, the
    /// same rule its header's chevron shows) lists its header only.
    ///
    /// A group made in the app is listed while empty (F40). A new group's
    /// name field stands first among the groups; a renamed group's takes
    /// the place of its header.
    static func lines(
        sections: [ProjectSection], hidden: Set<ProjectID>, showsHidden: Bool,
        isExpanded: (ProjectSection) -> Bool, naming: ShellState.ProjectGroupNaming? = nil
    ) -> [SidebarLine] {
        var lines: [SidebarLine] = []
        var isFieldPlaced = naming == nil || naming?.renaming != nil || sections.contains { $0.kind == .inWork }
        for section in sections {
            if !isFieldPlaced, section.kind != .pinned {
                lines.append(.nameField(renaming: nil))
                isFieldPlaced = true
            }
            let shown = section.projects.filter { !hidden.contains($0.id) }
            guard !shown.isEmpty || section.projects.isEmpty else { continue }
            if case .group(let name) = section.kind, naming?.renaming == name {
                lines.append(.nameField(renaming: name))
            } else if section.kind == .inWork {
                // The In Work tab is one flat list, without a header (F43).
                guard !shown.isEmpty else { continue }
            } else {
                lines.append(.header(section, count: shown.count))
            }
            guard isExpanded(section), let last = shown.last else { continue }
            lines += shown.map { .project($0, section: section, isLast: $0.id == last.id) }
        }
        if !isFieldPlaced { lines.append(.nameField(renaming: nil)) }
        let hiddenOnes = sections.flatMap(\.projects).filter { hidden.contains($0.id) }
        if !hiddenOnes.isEmpty {
            lines.append(.hiddenHeader(count: hiddenOnes.count))
            if showsHidden { lines += hiddenOnes.map(SidebarLine.hiddenProject) }
        }
        return lines
    }
}

/// "Pinned", a group's name with its count, "Projects", or "Attention" with
/// its count (`SectionHeader` of the system).
struct SectionHeader<Accessory: View>: View {
    let title: String
    var count: Int?
    var isCollapsible = false
    var isExpanded = true
    var toggle: () -> Void = {}
    /// A control right after the count, such as Attention's history button (F28).
    @ViewBuilder var accessory: Accessory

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
            accessory
        }
        .font(DesignTokens.secondaryStrongFont)
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, DesignTokens.space12)
        .padding(.top, DesignTokens.space10)
        .padding(.bottom, DesignTokens.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { if isCollapsible { toggle() } }
        .accessibilityElement(children: Accessory.self == EmptyView.self ? .combine : .contain)
        .accessibilityAddTraits(isCollapsible ? .isButton : .isHeader)
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(
        title: String, count: Int? = nil, isCollapsible: Bool = false, isExpanded: Bool = true,
        toggle: @escaping () -> Void = {}
    ) {
        self.init(
            title: title, count: count, isCollapsible: isCollapsible, isExpanded: isExpanded, toggle: toggle,
            accessory: { EmptyView() })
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
        let isInWork = model.projects.isInWork(project.id)
        Button {
            model.selectProject(project.id)
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.space2) {
                HStack(spacing: DesignTokens.space6) {
                    // The chevron's place is kept without worktrees too, so
                    // every project's icon lines up (the user, 2026-11-26).
                    Group {
                        if let tree {
                            Image(systemName: tree ? "chevron.down" : "chevron.right")
                                .font(DesignTokens.disclosureFont)
                                .foregroundStyle(DesignTokens.textMuted)
                                .contentShape(Rectangle())
                                .onTapGesture(perform: toggleTree)
                                .accessibilityLabel(tree ? "Fold worktrees" : "Unfold worktrees")
                        } else {
                            Color.clear.accessibilityHidden(true)
                        }
                    }
                    .frame(width: DesignTokens.space10)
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
                    if isInWork || isHovered {
                        InWorkStar(isOn: isInWork) { model.projects.setInWork(project.id, !isInWork) }
                    }
                }
                summaryLine(total: total, live: live)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(isSelected ? DesignTokens.textMuted : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .padding(
                        .leading,
                        DesignTokens.space10 + DesignTokens.space6 + DesignTokens.space16 + DesignTokens.space6)
            }
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(
                RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey && tree != true)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(ReorderRowButtonStyle())
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help(helpText)
        .islandContextMenu(model: model) {
            ProjectActions.entries(model: model, project: project)
            SidebarVisibilityActions.entries(model: model, project: project.id)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("project-row")
        .accessibilityLabel(project.name)
        .accessibilityValue(summary(total: total, live: live, attention: attention.count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Move Up") { model.moveProject(project.id, up: true) }
        .accessibilityAction(named: "Move Down") { model.moveProject(project.id, up: false) }
        .accessibilityAction(named: isInWork ? "Remove from In Work" : "Add to In Work") {
            model.projects.setInWork(project.id, !isInWork)
        }
    }

    /// A project hidden until a moment says so on its second line (F10).
    private func summaryLine(total: Int, live: Int) -> Text {
        let summary = Self.summaryText(total: total, live: live)
        guard let until = model.sidebarVisibility.hiddenUntil[project.id] else { return summary }
        let moment = HideUntilText.row(until, now: model.time.now().wall)
        return Text(verbatim: "\(moment) · ") + summary
    }

    private var helpText: String {
        guard let until = model.sidebarVisibility.hiddenUntil[project.id] else {
            return "\(project.name)\n\(project.rootPath)"
        }
        return "\(project.name)\n\(project.rootPath)\nHidden until \(HideUntilText.exact(until))"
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

    /// The summary as the row shows it: "N running" a little stronger, so the
    /// live sessions stand out (the second beta day, F16).
    static func summaryText(total: Int, live: Int) -> Text {
        guard total > 0, live > 0 else { return Text(verbatim: summary(total: total, live: live)) }
        let sessions = total == 1 ? "1 session" : "\(total) sessions"
        let running = Text(verbatim: "\(live) running").font(DesignTokens.secondaryStrongFont)
        return Text("\(sessions) · \(running)")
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
@MainActor
enum SidebarVisibilityActions {
    @MenuBuilder static func entries(model: AppModel, project: ProjectID) -> [MenuEntry] {
        let visibility = model.sidebarVisibility
        let hiddenWorktrees = visibility.hiddenWorktrees[project]?.count ?? 0
        if hiddenWorktrees > 0 {
            let shown = visibility.showsHiddenWorktrees.contains(project)
            MenuEntry.button(shown ? "Leave Out Hidden Worktrees" : "Show Hidden Worktrees (\(hiddenWorktrees))") {
                if shown {
                    visibility.showsHiddenWorktrees.remove(project)
                } else {
                    visibility.showsHiddenWorktrees.insert(project)
                }
            }
        }
        MenuEntry.divider
        colour(model.projectColors, project: project)
        MenuEntry.divider
        let hidden = visibility.isHidden(project)
        if hidden { MenuEntry.button("Show Now") { model.setHidden(project, false) } }
        if !hidden || visibility.hiddenUntil[project] != nil {
            MenuEntry.button("Hide Project") { model.setHidden(project, true) }
        }
        hideUntil(model: model, project: project)
    }

    /// Hide Until ▸ the times as in Slack, each with the moment it means (F10).
    private static func hideUntil(model: AppModel, project: ProjectID) -> MenuEntry {
        let now = model.time.now().wall
        return MenuEntry.submenu("Hide Until") {
            if let current = model.sidebarVisibility.hiddenUntil[project] {
                MenuEntry.note("Now \(HideUntilText.row(current, now: now))")
                MenuEntry.divider
            }
            for choice in [HideUntilChoice.thirtyMinutes, .oneHour, .threeHours] {
                MenuEntry.button(choice.title, detail: choice.detail(after: now)) {
                    model.hide(project, until: choice.moment(after: model.time.now().wall))
                }
            }
            MenuEntry.divider
            for choice in [HideUntilChoice.tomorrow, .monday] {
                MenuEntry.button(choice.title, detail: choice.detail(after: now)) {
                    model.hide(project, until: choice.moment(after: model.time.now().wall))
                }
            }
            MenuEntry.divider
            MenuEntry.button("Custom…") { model.shell.hidingUntilProject = project }
        }
    }

    /// Colour (phase 11, P4.A): Automatic or one of the eight mark colours,
    /// checked at the current choice.
    static func colour(_ colors: ProjectColors, project: ProjectID) -> MenuEntry {
        let chosen = colors.isChosen(project) ? colors.index(of: project) : nil
        return MenuEntry.submenu("Colour") {
            MenuEntry.toggle(
                "Automatic (\(ProjectColors.names[ProjectColors.automatic(for: project)]))", isOn: chosen == nil
            ) { colors.setIndex(nil, for: project) }
            MenuEntry.divider
            for index in ProjectColors.names.indices {
                MenuEntry.toggle(ProjectColors.names[index], isOn: chosen == index, square: index) {
                    colors.setIndex(index, for: project)
                }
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
    /// 2 under a repository's row (the user, 2026-10-28).
    var depth = 1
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
                (isRemoving || entry.isMissing
                    ? Text(verbatim: summary) : ProjectRow.summaryText(total: sessions.count, live: live))
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(isSelected ? DesignTokens.textMuted : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .padding(.leading, DesignTokens.space16 + DesignTokens.space6)
            }
            .padding(.leading, DesignTokens.space8 + DesignTokens.treeIndent * CGFloat(depth) + DesignTokens.space6)
            .padding(.trailing, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey))
            .opacity(isRemoving ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(ReorderRowButtonStyle())
        .disabled(isRemoving)
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help(isHidden ? "\(entry.id)\nHidden from the tree" : entry.id)
        .islandContextMenu(model: model) {
            WorktreeActions.entries(model: model, target: WorktreeTarget(project: project, entry: entry))
        }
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
    /// Nil without worktrees; true while they are unfolded.
    var tree: Bool?
    var toggleTree: () -> Void = {}
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        let detail = Self.detail(of: repository)
        Button {
            model.showRepository(repository, in: project)
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.space2) {
                HStack(spacing: DesignTokens.space6) {
                    // The chevron sits in the indent, so every square lines up.
                    Group {
                        if let tree {
                            Image(systemName: tree ? "chevron.down" : "chevron.right")
                                .font(DesignTokens.disclosureFont)
                                .foregroundStyle(DesignTokens.textMuted)
                                .contentShape(Rectangle())
                                .onTapGesture(perform: toggleTree)
                                .accessibilityLabel(tree ? "Fold worktrees" : "Unfold worktrees")
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: DesignTokens.space10)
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
                    .padding(
                        .leading,
                        DesignTokens.space10 + DesignTokens.space6 + DesignTokens.space16 + DesignTokens.space6)
            }
            // space4 + the chevron's space10 + space6 = the tree's indent and its gap.
            .padding(.leading, DesignTokens.space8 + DesignTokens.space4)
            .padding(.trailing, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
            .background(RowBackground(isSelected: isSelected, isHovered: isHovered, isActive: windowIsKey))
            .contentShape(Rectangle())
        }
        .buttonStyle(ReorderRowButtonStyle())
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .help(repository.id)
        // Its branches and actions in an Islands popup at the pointer, as the
        // top bar's branch popup (the user, 2026-10-28).
        .onSecondaryClick { model.showRepositoryPopup(repository, in: project, at: $0) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("repository-row")
        .accessibilityLabel("\(repository.name), repository")
        .accessibilityValue(detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Show Menu") {
            model.showRepositoryPopup(repository, in: project, at: NSEvent.mouseLocation)
        }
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

/// The bottom island of the left column (phase 15, `AttentionIsland`): the
/// sessions of every project that need the user, oldest first, with the
/// count in its header (`UX.md`, "Attention and notifications").
struct AttentionIsland: View {
    let model: AppModel

    var body: some View {
        let items = model.attention.items
        VStack(spacing: 0) {
            // The count only while something needs you; the history button always (F28).
            SectionHeader(title: "Attention", count: items.isEmpty ? nil : items.count) {
                NotificationHistoryButton(model: model)
            }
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
        .islandContextMenu(model: model) {
            MenuEntry.button("Open") { model.open(item) }
            MenuEntry.button("Mark as Read") { model.markRead(item.id) }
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
            // Add Project… and New Group… (phase 22, F40).
            IslandMenuButton {
                MenuEntry.button("Add Project…", isEnabled: model.projects.isLoaded) {
                    ProjectPicker.addProject(to: model)
                }
                MenuEntry.button("New Group…", isEnabled: model.projects.isLoaded) { model.newProjectGroup() }
            } label: {
                Image(systemName: "plus")
                    .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .help("Add a project or a group")
            .accessibilityLabel("Add")
            .accessibilityIdentifier("projects-add-menu")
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

/// A group's menu, by a right click on its header (phase 22, F40).
@MainActor
enum ProjectGroupActions {
    @MenuBuilder static func entries(model: AppModel, name: String) -> [MenuEntry] {
        let names = model.projects.groups
        let index = names.firstIndex(of: name)
        MenuEntry.button("Rename Group…") { model.renameProjectGroup(name) }
        MenuEntry.button("Move Group Up", isEnabled: index.map { $0 > 0 } ?? false) {
            model.projects.stepGroup(name, up: true)
        }
        MenuEntry.button("Move Group Down", isEnabled: index.map { $0 < names.count - 1 } ?? false) {
            model.projects.stepGroup(name, up: false)
        }
        MenuEntry.divider
        MenuEntry.button("New Group…") { model.newProjectGroup() }
        MenuEntry.divider
        MenuEntry.button("Delete Group…", isDestructive: true) { model.requestDeletingProjectGroup(name) }
    }
}

/// The name field of a new or renamed group (phase 22, F40): Return keeps
/// the name, Esc cancels; leaving it keeps a typed name.
struct ProjectGroupNameField: View {
    let model: AppModel
    let initial: String
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Group name", text: $text)
            .textFieldStyle(.plain)
            .font(DesignTokens.bodyFont)
            .foregroundStyle(DesignTokens.textPrimary)
            .padding(.horizontal, DesignTokens.space6)
            .frame(height: DesignTokens.rowHeight - DesignTokens.space6)
            .background(
                DesignTokens.controlBackground,
                in: RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                    .strokeBorder(DesignTokens.accent, lineWidth: DesignTokens.strokeFocus)
            )
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .focused($isFocused)
            .onAppear {
                text = initial
                isFocused = true
            }
            .onSubmit { model.finishNamingProjectGroup(text) }
            .onExitCommand { model.cancelNamingProjectGroup() }
            .onChange(of: isFocused) { _, focused in
                guard !focused, model.shell.namingProjectGroup != nil else { return }
                if ProjectGroupOrder.clean(text) == nil {
                    model.cancelNamingProjectGroup()
                } else {
                    model.finishNamingProjectGroup(text)
                }
            }
            .accessibilityLabel("Group name")
            .accessibilityIdentifier("project-group-name")
    }
}

/// The projects island's tabs, Projects and In Work with its count (phase
/// 22, F43; ⌃⌘1 / ⌃⌘2). The choice is kept across a restart.
struct ProjectTabs: View {
    let model: AppModel

    var body: some View {
        let count = model.projects.inWorkSection.projects.count
        HStack(spacing: DesignTokens.space2) {
            tab("Projects", count: nil, inWork: false)
            tab("In Work", count: count, inWork: true)
        }
        .padding(DesignTokens.space2)
        .frame(height: DesignTokens.rowHeight + DesignTokens.space4)
        .background(
            DesignTokens.insetBackground,
            in: RoundedRectangle(cornerRadius: DesignTokens.controlRadius + DesignTokens.space2, style: .continuous)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Project list")
    }

    private func tab(_ title: String, count: Int?, inWork: Bool) -> some View {
        let isOn = model.projects.showsInWork == inWork
        return Button {
            model.projects.showInWork(inWork)
        } label: {
            HStack(spacing: DesignTokens.space6) {
                Text(title)
                    .font(isOn ? DesignTokens.bodyStrongFont : DesignTokens.bodyFont)
                    .foregroundStyle(isOn ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                if let count {
                    Text(verbatim: "\(count)")
                        .font(DesignTokens.secondaryFont)
                        .monospacedDigit()
                        .foregroundStyle(DesignTokens.textSecondary)
                }
            }
            .lineLimit(1)
            // Room on both sides of the label (the user, 2026-11-26).
            .padding(.horizontal, DesignTokens.space12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                        .fill(DesignTokens.islandBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                                .strokeBorder(DesignTokens.separator, lineWidth: DesignTokens.strokeHairline))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(inWork ? "The day's projects (⌃⌘2)" : "Every project (⌃⌘1)")
        .accessibilityLabel(count.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(inWork ? "projects-tab-in-work" : "projects-tab-projects")
    }
}

/// A project's star (phase 22, F43): ☆ while the row is hovered adds it to
/// In Work, ★ stays shown and takes it out — in either tab.
struct InWorkStar: View {
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Image(systemName: isOn ? "star.fill" : "star")
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(isOn ? DesignTokens.statusWarning : DesignTokens.textMuted)
            .frame(width: DesignTokens.space16, height: DesignTokens.space16)
            .contentShape(Rectangle())
            .onTapGesture(perform: toggle)
            .help(isOn ? "Remove from In Work" : "Add to In Work")
            .accessibilityHidden(true)
    }
}

/// An empty In Work tab (phase 22, F43).
struct InWorkEmpty: View {
    var body: some View {
        VStack(spacing: DesignTokens.space8) {
            Image(systemName: "star")
                .font(DesignTokens.bodyFont)
                .imageScale(.large)
                .foregroundStyle(DesignTokens.textMuted)
            Text("Nothing in work yet.")
                .font(DesignTokens.bodyFont)
                .foregroundStyle(DesignTokens.textSecondary)
            Text("Add the day's projects with the ☆ on a project's row, or Add to In Work in its menu.")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, DesignTokens.space16)
        .padding(.vertical, DesignTokens.space16)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("in-work-empty")
    }
}
