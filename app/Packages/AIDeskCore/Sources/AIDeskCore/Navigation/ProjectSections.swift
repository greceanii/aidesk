import Foundation

/// The project sidebar's order (`UX.md`, "Window"): pinned projects first,
/// then the groups in the user's order (phase 22, F40), then the projects
/// without a group. A pinned project is listed only among the pinned ones,
/// as in the mockup.
public struct ProjectSection: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case pinned
        case group(String)
        case ungrouped
        /// The day's projects, the In Work tab's one flat list (phase 22, F43).
        case inWork
    }

    public let kind: Kind
    public let projects: [Project]

    public var id: Kind { kind }

    public var title: String {
        switch kind {
        case .pinned: "Pinned"
        case .group(let name): name
        case .ungrouped: "Projects"
        case .inWork: "In Work"
        }
    }

    /// The In Work tab's list (phase 22, F43): the projects of `order` that
    /// still exist, in that order, pinned ones too.
    public static func inWork(of projects: [Project], order: [ProjectID]) -> ProjectSection {
        let byID = Dictionary(projects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<ProjectID>()
        let listed = order.compactMap { id in seen.insert(id).inserted ? byID[id] : nil }
        return ProjectSection(kind: .inWork, projects: listed)
    }

    /// Splits projects into the sidebar's sections. Within a section the
    /// stored order is kept (`Project.inListOrder`). The groups follow
    /// `groupOrder` (`ProjectGroupOrder.names`); a group made in the app is
    /// listed while empty, any other empty section is left out — except
    /// with `keepsEmpty`, while a project is dragged: an empty Pinned or
    /// Projects is a place to drop it (pin the first project, take one out
    /// of its group).
    public static func sections(
        of projects: [Project], groupOrder: [String] = [], keepsEmpty: Bool = false
    ) -> [ProjectSection] {
        let ordered = Project.inListOrder(projects)
        var sections: [ProjectSection] = []
        let pinned = ordered.filter(\.isFavorite)
        if !pinned.isEmpty || keepsEmpty { sections.append(ProjectSection(kind: .pinned, projects: pinned)) }
        let grouped = Dictionary(grouping: ordered.filter { !$0.isFavorite && $0.groupName != nil }) { $0.groupName! }
        let saved = Set(groupOrder)
        for name in ProjectGroupOrder.names(saved: groupOrder, projects: projects) {
            let members = grouped[name] ?? []
            guard !members.isEmpty || saved.contains(name) else { continue }
            sections.append(ProjectSection(kind: .group(name), projects: members))
        }
        let ungrouped = ordered.filter { !$0.isFavorite && $0.groupName == nil }
        if !ungrouped.isEmpty || keepsEmpty { sections.append(ProjectSection(kind: .ungrouped, projects: ungrouped)) }
        return sections
    }

    /// Every project in sidebar order, for "previous / next project".
    public static func sidebarOrder(of projects: [Project], groupOrder: [String] = []) -> [ProjectID] {
        sections(of: projects, groupOrder: groupOrder).flatMap { $0.projects.map(\.id) }
    }
}

extension Project {
    /// The group without surrounding blanks; nil for no group or a blank one.
    public var groupName: String? {
        let trimmed = group?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// A new project's default name: the last part of its path.
    public static func defaultName(forPath path: String) -> String {
        let name = URL(filePath: path).lastPathComponent
        return name.isEmpty || name == "/" ? path : name
    }
}
