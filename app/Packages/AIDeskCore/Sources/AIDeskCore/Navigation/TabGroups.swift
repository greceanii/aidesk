import Foundation

/// A named, coloured group of a project's session tabs, as in Chrome (phase
/// 21, F29; the user's decision of 2026-11-05). Its tabs stand together in
/// the strip after its chip; collapsed, only the chip is shown.
public struct TabGroup: Hashable, Sendable, Codable, Identifiable {
    public typealias ID = EntityID<TabGroup>

    public let id: ID
    public var name: String
    public var color: TabGroupColor
    public var isCollapsed: Bool

    public init(id: ID = ID(UUID()), name: String, color: TabGroupColor, isCollapsed: Bool = false) {
        self.id = id
        self.name = name
        self.color = color
        self.isCollapsed = isCollapsed
    }

    /// The longest name kept; a longer one is cut.
    public static let nameLimit = 40

    /// A typed name as it is kept: the ends trimmed, line breaks and other
    /// control characters dropped, at most `nameLimit` characters. Empty is
    /// allowed (Chrome's unnamed group: the chip shows only its colour).
    public static func cleaned(_ name: String) -> String {
        let visible = name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        let text = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespaces)
        return String(text.prefix(nameLimit))
    }
}

/// The nine colours of a group: the eight marks and the neutral grey
/// (`DESIGN-SYSTEM.md`), in the order the group's panel offers them.
public enum TabGroupColor: String, Sendable, Codable, CaseIterable {
    case grey, blue, red, yellow, green, pink, purple, teal, orange

    /// The colour a new group gets: the first one no group of the project
    /// has, or after all nine are used, the one after the newest group's.
    public static func next(after used: [TabGroupColor]) -> TabGroupColor {
        if let free = allCases.first(where: { !used.contains($0) }) { return free }
        guard let last = used.last, let index = allCases.firstIndex(of: last) else { return .grey }
        return allCases[(index + 1) % allCases.count]
    }
}

/// One project's groups and which tab belongs to which. The tabs' order is
/// the project's tab order (`SavedTabOrder`, phase 16); this keeps a group's
/// tabs next to each other in it (`normalized`).
public struct TabGrouping: Hashable, Sendable {
    public private(set) var groups: [TabGroup.ID: TabGroup]
    public private(set) var membership: [SessionID: TabGroup.ID]

    public init(groups: [TabGroup] = [], membership: [SessionID: TabGroup.ID] = [:]) {
        let byID = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.groups = byID
        self.membership = membership.filter { byID[$0.value] != nil }
    }

    public var isEmpty: Bool { groups.isEmpty }

    public func group(of session: SessionID) -> TabGroup? {
        membership[session].flatMap { groups[$0] }
    }

    /// The group's tabs in the order given.
    public func members(of group: TabGroup.ID, in order: [SessionID]) -> [SessionID] {
        order.filter { membership[$0] == group }
    }

    // MARK: The strip

    /// One thing the tab strip shows.
    public enum StripItem: Hashable, Sendable {
        /// A group's chip; `members` are its tabs in order, shown after it unless collapsed.
        case chip(TabGroup, members: [SessionID])
        /// A tab, with the group it belongs to.
        case tab(SessionID, group: TabGroup.ID?)
    }

    /// The strip for the project's tabs in `order`: each group's chip before
    /// its first tab, its tabs after it unless it is collapsed. The order is
    /// normalized first, so a group's tabs are never apart.
    public func strip(_ order: [SessionID]) -> [StripItem] {
        var items: [StripItem] = []
        var shown: Set<TabGroup.ID> = []
        for session in normalized(order) {
            guard let id = membership[session], let group = groups[id] else {
                items.append(.tab(session, group: nil))
                continue
            }
            if shown.insert(id).inserted {
                items.append(.chip(group, members: members(of: id, in: order)))
            }
            if !group.isCollapsed { items.append(.tab(session, group: id)) }
        }
        return items
    }

    /// The tabs the strip shows, in order: not those behind a collapsed chip.
    public func shownTabs(_ order: [SessionID]) -> [SessionID] {
        strip(order).compactMap { item in
            if case .tab(let session, _) = item { return session }
            return nil
        }
    }

    /// The order with each group's tabs gathered where its first tab is, in
    /// their own order; ungrouped tabs keep their places around them.
    public func normalized(_ order: [SessionID]) -> [SessionID] {
        var result: [SessionID] = []
        var placed: Set<TabGroup.ID> = []
        for session in order {
            guard let id = membership[session] else {
                result.append(session)
                continue
            }
            if placed.insert(id).inserted { result += members(of: id, in: order) }
        }
        return result
    }

    // MARK: Changes. Each returns the tab order to keep.

    /// A new group holding `sessions`, named and coloured for the project;
    /// its tabs gather where the first of them is.
    public mutating func newGroup(
        with sessions: [SessionID], name: String = "", in order: [SessionID], id: TabGroup.ID = TabGroup.ID(UUID())
    ) -> (group: TabGroup.ID, order: [SessionID]) {
        let used = order.compactMap { membership[$0] }.reduce(into: [TabGroup.ID]()) { list, id in
            if !list.contains(id) { list.append(id) }
        }.compactMap { groups[$0]?.color }
        let group = TabGroup(id: id, name: TabGroup.cleaned(name), color: TabGroupColor.next(after: used))
        groups[id] = group
        let old = sessions.compactMap { membership[$0] }
        for session in sessions { membership[session] = id }
        dropEmpty(old, open: order)
        return (id, normalized(order))
    }

