import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

/// The order the user sets by hand (phase 16, F9, F17).
struct ReorderTests {
    private let ids = SequentialIDSource()
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func project(_ name: String, group: String? = nil, pinned: Bool = false, order: Int = 0) -> Project {
        Project(
            id: ids.makeID(), name: name, rootPath: "/p/\(name)", group: group, isFavorite: pinned, sortOrder: order,
            createdAt: date)
    }

    private func names(_ projects: [Project], in title: String) -> [String] {
        ProjectSection.sections(of: projects).first { $0.title == title }?.projects.map(\.name) ?? []
    }

    @Test func movedPutsARowInFrontOfTheTargetOrAtTheEnd() {
        #expect(Reorder.moved([1, 2, 3, 4], moving: 4, before: 2) == [1, 4, 2, 3])
        #expect(Reorder.moved([1, 2, 3, 4], moving: 1, before: nil) == [2, 3, 4, 1])
        #expect(Reorder.moved([1, 2, 3, 4], moving: 2, before: 3) == [1, 2, 3, 4])
        #expect(Reorder.moved([1, 2, 3], moving: 2, before: 2) == [1, 2, 3])
        #expect(Reorder.moved([1, 2], moving: 9, before: 1) == [1, 2])
    }

    @Test func arrangedKeepsTheOrderAndPutsNewOnesLast() {
        #expect(Reorder.arranged([1, 2, 3, 4, 5], by: { $0 }, order: [4, 2, 9]) == [4, 2, 1, 3, 5])
        #expect(Reorder.arranged([1, 2], by: { $0 }, order: []) == [1, 2])
    }

    @Test func theTargetIsTheRowWhoseMiddleIsPastThePointer() {
        let spans: [Int: ClosedRange<Double>] = [1: 0...10, 2: 10...20, 3: 20...30]
        #expect(Reorder.target(at: 4, rows: [1, 2, 3], spans: spans, moving: 3) == 1)
        #expect(Reorder.target(at: 6, rows: [1, 2, 3], spans: spans, moving: 3) == 2)
        #expect(Reorder.target(at: 29, rows: [1, 2, 3], spans: spans, moving: 9) == nil)
        // The moved row is no target of its own.
        #expect(Reorder.target(at: 14, rows: [1, 2, 3], spans: spans, moving: 2) == 3)
        // Rows scrolled out: below the last on screen the list goes on.
        #expect(Reorder.target(at: 29, rows: [1, 2, 3, 4], spans: spans, moving: 9) == 4)
        #expect(Reorder.target(at: 5, rows: [0, 1, 2], spans: [1: 10...20, 2: 20...30], moving: 9) == 1)
    }

    @Test func aProjectMovesWithinItsSectionOnly() {
        let pinnedA = project("pinned A", pinned: true, order: 0)
        let plainA = project("plain A", order: 1)
        let groupA = project("group A", group: "Clients", order: 2)
        let plainB = project("plain B", order: 3)
        let pinnedB = project("pinned B", pinned: true, order: 4)
        let groupB = project("group B", group: "Clients", order: 5)
        let plainC = project("plain C", order: 6)
        let all = [pinnedA, plainA, groupA, plainB, pinnedB, groupB, plainC]

        let moved = Project.moved(plainC.id, before: plainA.id, in: all)
        #expect(names(moved, in: "Projects") == ["plain C", "plain A", "plain B"])
        #expect(names(moved, in: "Pinned") == ["pinned A", "pinned B"])
        #expect(names(moved, in: "Clients") == ["group A", "group B"])
        #expect(moved.map(\.sortOrder) == Array(0..<7))

        let toEnd = Project.moved(pinnedA.id, before: nil, in: all)
        #expect(names(toEnd, in: "Pinned") == ["pinned B", "pinned A"])
        // A target in another section: nothing moves.
        let refused = Project.moved(plainA.id, before: groupA.id, in: all)
        #expect(names(refused, in: "Projects") == ["plain A", "plain B", "plain C"])
    }

    /// Projects saved with the same `sortOrder` get places of their own.
    @Test func equalOrdersAreNumberedOnTheFirstMove() {
        let all = ["a", "b", "c"].map { project($0, order: 0) }
        let moved = Project.moved(all[2].id, before: all[1].id, in: all)
        #expect(Project.inListOrder(moved).map(\.name) == ["a", "c", "b"])
    }

    @Test func aStepIsOneRowAmongTheShownOnes() {
        let a = project("a", order: 0)
        let b = project("b", order: 1)
        let c = project("c", order: 2)
        let d = project("d", order: 3)
        let sections = ProjectSection.sections(of: [a, b, c, d])
        #expect(ProjectSection.step(of: a.id, up: true, in: sections) == nil)
        #expect(ProjectSection.step(of: d.id, up: false, in: sections) == nil)
        #expect(ProjectSection.step(of: c.id, up: true, in: sections) == ReorderStep(before: b.id))
        #expect(ProjectSection.step(of: c.id, up: false, in: sections) == ReorderStep(before: nil))
        #expect(ProjectSection.step(of: a.id, up: false, in: sections) == ReorderStep(before: c.id))
        // A hidden row is stepped over and has no step of its own.
        #expect(ProjectSection.step(of: c.id, up: true, in: sections, hidden: [b.id]) == ReorderStep(before: a.id))
        #expect(ProjectSection.step(of: a.id, up: false, in: sections, hidden: [b.id]) == ReorderStep(before: d.id))
        #expect(ProjectSection.step(of: b.id, up: true, in: sections, hidden: [b.id]) == nil)
    }
}
