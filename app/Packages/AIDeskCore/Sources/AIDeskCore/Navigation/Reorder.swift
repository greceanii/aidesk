import Foundation

/// The order of what the user arranges by hand: the projects of a section
/// (F9) and the tabs of a project (F17, phase 16).
public enum Reorder {
    /// The list after moving `id` in front of `target`; nil moves it to the end.
    public static func moved<ID: Hashable>(_ ids: [ID], moving id: ID, before target: ID?) -> [ID] {
        guard ids.contains(id), id != target else { return ids }
        var result = ids.filter { $0 != id }
        if let target, let index = result.firstIndex(of: target) {
            result.insert(id, at: index)
        } else {
            result.append(id)
        }
        return result
    }

    /// The items in the saved order. An item the order does not know yet (a
    /// new tab) goes to the end, in the order the items came.
    public static func arranged<Item, ID: Hashable>(_ items: [Item], by id: (Item) -> ID, order: [ID]) -> [Item] {
        guard !order.isEmpty else { return items }
        let places = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let known = items.filter { places[id($0)] != nil }.sorted { places[id($0)]! < places[id($1)]! }
        return known + items.filter { places[id($0)] == nil }
    }

    /// The row a drop at `position` lands in front of: the first row, in list
    /// order, whose middle is past the position. `spans` has the rows on
    /// screen; below the last of them the next one in the list is the answer,
    /// nil only at the list's real end. The moved row itself is not a target.
    public static func target<ID: Hashable>(
        at position: Double, rows: [ID], spans: [ID: ClosedRange<Double>], moving id: ID
    ) -> ID? {
        var isPastShown = false
        for row in rows where row != id {
            guard let span = spans[row] else {
                if isPastShown { return row }
                continue
            }
            if position < (span.lowerBound + span.upperBound) / 2 { return row }
            isPastShown = true
        }
        return nil
    }
}

/// A move of a row by the keyboard: where it lands. `before` nil is the end.
public struct ReorderStep: Hashable, Sendable {
    public let before: ProjectID?

    public init(before: ProjectID?) {
        self.before = before
    }
}

extension ProjectSection {
    /// The section a project is listed in.
    public static func section(of id: ProjectID, in sections: [ProjectSection]) -> ProjectSection? {
        sections.first { section in section.projects.contains { $0.id == id } }
    }

    /// Move Up / Move Down: one row among the rows shown; nil at the ends of
    /// the section and for a hidden project, which has no row in it.
    public static func step(
        of id: ProjectID, up: Bool, in sections: [ProjectSection], hidden: Set<ProjectID> = []
    ) -> ReorderStep? {
        guard !hidden.contains(id), let section = section(of: id, in: sections) else { return nil }
        let shown = section.projects.map(\.id).filter { !hidden.contains($0) }
        guard let index = shown.firstIndex(of: id) else { return nil }
        if up { return index > 0 ? ReorderStep(before: shown[index - 1]) : nil }
        guard index + 1 < shown.count else { return nil }
        return ReorderStep(before: index + 2 < shown.count ? shown[index + 2] : nil)
    }
}

extension Project {
    /// The whole list after moving a project within its section, numbered
    /// from 0. The other sections keep their order and a project never leaves
    /// its section: pinning and grouping stay in the menu (`UX.md`). A target
    /// from another section leaves the list as it is.
    public static func moved(_ id: ProjectID, before target: ProjectID?, in projects: [Project]) -> [Project] {
        let ordered = inListOrder(projects)
        let sections = ProjectSection.sections(of: ordered)
        guard let section = ProjectSection.section(of: id, in: sections) else { return ordered }
        let members = section.projects.map(\.id)
        if let target, !members.contains(target) { return ordered }
        let arranged = Reorder.moved(members, moving: id, before: target)
        var next = arranged.makeIterator()
        let places = Set(members)
        let byID = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0) })
        return ordered.enumerated().map { index, project in
            var result = places.contains(project.id) ? byID[next.next() ?? project.id] ?? project : project
            result.sortOrder = index
            return result
        }
    }
}
