import AIDeskCore
import Foundation
import Testing

/// Tab Overview (phase 22, F44, E1): what the sheet lists and how the arrows walk it.
struct TabOverviewTests {
    private let api = TabGroup(name: "API", color: .blue)
    private let docs = TabGroup(name: "Docs", color: .green)
    private let qa = TabGroup(name: "QA", color: .orange)

    private func entry(
        _ title: String, _ group: TabGroup?, worktree: String = "main", urgency: Int? = nil, since: Double? = nil
    ) -> TabOverview.Entry {
        TabOverview.Entry(
            id: SessionID(UUID()), title: title, group: group?.id, worktree: worktree, urgency: urgency,
            needsSince: since.map { Date(timeIntervalSince1970: $0) })
    }

    private var entries: [TabOverview.Entry] {
        [
            entry("Checkout totals", api), entry("Coupon rounding", api, urgency: 2, since: 30),
            entry("API server", api), entry("Release notes", docs, worktree: "docs-v2", urgency: 4, since: 20),
            entry("Changelog", docs), entry("Flaky tests", qa, urgency: 4, since: 10), entry("Scratch", nil),
        ]
    }

    @Test func needsYouIsOldestFirstAndColumnsLeadWithThem() {
        let layout = TabOverview.layout(entries: entries, groups: [api, docs, qa], query: "", needsFirst: true)
        #expect(layout.needs.map(\.title) == ["Flaky tests", "Release notes", "Coupon rounding"])
        #expect(layout.columns.map { $0.group?.name ?? "No group" } == ["API", "Docs", "QA", "No group"])
        #expect(layout.columns[0].entries.map(\.title) == ["Coupon rounding", "Checkout totals", "API server"])
        #expect(layout.tabCount == 7 && layout.groupCount == 3)
        // Off: the strip's order.
        let kept = TabOverview.layout(entries: entries, groups: [api, docs, qa], query: "", needsFirst: false)
        #expect(kept.columns[0].entries.map(\.title) == ["Checkout totals", "Coupon rounding", "API server"])
    }

    @Test func typingFiltersTitlesGroupsAndWorktrees() {
        let byGroup = TabOverview.layout(entries: entries, groups: [api, docs, qa], query: "docs", needsFirst: true)
        #expect(byGroup.columns.map { $0.group?.name } == ["Docs"])
        #expect(byGroup.columns[0].total == 2)
        let byWorktree = TabOverview.layout(entries: entries, groups: [api, docs, qa], query: "v2", needsFirst: true)
        #expect(byWorktree.needs.map(\.title) == ["Release notes"])
        let none = TabOverview.layout(entries: entries, groups: [api, docs, qa], query: "nothing", needsFirst: true)
        #expect(none.isEmpty)
    }

    @Test func theArrowsWalkCardsAndColumns() throws {
        let layout = TabOverview.layout(entries: entries, groups: [api, docs, qa], query: "", needsFirst: true)
        let shown = layout.columns.map { min($0.entries.count, 5) }
        func move(_ spot: TabOverview.Spot?, _ direction: TabOverview.Direction) -> TabOverview.Spot? {
            TabOverview.move(spot, direction, in: layout, shown: shown, needsShown: 5, perRow: 2)
        }
        func title(_ spot: TabOverview.Spot?) -> String? {
            (layout.needs + layout.columns.flatMap(\.entries)).first { $0.id == spot?.id }?.title
        }
        // The oldest waiting agent first: ⇧⌘\ then ↩ answers it.
        let start = TabOverview.first(in: layout, shown: shown)
        #expect(start?.column == nil && title(start) == "Flaky tests")
        #expect(title(move(start, .right)) == "Release notes")
        #expect(move(start, .left) == start)
        let api = move(start, .down)
        #expect(api?.column == 0 && title(api) == "Coupon rounding")
        #expect(move(api, .up)?.column == nil)
        // → to Docs at the same row; ↓ past a column's end to the column below (QA, two to a row).
        let second = move(api, .down)
        #expect(title(move(second, .right)) == "Changelog")
        let last = move(second, .down)
        #expect(title(last) == "API server")
        #expect(title(move(last, .down)) == "Flaky tests")
        #expect(move(last, .down)?.column == 2)
        // ↑ from the top of QA goes back to the end of API.
        #expect(title(move(TabOverview.Spot(column: 2, id: layout.columns[2].entries[0].id), .up)) == "API server")
        // A spot no longer listed starts over.
        #expect(move(TabOverview.Spot(column: 1, id: SessionID(UUID())), .down) == start)
    }

    @Test func aClosedTabHandsTheSpotToItsNeighbour() throws {
        let all = entries
        func layout(_ list: [TabOverview.Entry]) -> TabOverview.Layout {
            TabOverview.layout(entries: list, groups: [api, docs, qa], query: "", needsFirst: false)
        }
        let before = layout(all)
        func keep(_ spot: TabOverview.Spot, after closing: String) -> TabOverview.Spot? {
            let after = layout(all.filter { $0.title != closing })
            return TabOverview.keep(
                spot, from: before, in: after, shown: after.columns.map { min($0.entries.count, 5) }, needsShown: 5)
        }
        func id(_ title: String) throws -> SessionID { try #require(all.first { $0.title == title }).id }
        // ⌘⌫ on "Coupon rounding" in API: the row below takes the spot.
        let coupon = TabOverview.Spot(column: 0, id: try id("Coupon rounding"))
        #expect(keep(coupon, after: "Coupon rounding") == TabOverview.Spot(column: 0, id: try id("API server")))
        // The last row of a column: the row above.
        let server = TabOverview.Spot(column: 0, id: try id("API server"))
        #expect(keep(server, after: "API server") == TabOverview.Spot(column: 0, id: try id("Coupon rounding")))
        // A card: the next card.
        let flaky = TabOverview.Spot(column: nil, id: try id("Flaky tests"))
        #expect(keep(flaky, after: "Flaky tests") == TabOverview.Spot(column: nil, id: try id("Release notes")))
        // Another tab closed: the spot stays, and follows its column when one before it empties.
        #expect(keep(coupon, after: "Scratch") == coupon)
        let scratch = TabOverview.Spot(column: 3, id: try id("Scratch"))
        let qaLess = layout(all.filter { $0.title != "Flaky tests" })
        #expect(
            TabOverview.keep(
                scratch, from: before, in: qaLess, shown: qaLess.columns.map { min($0.entries.count, 5) },
                needsShown: 5) == TabOverview.Spot(column: 2, id: try id("Scratch")))
        // The column's only tab: back to the first spot, never the closed tab.
        let scratchGone = keep(scratch, after: "Scratch")
        #expect(scratchGone != nil && scratchGone?.id != scratch.id)
    }
}
