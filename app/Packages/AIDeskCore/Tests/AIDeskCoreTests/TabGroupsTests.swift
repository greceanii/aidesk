import AIDeskCore
import Foundation
import Testing

/// Tab groups as in Chrome (phase 21, F29).
struct TabGroupsTests {
    private let a = Self.session(1), b = Self.session(2), c = Self.session(3), d = Self.session(4), e = Self.session(5)
    private let project = ProjectID(UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!)

    private static func session(_ number: Int) -> SessionID {
        SessionID(UUID(uuidString: String(format: "00000000-0000-0000-0000-%012X", number))!)
    }

    private static func groupID(_ number: Int) -> TabGroup.ID {
        TabGroup.ID(UUID(uuidString: String(format: "00000000-0000-0000-0001-%012X", number))!)
    }

    @Test func aNameIsTrimmedCleanedAndCut() {
        #expect(TabGroup.cleaned("  API\n tests\t ") == "API tests")
        #expect(TabGroup.cleaned("") == "")
        #expect(TabGroup.cleaned(String(repeating: "x", count: 60)).count == TabGroup.nameLimit)
    }

    @Test func aNewGroupTakesTheFirstFreeColourThenTheOneAfterTheNewest() {
        #expect(TabGroupColor.next(after: []) == .grey)
        #expect(TabGroupColor.next(after: [.grey, .red]) == .blue)
        #expect(TabGroupColor.next(after: TabGroupColor.allCases) == .grey)
        #expect(TabGroupColor.next(after: TabGroupColor.allCases + [.green]) == .pink)
    }

    @Test func aNewGroupGathersItsTabsWhereTheFirstIs() {
        var grouping = TabGrouping()
        let made = grouping.newGroup(with: [b, d], name: " API ", in: [a, b, c, d], id: Self.groupID(1))
        #expect(made.order == [a, b, d, c])
        #expect(grouping.group(of: d)?.name == "API")
        #expect(grouping.group(of: d)?.color == .grey)
        let second = grouping.newGroup(with: [c], in: made.order, id: Self.groupID(2))
        #expect(grouping.group(of: c)?.color == .blue)
        #expect(second.order == [a, b, d, c])
    }

