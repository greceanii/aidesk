import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// Tab Overview (phase 22, F44, E1) on the app's tabs, groups and Attention queue.
@MainActor
struct TabOverviewAppTests {
    @Test func theSheetListsTheProjectsTabsByGroupWithTheWaitingFirst() throws {
        let model = AppModel()
        #expect(!model.shell.isTabOverviewShown)
        model.toggleTabOverview()
        #expect(!model.shell.isTabOverviewShown, "no project, no overview")
        let project = model.addProject(directory: "/private/tmp/aidesk-overview/lumen").id
        let tabs = try ["Checkout", "Coupons", "Docs", "Release notes", "Scratch"].map {
            try #require(model.addRecord(title: $0, provider: .claude, in: project, visibility: .visible))
        }
        let api = model.addTabToNewGroup(tabs[0])
        model.addTab(tabs[1], to: api)
        model.renameTabGroup(api, in: project, to: "API")
        let docs = model.addTabToNewGroup(tabs[2])
        model.addTab(tabs[3], to: docs)
        model.renameTabGroup(docs, in: project, to: "Docs")
        model.shell.editingTabGroup = nil
        model.activate(tabs[4])
        // A wait for input does not survive a restore (its agent is gone): a failed turn does.
        model.restoreAttention([
            SavedAttention(
                session: tabs[3].id, reason: .agentError, since: Date(timeIntervalSince1970: 20), marked: false),
            SavedAttention(
                session: tabs[1].id, reason: .taskCompleted, since: Date(timeIntervalSince1970: 10), marked: false),
        ])

        model.toggleTabOverview()
        #expect(model.shell.isTabOverviewShown)
        let layout = model.tabOverview(of: project, query: "")
        #expect(layout.tabCount == 5 && layout.groupCount == 2)
        #expect(layout.needs.map(\.title) == ["Coupons", "Release notes"])
        #expect(layout.columns.map { $0.group?.name ?? "No group" } == ["API", "Docs", "No group"])
        #expect(layout.columns[1].entries.map(\.title) == ["Release notes", "Docs"])
        model.shell.overviewNeedsFirst = false
        #expect(model.tabOverview(of: project, query: "").columns[1].entries.map(\.title) == ["Docs", "Release notes"])
        #expect(model.tabOverview(of: project, query: "doc").columns.map { $0.group?.name } == ["Docs"])
        #expect(OverviewState.text(of: tabs[3], model: model) == ("failed", true))
        #expect(OverviewState.text(of: tabs[1], model: model).text == "finished")

        // ⌥Return: the group expanded in the strip, the shown tab kept.
        model.toggleTabGroup(docs, in: project)
        #expect(model.tabGrouping(of: project).groups[docs]?.isCollapsed == true)
        model.showGroupExpanded(of: tabs[2])
        #expect(model.tabGrouping(of: project).groups[docs]?.isCollapsed == false)
        #expect(model.activeSession === tabs[4])
        model.toggleTabOverview()
        #expect(!model.shell.isTabOverviewShown)
    }
}
