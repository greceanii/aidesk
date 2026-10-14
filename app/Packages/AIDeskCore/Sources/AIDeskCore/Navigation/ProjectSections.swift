import Foundation

/// The project sidebar's order (`UX.md`, "Window"): pinned projects first,
/// then each group by name, then the projects without a group. A pinned
/// project is listed only among the pinned ones, as in the mockup.
public struct ProjectSection: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case pinned
        case group(String)
        case ungrouped
    }

    public let kind: Kind
    public let projects: [Project]

    public var id: Kind { kind }

    public var title: String {
        switch kind {
        case .pinned: "Pinned"
        case .group(let name): name
        case .ungrouped: "Projects"
        }
    }

    /// Splits projects into the sidebar's sections; empty sections are left
    /// out. Within a section the stored order is kept (`Project.inListOrder`).
    public static func sections(of projects: [Project]) -> [ProjectSection] {
        let ordered = Project.inListOrder(projects)
        var sections: [ProjectSection] = []
        let pinned = ordered.filter(\.isFavorite)
        if !pinned.isEmpty { sections.append(ProjectSection(kind: .pinned, projects: pinned)) }
        let grouped = Dictionary(grouping: ordered.filter { !$0.isFavorite && $0.groupName != nil }) { $0.groupName! }
        // Names that differ only in case are different groups; they sort next to each other.
        let names = grouped.keys.sorted {
            let order = $0.localizedStandardCompare($1)
            return order == .orderedSame ? $0 < $1 : order == .orderedAscending
        }
        for name in names {
            sections.append(ProjectSection(kind: .group(name), projects: grouped[name] ?? []))
        }
        let ungrouped = ordered.filter { !$0.isFavorite && $0.groupName == nil }
        if !ungrouped.isEmpty { sections.append(ProjectSection(kind: .ungrouped, projects: ungrouped)) }
        return sections
    }

    /// Every project in sidebar order, for "previous / next project".
    public static func sidebarOrder(of projects: [Project]) -> [ProjectID] {
        sections(of: projects).flatMap { $0.projects.map(\.id) }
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
