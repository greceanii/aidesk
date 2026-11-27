import Foundation

/// Tab Overview (phase 22, F44, variant E1): every tab of a project at once
/// — "Needs you" on top, then each tab group as a column, the tabs without
/// a group last — filtered by what the user types, and walked with the
/// arrow keys. Titles, groups, worktrees, states and times only: nothing of
/// what the agents wrote (ADR-005).
public enum TabOverview {
    /// A tab as the overview knows it.
    public struct Entry: Hashable, Sendable, Identifiable {
        public let id: SessionID
        public let title: String
        public let group: TabGroup.ID?
        public let worktree: String
        /// Why the tab needs the user, when it does: the Attention queue's
        /// reason's urgency and since when.
        public let urgency: Int?
        public let needsSince: Date?

        public init(
            id: SessionID, title: String, group: TabGroup.ID?, worktree: String, urgency: Int? = nil,
            needsSince: Date? = nil
        ) {
            self.id = id
            self.title = title
            self.group = group
            self.worktree = worktree
            self.urgency = urgency
            self.needsSince = needsSince
        }

        public var needsYou: Bool { needsSince != nil }
    }

    /// A group's column; `group` nil is the tabs without a group.
    public struct Column: Hashable, Sendable, Identifiable {
        public let group: TabGroup?
        public let entries: [Entry]
        /// The group's tabs before the filter.
        public let total: Int

        public var id: String { group.map { $0.id.description } ?? "no-group" }
    }

    public struct Layout: Hashable, Sendable {
        /// The tabs that need the user, oldest first.
        public let needs: [Entry]
        public let columns: [Column]
        public let tabCount: Int
        public let groupCount: Int

        public var isEmpty: Bool { needs.isEmpty && columns.allSatisfy(\.entries.isEmpty) }
    }