    /// Adds a tab to a group, at the group's end.
    public mutating func add(_ session: SessionID, to group: TabGroup.ID, in order: [SessionID]) -> [SessionID] {
        guard groups[group] != nil, membership[session] != group else { return normalized(order) }
        let old = membership[session]
        let last = members(of: group, in: order).last
        membership[session] = group
        dropEmpty([old].compactMap { $0 }, open: order)
        var result = order.filter { $0 != session }
        if let last, let index = result.firstIndex(of: last) {
            result.insert(session, at: index + 1)
        } else {
            result.append(session)
        }
        return normalized(result)
    }

    /// Takes a tab out of its group: it stands right after the group. A
    /// group left with no tab is gone (as in Chrome).
    public mutating func remove(_ session: SessionID, in order: [SessionID]) -> [SessionID] {
        guard let group = membership[session] else { return normalized(order) }
        let block = members(of: group, in: normalized(order))
        membership[session] = nil
        dropEmpty([group], open: order)
        var result = normalized(order).filter { $0 != session }
        if let last = block.last(where: { $0 != session }), let index = result.firstIndex(of: last) {
            result.insert(session, at: index + 1)
        } else if let first = block.first, first != session, let index = result.firstIndex(of: first) {
            result.insert(session, at: index + 1)
        } else {
            return normalized(order)
        }
        return normalized(result)
    }

    /// Ungroup: every tab stays where it is, the group is gone.
    public mutating func ungroup(_ group: TabGroup.ID) {
        membership = membership.filter { $0.value != group }
        groups[group] = nil
    }

    public mutating func rename(_ group: TabGroup.ID, to name: String) {
        groups[group]?.name = TabGroup.cleaned(name)
    }

    public mutating func recolor(_ group: TabGroup.ID, to color: TabGroupColor) {
        groups[group]?.color = color
    }

    public mutating func setCollapsed(_ group: TabGroup.ID, _ collapsed: Bool) {
        groups[group]?.isCollapsed = collapsed
    }

    /// A tab is about to be shown: its group, if collapsed, opens (a shown
    /// tab is never inside a collapsed group). True when something changed.
    @discardableResult
    public mutating func reveal(_ session: SessionID) -> Bool {
        guard let id = membership[session], groups[id]?.isCollapsed == true else { return false }
        groups[id]?.isCollapsed = false
        return true
    }

    /// A tab dropped in front of `target` (nil: the end). It joins the group
    /// it lands inside (both neighbours in that group); it stays in its own
    /// group when it lands at that group's edge; elsewhere it leaves it.
    public mutating func drop(_ session: SessionID, before target: SessionID?, in order: [SessionID]) -> [SessionID] {
        let moved = Reorder.moved(normalized(order), moving: session, before: target)
        guard let index = moved.firstIndex(of: session) else { return normalized(order) }
        let before = index > 0 ? membership[moved[index - 1]] : nil
        let after = index + 1 < moved.count ? membership[moved[index + 1]] : nil
        let own = membership[session]
        let landed: TabGroup.ID?
        if let before, before == after {
            landed = before
        } else if let own, own == before || own == after {
            landed = own
        } else {
            landed = nil
        }
        if landed != own {
            membership[session] = landed
            dropEmpty([own].compactMap { $0 }, open: order)
        }
        return normalized(moved)
    }

    /// Forgets the tabs that no longer exist (deleted sessions), and the
    /// groups left without a tab.
    public mutating func keep(only sessions: Set<SessionID>) {
        let gone = membership.keys.filter { !sessions.contains($0) }
        let groupsTouched = gone.compactMap { membership[$0] }
        for session in gone { membership[session] = nil }
        dropEmpty(groupsTouched)
    }

    /// The candidates left without a tab are gone. With `open` (the tabs
    /// in the strip), a group whose last open tab the user took out is gone
    /// too, and its closed tabs leave it: no chip could show it. Without,
    /// closed tabs keep their group, to come back into it.
    private mutating func dropEmpty(_ candidates: [TabGroup.ID], open order: [SessionID]? = nil) {
        for id in Set(candidates) {
            let members = order ?? Array(membership.keys)
            guard !members.contains(where: { membership[$0] == id }) else { continue }
            groups[id] = nil
            membership = membership.filter { $0.value != id }
        }
    }
}

extension TabGrouping {
    /// One project's groups as saved.
    public init(saved: [SavedTabGroup]) {
        var membership: [SessionID: TabGroup.ID] = [:]
        for entry in saved {
            for session in entry.sessions where membership[session] == nil { membership[session] = entry.group.id }
        }
        self.init(groups: saved.map(\.group), membership: membership)
    }

    /// The project's groups to save, in the order their tabs come.
    public func saved(project: ProjectID, order: [SessionID]) -> [SavedTabGroup] {
        var seen: Set<TabGroup.ID> = []
        var result: [SavedTabGroup] = []
        for session in normalized(order) {
            guard let id = membership[session], let group = groups[id], seen.insert(id).inserted else { continue }
            result.append(SavedTabGroup(project: project, group: group, sessions: members(of: id, in: order)))
        }
        // A group whose tabs the order does not know yet (just made) is kept too.
        for (id, group) in groups.sorted(by: { $0.key.description < $1.key.description }) where !seen.contains(id) {
            let sessions = membership.filter { $0.value == id }.map(\.key).sorted { $0.description < $1.description }
            if !sessions.isEmpty { result.append(SavedTabGroup(project: project, group: group, sessions: sessions)) }
        }
        return result
    }
}
