import Foundation

/// Where a project or a group dragged in the project list lands (phase 22,
/// F40): a project into any section, before one of its rows; a group
/// between the groups. Positions are along the list, in its coordinates.
public enum SidebarDrop {
    /// A section as the list shows it: its header and its rows on screen.
    public struct Section: Sendable {
        public let kind: ProjectSection.Kind
        public let header: ClosedRange<Double>?
        /// The rows shown, in order; none while the group is folded.
        public let rows: [ProjectID]

        public init(kind: ProjectSection.Kind, header: ClosedRange<Double>?, rows: [ProjectID]) {
            self.kind = kind
            self.header = header
            self.rows = rows
        }
    }

    public struct ProjectSlot: Hashable, Sendable {
        public let section: ProjectSection.Kind
        /// Nil: the section's end.
        public let before: ProjectID?

        public init(section: ProjectSection.Kind, before: ProjectID?) {
            self.section = section
            self.before = before
        }
    }

    /// The section under `position` — the last whose top is above it, the
    /// first above them all — and the row there the project goes before.
    public static func projectSlot(
        at position: Double, sections: [Section], spans: [ProjectID: ClosedRange<Double>], moving id: ProjectID
    ) -> ProjectSlot? {
        let tops = sections.map { section in
            section.header?.lowerBound ?? section.rows.compactMap { spans[$0]?.lowerBound }.min()
        }
        guard let first = sections.indices.first(where: { tops[$0] != nil }) else { return nil }
        let index = sections.indices.last { tops[$0].map { $0 <= position } ?? false } ?? first
        let section = sections[index]
        let before = Reorder.target(at: position, rows: section.rows, spans: spans, moving: id)
        return ProjectSlot(section: section.kind, before: before)
    }

    /// The group a dragged group goes before; nil after the last group.
    /// `spans` are the groups' whole blocks: the header and its rows.
    public static func groupSlot(
        at position: Double, groups: [String], spans: [String: ClosedRange<Double>], moving name: String
    ) -> String? {
        Reorder.target(at: position, rows: groups, spans: spans, moving: name)
    }
}
