import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// Tab groups in the app (phase 21, F29): the strip, collapsing with the
/// active tab inside, choosing a tab in a collapsed group, a drop onto a
/// collapsed chip, Close Group and a restart. No login shell: nothing is
/// launched, so every session has ended and Close Group asks nothing.
@MainActor
@Suite(.serialized)
final class TabGroupAppTests {
    private let root: URL
    private let database: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "tab-groups")
        database = root.appending(path: "data/metadata.sqlite")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func launch() throws -> AppModel {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: database))
        model.shell.isWindowOpen = true
        return model
    }

    private func titles(_ model: AppModel, _ project: ProjectID) -> [String] {
        model.tabStrip(of: project).map { entry in
            switch entry {
            case .chip(let group, let members):
                "[\(group.name) \(members.count)\(group.isCollapsed ? " collapsed" : "")]"
            case .tab(let id, _): model.session(id)?.title ?? "?"
            }
        }
    }

    @Test func groupsGatherCollapseRevealAndOutliveARestart() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: root.path).id
        let items = try ["a", "b", "c", "d"].map { title in
            let item = try #require(first.newSession(.claude))
            first.rename(item, to: title)
            return item
        }
        let (a, b, c, d) = (items[0], items[1], items[2], items[3])

        // New Group: "Group 1" in the first colour, its panel open to name it.
        let group = first.addTabToNewGroup(c)
        #expect(first.shell.editingTabGroup == group)
        first.renameTabGroup(group, in: project, to: "  API\n")
        first.addTab(a, to: group)
        #expect(titles(first, project) == ["b", "[API 2]", "c", "a", "d"])
        #expect(first.tabGrouping(of: project).groups[group]?.color == .grey)

        // Collapsing the group of the active tab moves to the nearest tab outside it.
        first.activate(a)
        first.toggleTabGroup(group, in: project)
        #expect(titles(first, project) == ["b", "[API 2 collapsed]", "d"])
        #expect(first.activeSession(of: project)?.id == d.id)

        // Dropped onto the collapsed chip, a tab joins the group at its end.
        first.dropTab(b, into: group)
        #expect(titles(first, project) == ["[API 3 collapsed]", "d"])

        // Choosing a tab of a collapsed group opens the group.
        first.activate(c)
        #expect(titles(first, project) == ["[API 3]", "c", "a", "b", "d"])

        // A tab dragged out of the group's edge leaves it.
        first.moveTab(b, before: nil)
        #expect(titles(first, project) == ["[API 2]", "c", "a", "d", "b"])
        // The chip's panel stays shown while a colour is picked: it follows
        // the model, so its ring moves to the new colour with the chip.
        let panel = TabGroupPanel(model: first, project: project, groupID: group)
        #expect(panel.group?.color == .grey)
        first.recolorTabGroup(group, in: project, to: .teal)
        #expect(panel.group?.color == .teal)
        first.toggleTabGroup(group, in: project)  // collapses: the active c moves to d
        await first.projects.flush()
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        #expect(titles(second, project) == ["[API 2 collapsed]", "d", "b"])
        #expect(second.tabGrouping(of: project).groups[group]?.color == .teal)

        // Remove from Group puts the tab right after the group; the last one ends it.
        let restoredA = try #require(second.session(a.id))
        let restoredC = try #require(second.session(c.id))
        second.toggleTabGroup(group, in: project)
        second.removeFromGroup(restoredC)
        #expect(titles(second, project) == ["[API 1]", "a", "c", "d", "b"])
        second.removeFromGroup(restoredA)
        #expect(titles(second, project) == ["a", "c", "d", "b"])
        #expect(second.tabGrouping(of: project).isEmpty)
    }

    /// The shown tab is never inside a collapsed group, and Ctrl+Tab and
    /// Cmd+1…9 pass a collapsed group by.
    @Test func aCollapsedGroupIsPassedByAndOpensForTheShownTab() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: root.path).id
        let items = try ["a", "b", "c"].map { title in
            let item = try #require(model.newSession(.claude))
            model.rename(item, to: title)
            return item
        }
        let (a, b, c) = (items[0], items[1], items[2])
        let group = model.addTabToNewGroup(b)
        model.renameTabGroup(group, in: project, to: "G")
        model.activate(a)
        model.toggleTabGroup(group, in: project)
        #expect(titles(model, project) == ["a", "[G 1 collapsed]", "c"])

        model.activateNeighbourTab(forward: true)
        #expect(model.activeSession(of: project)?.id == c.id)
        model.activateNeighbourTab(forward: false)
        #expect(model.activeSession(of: project)?.id == a.id)
        model.activateTab(number: 2)
        #expect(model.activeSession(of: project)?.id == c.id)
        #expect(titles(model, project) == ["a", "[G 1 collapsed]", "c"])

        // The active tab dropped on the collapsed chip: the group opens.
        model.dropTab(c, into: group)
        #expect(titles(model, project) == ["a", "[G 2]", "b", "c"])

        // A session started in a collapsed group: the group opens.
        model.activate(a)
        model.toggleTabGroup(group, in: project)
        model.newSession(.claude, inGroup: group, of: project)
        let started = try #require(model.activeSession(of: project))
        #expect(model.tabGrouping(of: project).group(of: started.id)?.id == group)
        #expect(model.tabGrouping(of: project).groups[group]?.isCollapsed == false)
    }

    @Test func closeGroupMovesItsEndedSessionsToHistoryWithoutAsking() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: root.path).id
        let a = try #require(model.newSession(.claude))
        let b = try #require(model.newSession(.codex))
        let c = try #require(model.newSession(.shell))
        let group = model.addTabToNewGroup(a)
        model.addTab(b, to: group)
        #expect(await eventually { !a.isLive && !b.isLive && !a.isResolving && !b.isResolving })
        model.closeTabGroup(group, in: project)
        #expect(model.shell.closingTabGroup == nil)
        #expect(model.tabs(of: project).map(\.id) == [c.id])
        #expect(a.visibility == .archived && b.visibility == .archived)
        // In History still in the group (F42), which no chip shows.
        #expect(model.historyGroup(of: a)?.id == group && model.historyGroup(of: b)?.id == group)
        #expect(model.tabGroups(of: project).isEmpty)
    }

    /// F42 (the user's list of 2026-11-26): a session in History keeps the
    /// group it was in — closed alone or with Close Group — across a restart,
    /// and resuming it puts its tab back into that group; a group that is
    /// gone leaves the tab beside the others.
    @Test func historyKeepsTheGroupAndResumeGoesBackIntoIt() async throws {
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: root.path).id
        // Made a moment apart, as a person makes them: sessions made in the
        // same millisecond have no order of their own after a restart.
        var items: [SessionItem] = []
        for title in ["a", "b", "c", "d"] {
            let item = try #require(first.newSession(.claude))
            first.rename(item, to: title)
            items.append(item)
            try await Task.sleep(for: .milliseconds(20))
        }
        let (a, b, c) = (items[0], items[1], items[2])
        let api = first.addTabToNewGroup(a)
        first.renameTabGroup(api, in: project, to: "API")
        first.addTab(b, to: api)
        let docs = first.addTabToNewGroup(c)
        first.renameTabGroup(docs, in: project, to: "Docs")
        #expect(await eventually { items.allSatisfy { !$0.isLive && !$0.isResolving } })
        #expect(titles(first, project) == ["[API 2]", "a", "b", "[Docs 1]", "c", "d"])

        // One tab closed to History; a whole group closed.
        first.closeSession(b)
        first.closeTabGroup(docs, in: project)
        #expect(titles(first, project) == ["[API 1]", "a", "d"])
        #expect(b.visibility == .archived && c.visibility == .archived)
        #expect(first.historyGroup(of: b)?.name == "API")
        #expect(first.historyGroup(of: c)?.name == "Docs")
        await first.projects.flush()
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        let grouped = { self.titles(second, project).filter { $0 != "d" } }
        #expect(self.titles(second, project) == ["[API 1]", "a", "d"])
        let restoredB = try #require(second.session(b.id))
        let restoredC = try #require(second.session(c.id))
        #expect(second.historyGroup(of: restoredB)?.name == "API")
        #expect(second.historyGroup(of: restoredC)?.name == "Docs")

        // Resume: back into its group, the closed group shown again.
        second.activate(restoredB)
        #expect(grouped() == ["[API 2]", "a", "b"])
        second.activate(restoredC)
        #expect(grouped() == ["[API 2]", "a", "b", "[Docs 1]", "c"])

        // A group ungrouped while its session was in History: beside the others.
        second.closeSession(restoredC)
        second.ungroup(docs, in: project)
        #expect(second.historyGroup(of: restoredC) == nil)
        second.activate(restoredC)
        #expect(grouped() == ["[API 2]", "a", "b", "c"])
        #expect(second.tabGrouping(of: project).group(of: restoredC.id) == nil)
    }

    @Test func theCloseQuestionNamesTheRunningSessions() {
        let request = ShellState.ClosingTabGroup(
            project: ProjectID(UUID()), group: TabGroup.ID(UUID()), name: "API", running: 2)
        #expect(
            SessionDialogs.closeGroupMessage(request)
                == "2 sessions in API run. Closing stops them and moves them to History.")
    }
}