    /// `entries` and `groups` in the strip's order. With `needsFirst`, the
    /// tabs that need the user lead each column, most urgent first; else
    /// the strip's order is kept. A group with no tab left after the filter
    /// is left out, as an empty "No group".
    public static func layout(
        entries: [Entry], groups: [TabGroup], query: String, needsFirst: Bool
    ) -> Layout {
        let names = Dictionary(groups.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let matching = entries.filter { entry in
            words.allSatisfy { word in
                entry.title.localizedStandardContains(word) || entry.worktree.localizedStandardContains(word)
                    || (entry.group.flatMap { names[$0] }?.localizedStandardContains(word) ?? false)
            }
        }
        let needs = matching.filter(\.needsYou).enumerated()
            .sorted { ($0.element.needsSince!, $0.offset) < ($1.element.needsSince!, $1.offset) }.map(\.element)
        func arranged(_ list: [Entry]) -> [Entry] {
            guard needsFirst else { return list }
            return list.enumerated().sorted { first, second in
                let (a, b) = (first.element.urgency ?? -1, second.element.urgency ?? -1)
                return a != b ? a > b : first.offset < second.offset
            }.map(\.element)
        }
        let known = Set(groups.map(\.id))
        var columns: [Column] = groups.compactMap { group in
            let listed = matching.filter { $0.group == group.id }
            guard !listed.isEmpty else { return nil }
            return Column(group: group, entries: arranged(listed), total: entries.count { $0.group == group.id })
        }
        let loose = matching.filter { $0.group.map { !known.contains($0) } ?? true }
        if !loose.isEmpty {
            columns.append(
                Column(
                    group: nil, entries: arranged(loose),
                    total: entries.count { $0.group.map { !known.contains($0) } ?? true }))
        }
        return Layout(needs: needs, columns: columns, tabCount: entries.count, groupCount: groups.count)
    }

    /// The highlighted tab: on a "Needs you" card (`column` nil) or in a column.
    public struct Spot: Hashable, Sendable {
        public let column: Int?
        public let id: SessionID

        public init(column: Int?, id: SessionID) {
            self.column = column
            self.id = id
        }
    }

    public enum Direction: Sendable {
        case up, down, left, right
    }

    /// The first tab: the oldest that needs the user, else the first row.
    public static func first(in layout: Layout, shown: [Int]) -> Spot? {
        if let need = layout.needs.first { return Spot(column: nil, id: need.id) }
        for (index, column) in layout.columns.enumerated() where shown[safe: index] ?? 0 > 0 {
            if let entry = column.entries.first { return Spot(column: index, id: entry.id) }
        }
        return nil
    }

    /// The highlighted tab once the list changed (a tab closed with ⌘⌫, a
    /// group emptied): the same tab where it is listed now, else the tab
    /// that took its place in its card row or column, else `first`. A spot
    /// left on a closed tab would let Return open it again from History.
    public static func keep(
        _ spot: Spot?, from old: Layout, in layout: Layout, shown: [Int], needsShown: Int
    ) -> Spot? {
        guard let spot else { return first(in: layout, shown: shown) }
        let cards = Array(layout.needs.prefix(needsShown))
        func rows(_ column: Int) -> [Entry] {
            Array(layout.columns[column].entries.prefix(shown[safe: column] ?? 0))
        }
        if spot.column == nil {
            if cards.contains(where: { $0.id == spot.id }) { return spot }
        } else if let column = layout.columns.indices.first(where: { rows($0).contains { $0.id == spot.id } }) {
            return Spot(column: column, id: spot.id)
        }
        // The tab left the list: its neighbour in the same place.
        if spot.column == nil {
            if let index = old.needs.firstIndex(where: { $0.id == spot.id }), !cards.isEmpty {
                return Spot(column: nil, id: cards[min(index, cards.count - 1)].id)
            }
        } else if let oldColumn = spot.column, old.columns.indices.contains(oldColumn),
            let index = old.columns[oldColumn].entries.firstIndex(where: { $0.id == spot.id }),
            let column = layout.columns.firstIndex(where: { $0.id == old.columns[oldColumn].id }),
            !rows(column).isEmpty
        {
            let list = rows(column)
            return Spot(column: column, id: list[min(index, list.count - 1)].id)
        }
        return first(in: layout, shown: shown)
    }

    /// The arrow keys over the sheet. The columns wrap `perRow` to a row;
    /// `shown` is how many rows each column shows, `needsShown` how many
    /// cards. ↑ / ↓ go along a column and on to the column above or below,
    /// or to the cards; ← / → to the neighbour card or column, at the same
    /// row or its last. A spot no longer listed starts over.
    public static func move(
        _ spot: Spot?, _ direction: Direction, in layout: Layout, shown: [Int], needsShown: Int, perRow: Int
    ) -> Spot? {
        let perRow = max(1, perRow)
        let cards = Array(layout.needs.prefix(needsShown))
        func rows(_ column: Int) -> [Entry] {
            Array(layout.columns[column].entries.prefix(shown[safe: column] ?? 0))
        }
        let filled = layout.columns.indices.filter { !rows($0).isEmpty }
        func at(_ column: Int, _ row: Int) -> Spot {
            let list = rows(column)
            return Spot(column: column, id: list[min(max(row, 0), list.count - 1)].id)
        }
        guard let spot else { return first(in: layout, shown: shown) }
        guard let column = spot.column else {
            guard let index = cards.firstIndex(where: { $0.id == spot.id }) else {
                return first(in: layout, shown: shown)
            }
            switch direction {
            case .left: return Spot(column: nil, id: cards[max(index - 1, 0)].id)
            case .right: return Spot(column: nil, id: cards[min(index + 1, cards.count - 1)].id)
            case .up: return spot
            case .down: return filled.first.map { at($0, 0) } ?? spot
            }
        }
        guard layout.columns.indices.contains(column), let row = rows(column).firstIndex(where: { $0.id == spot.id })
        else { return first(in: layout, shown: shown) }
        let gridRow = column / perRow
        switch direction {
        case .up:
            if row > 0 { return at(column, row - 1) }
            if let above = filled.last(where: { $0 / perRow < gridRow && $0 % perRow == column % perRow })
                ?? filled.last(where: { $0 / perRow < gridRow })
            {
                return at(above, rows(above).count - 1)
            }
            return cards.first.map { Spot(column: nil, id: $0.id) } ?? spot
        case .down:
            if row + 1 < rows(column).count { return at(column, row + 1) }
            if let below = filled.first(where: { $0 / perRow > gridRow && $0 % perRow == column % perRow })
                ?? filled.first(where: { $0 / perRow > gridRow })
            {
                return at(below, 0)
            }
            return spot
        case .left:
            guard let next = filled.last(where: { $0 < column }) else { return spot }
            return at(next, row)
        case .right:
            guard let next = filled.first(where: { $0 > column }) else { return spot }
            return at(next, row)
        }
    }
}

extension Array {
    fileprivate subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