    @Test func theStripShowsAChipBeforeItsTabsAndHidesThemWhenCollapsed() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        let order = grouping.newGroup(with: [b, c], in: [a, b, c, d], id: id).order
        let group = grouping.groups[id]!
        #expect(
            grouping.strip(order) == [
                .tab(a, group: nil), .chip(group, members: [b, c]), .tab(b, group: id), .tab(c, group: id),
                .tab(d, group: nil),
            ])
        grouping.setCollapsed(id, true)
        let collapsed = grouping.groups[id]!
        #expect(
            grouping.strip(order) == [.tab(a, group: nil), .chip(collapsed, members: [b, c]), .tab(d, group: nil)])
        // A tab about to be shown opens its group.
        let opened = grouping.reveal(c)
        #expect(opened)
        #expect(grouping.groups[id]?.isCollapsed == false)
        let ungrouped = grouping.reveal(a)
        #expect(!ungrouped)
    }

    /// Ctrl+Tab and Cmd+1…9 go through the tabs the strip shows.
    @Test func theShownTabsLeaveOutACollapsedGroup() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        let order = grouping.newGroup(with: [b, c], in: [a, b, c, d], id: id).order
        #expect(grouping.shownTabs(order) == [a, b, c, d])
        grouping.setCollapsed(id, true)
        #expect(grouping.shownTabs(order) == [a, d])
    }

    /// Its closed tabs do not keep a group whose last open tab the user
    /// took out: no chip could show it. Closing a tab keeps its group.
    @Test func aGroupLeftWithOnlyClosedTabsIsGone() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        // b is in the group but closed: the open tabs are a, c.
        _ = grouping.newGroup(with: [a, b], in: [a, b, c], id: id)
        _ = grouping.remove(a, in: [a, c])
        #expect(grouping.groups[id] == nil)
        #expect(grouping.group(of: b) == nil)
        #expect(grouping.isEmpty)

        var moved = TabGrouping()
        _ = moved.newGroup(with: [a, b], in: [a, b, c], id: id)
        let other = moved.newGroup(with: [c], in: [a, c], id: Self.groupID(2))
        _ = moved.add(a, to: Self.groupID(2), in: other.order)
        #expect(moved.groups[id] == nil)

        var dragged = TabGrouping()
        _ = dragged.newGroup(with: [a, b], in: [a, b, c], id: id)
        _ = dragged.drop(a, before: nil, in: [a, c])
        #expect(dragged.groups[id] == nil)

        // A deleted session alone: the closed tab keeps the group.
        var kept = TabGrouping()
        _ = kept.newGroup(with: [a, b], in: [a, b, c], id: id)
        kept.keep(only: [b, c])
        #expect(kept.group(of: b)?.id == id)
    }

    @Test func aGroupsTabsAreNeverApart() {
        var grouping = TabGrouping()
        _ = grouping.newGroup(with: [a, c], in: [a, b, c], id: Self.groupID(1))
        #expect(grouping.normalized([a, b, c]) == [a, c, b])
        #expect(grouping.normalized([b, c, a]) == [b, c, a])
    }

    @Test func addPutsTheTabAtTheGroupsEnd() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        let order = grouping.newGroup(with: [a, b], in: [a, b, c, d, e], id: id).order
        let added = grouping.add(e, to: id, in: order)
        #expect(added == [a, b, e, c, d])
        #expect(grouping.group(of: e)?.id == id)
    }

    @Test func aTabMovedToAnotherGroupLeavesAnEmptyOneBehindGone() {
        var grouping = TabGrouping()
        let first = Self.groupID(1)
        let second = Self.groupID(2)
        var order = grouping.newGroup(with: [a], in: [a, b, c], id: first).order
        order = grouping.newGroup(with: [c], in: order, id: second).order
        order = grouping.add(a, to: second, in: order)
        #expect(order == [b, c, a])
        #expect(grouping.groups[first] == nil)
    }

    @Test func removeStandsTheTabRightAfterTheGroup() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        let order = grouping.newGroup(with: [a, b, c], in: [a, b, c, d], id: id).order
        let removed = grouping.remove(a, in: order)
        #expect(removed == [b, c, a, d])
        #expect(grouping.group(of: a) == nil)
        var single = TabGrouping()
        let alone = single.newGroup(with: [b], in: [a, b, c], id: id).order
        let removedAlone = single.remove(b, in: alone)
        #expect(removedAlone == [a, b, c])
        #expect(single.isEmpty)
    }

    @Test func ungroupKeepsEveryTabWhereItIs() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        let order = grouping.newGroup(with: [b, c], in: [a, b, c, d], id: id).order
        grouping.ungroup(id)
        #expect(grouping.isEmpty)
        #expect(grouping.normalized(order) == [a, b, c, d])
    }

    @Test func renameAndRecolor() {
        var grouping = TabGrouping()
        let id = Self.groupID(1)
        _ = grouping.newGroup(with: [a], in: [a], id: id)
        grouping.rename(id, to: "\tDocs\n")
        grouping.recolor(id, to: .purple)
        #expect(grouping.groups[id]?.name == "Docs")
        #expect(grouping.groups[id]?.color == .purple)
    }

    /// A drop inside a group joins it, at its edge keeps it, elsewhere leaves it.
    @Test func aDroppedTabJoinsOrLeavesByWhereItLands() {
        let id = Self.groupID(1)
        func grouped() -> (TabGrouping, [SessionID]) {
            var grouping = TabGrouping()
            let order = grouping.newGroup(with: [b, c], in: [a, b, c, d], id: id).order
            return (grouping, order)
        }
        var (grouping, order) = grouped()
        let joined = grouping.drop(d, before: c, in: order)
        #expect(joined == [a, b, d, c])
        #expect(grouping.group(of: d)?.id == id)

        (grouping, order) = grouped()
        let atEdge = grouping.drop(c, before: d, in: order)
        #expect(atEdge == [a, b, c, d])
        #expect(grouping.group(of: c)?.id == id)

        (grouping, order) = grouped()
        let outFront = grouping.drop(b, before: a, in: order)
        #expect(outFront == [b, a, c, d])
        #expect(grouping.group(of: b) == nil)

        (grouping, order) = grouped()
        let atEnd = grouping.drop(c, before: nil, in: order)
        #expect(atEnd == [a, b, d, c])
        #expect(grouping.group(of: c) == nil)

        (grouping, order) = grouped()
        let joinedFromOutside = grouping.drop(a, before: c, in: order)
        #expect(joinedFromOutside == [b, a, c, d])
        #expect(grouping.group(of: a)?.id == id)

        // The last tab dragged out takes the group with it.
        var single = TabGrouping()
        let alone = single.newGroup(with: [b], in: [a, b, c], id: id).order
        let draggedOut = single.drop(b, before: nil, in: alone)
        #expect(draggedOut == [a, c, b])
        #expect(single.isEmpty)
    }

    @Test func aDeletedSessionLeavesItsGroupAndAnEmptyGroupGoes() {
        var grouping = TabGrouping()
        let first = Self.groupID(1)
        let second = Self.groupID(2)
        var order = grouping.newGroup(with: [a, b], in: [a, b, c], id: first).order
        order = grouping.newGroup(with: [c], in: order, id: second).order
        grouping.keep(only: [a, b])
        #expect(grouping.groups[second] == nil)
        grouping.keep(only: [a])
        #expect(grouping.members(of: first, in: order) == [a])
    }

    @Test func theSavedFormComesBackTheSame() throws {
        var grouping = TabGrouping()
        let first = Self.groupID(1)
        let second = Self.groupID(2)
        var order = grouping.newGroup(with: [c, d], name: "Docs", in: [a, b, c, d, e], id: first).order
        order = grouping.newGroup(with: [a], name: "API", in: order, id: second).order
        grouping.setCollapsed(first, true)
        let saved = grouping.saved(project: project, order: order)
        #expect(saved.map(\.group.name) == ["API", "Docs"])
        #expect(saved.map(\.sessions) == [[a], [c, d]])
        let data = try JSONEncoder().encode(saved)
        let decoded = try JSONDecoder().decode([SavedTabGroup].self, from: data)
        #expect(TabGrouping(saved: decoded) == grouping)
    }
}
