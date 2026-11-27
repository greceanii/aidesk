import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// "In Work", the day's projects (phase 22, F43): added and removed by the
/// star or the menu, in its own order, kept with its tab across a restart;
/// Hide Until… and Pinned behave as in Projects.
@MainActor
@Suite(.serialized)
final class InWorkAppTests {
    private let root: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "in-work")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func launch() throws -> AppModel {
        AppModel(store: try SQLiteSessionStore(url: root.appending(path: "metadata.sqlite")))
    }

    private func lineIDs(_ model: AppModel, showsHidden: Bool = false) -> [String] {
        SidebarLine.lines(
            sections: model.projects.shownSections, hidden: model.sidebarVisibility.hiddenProjects,
            showsHidden: showsHidden, isExpanded: { _ in true }
        ).map(\.id)
    }

    @Test func theListAndItsTabAreKeptAcrossARestart() async throws {
        let first = try launch()
        await first.loadProjects()
        let ids = ["lumen", "harbor", "orbit", "sandbox"].map {
            first.addProject(directory: root.appending(path: $0).path).id
        }
        let (lumen, harbor, orbit, sandbox) = (ids[0], ids[1], ids[2], ids[3])
        first.projects.setPinned(lumen, true)
        first.projects.setGroup(harbor, "Clients")
        // The star and the menu add at the end; a second add changes nothing.
        first.projects.setInWork(harbor, true)
        first.projects.setInWork(lumen, true)
        first.projects.setInWork(orbit, true)
        first.projects.setInWork(orbit, true)
        #expect(first.projects.inWork == [harbor, lumen, orbit])
        // Projects lists them as before.
        #expect(first.projects.shownSections.map(\.title) == ["Pinned", "Clients", "Projects"])

        first.projects.showInWork(true)
        #expect(first.projects.shownSections.map(\.title) == ["In Work"])
        // One flat list, no header; the pinned project too.
        #expect(lineIDs(first) == [harbor, lumen, orbit].map { "project|\($0)" })
        // Dragged and moved by the keyboard within In Work, Projects untouched.
        let projectsOrder = first.projects.sidebarOrder
        first.projects.move(orbit, to: .inWork, before: harbor)
        #expect(first.projects.inWork == [orbit, harbor, lumen])
        first.moveProject(orbit, up: false)
        #expect(first.projects.inWork == [harbor, orbit, lumen])
        #expect(first.projectStep(of: harbor, up: true) == nil)
        #expect(first.projects.sidebarOrder == projectsOrder)
        // Previous / Next Project walk the tab shown.
        first.selectProject(orbit)
        first.selectNeighbourProject(forward: true)
        #expect(first.selectedProjectID == lumen)

        // Hide Until…: the row goes under Hidden in this tab too.
        first.hide(lumen, until: Date().addingTimeInterval(3600))
        #expect(lineIDs(first) == ["project|\(harbor)", "project|\(orbit)", "hidden"])
        first.setHidden(lumen, false)
        // Removing from the list keeps the project; removing the project empties its place.
        first.projects.setInWork(orbit, false)
        _ = first.removeProject(sandbox)
        #expect(first.projects.inWork == [harbor, lumen])
        #expect(first.projects.project(orbit) != nil)
        first.projects.setInWork(sandbox, true)
        #expect(first.projects.inWork == [harbor, lumen])
        await first.projects.flush()
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        #expect(second.projects.showsInWork)
        #expect(second.projects.inWork == [harbor, lumen])
        second.projects.showInWork(false)
        _ = second.removeProject(harbor)
        await second.projects.flush()
        await second.persistence.flush()

        let third = try launch()
        await third.loadProjects()
        #expect(!third.projects.showsInWork)
        #expect(third.projects.inWork == [lumen])
    }

    @Test func anEmptyInWorkHasNoLines() {
        let model = AppModel()
        _ = model.addProject(directory: "/private/tmp/aidesk-in-work/lumen")
        model.projects.showInWork(true)
        #expect(model.projects.inWorkSection.projects.isEmpty)
        #expect(lineIDs(model).isEmpty)
        // New Group… while In Work is shown: its field is in Projects.
        model.newProjectGroup()
        #expect(!model.projects.showsInWork)
        model.cancelNamingProjectGroup()
        model.projects.showInWork(true)
        // Previous / Next Project in an empty In Work walk Projects.
        #expect(model.projects.shownOrder == model.projects.sidebarOrder)
    }
}
