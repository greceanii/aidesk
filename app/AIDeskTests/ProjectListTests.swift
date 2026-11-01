import AIDeskCore
import AIDeskStore
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import AIDesk

/// The sidebar's project list and its saving through the store contract
/// (03.1, 03.12; SQLite since phase 05).
@MainActor
@Suite(.serialized)
struct ProjectListTests {
    @Test func addingADirectoryTwiceKeepsOneProject() {
        let model = AppModel()
        let first = model.addProject(directory: "/private/tmp/aidesk-list/air lumen/")
        let again = model.addProject(directory: "/private/tmp/aidesk-list/air lumen")
        #expect(first.id == again.id)
        #expect(first.name == "air lumen")
        #expect(first.rootPath == "/private/tmp/aidesk-list/air lumen")
        #expect(model.projects.projects.count == 1)
        #expect(model.selectedProjectID == first.id)
        #expect(model.selectedProject?.lastOpenedAt != nil)
    }

    /// Phase 16: the projects' and the tabs' order come back in a new launch;
    /// a move never touches the selection.
    @Test func theOrderSurvivesARelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-order")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "metadata.sqlite")
        let first = AppModel(store: try SQLiteSessionStore(url: url))
        await first.loadProjects()
        let lumen = first.addProject(directory: "/private/tmp/aidesk-order/lumen").id
        let harbor = first.addProject(directory: "/private/tmp/aidesk-order/harbor").id
        let quill = first.addProject(directory: "/private/tmp/aidesk-order/quill").id
        first.projects.move(quill, before: lumen)
        #expect(first.projects.projects.map(\.id) == [quill, lumen, harbor])

        first.selectProject(lumen)
        let tabs = (1...4).compactMap {
            first.addRecord(title: "Task \($0)", provider: .claude, in: lumen, visibility: .visible)
        }
        first.activate(tabs[1])
        first.moveTab(tabs[3], before: tabs[0].id)
        first.moveTab(tabs[0], left: false)
        #expect(first.tabs(of: lumen).map(\.id) == [tabs[3], tabs[1], tabs[0], tabs[2]].map(\.id))
        #expect(first.tabStep(of: tabs[3], left: true) == nil)
        #expect(first.tabStep(of: tabs[2], left: false) == nil)
        #expect(first.activeSession === tabs[1])
        await first.projects.flush()
        await first.persistence.flush()

        let second = AppModel(store: try SQLiteSessionStore(url: url))
        await second.loadProjects()
        #expect(second.projects.projects.map(\.id) == [quill, lumen, harbor])
        #expect(second.tabs(of: lumen).map(\.id) == [tabs[3], tabs[1], tabs[0], tabs[2]].map(\.id))
        // A new tab comes after them.
        let added = second.addRecord(title: "New", provider: .shell, in: lumen, visibility: .visible)
        #expect(second.tabs(of: lumen).last === added)
    }

    /// The drag of a row carries the one type its list accepts: a drag of the
    /// other list never reaches what a cancelled drag left in this one.
    @Test(arguments: [
        (ReorderDrag.projectType, ReorderDrag.tabType, "dev.aidesk.AIDesk.reorder-project"),
        (ReorderDrag.tabType, ReorderDrag.projectType, "dev.aidesk.AIDesk.reorder-tab"),
    ])
    func aReorderDragCarriesItsListsOwnType(type: UTType, other: UTType, identifier: String) {
        #expect(type.identifier == identifier)
        // Undeclared, the drag starts but every drop is refused.
        #expect(type.isDeclared)
        #expect(!type.conforms(to: other))
        let provider = ReorderDrag.itemProvider(of: type)
        #expect(provider.hasItemConformingToTypeIdentifier(type.identifier))
        #expect(!provider.hasItemConformingToTypeIdentifier(other.identifier))
        #expect(!provider.hasItemConformingToTypeIdentifier("public.text"))
    }

    /// The row scrolls to the tab that moved, also when another one is active
    /// and when the same tab moves twice.
    @Test func moveTabNamesTheMovedTabForTheRow() throws {
        let model = AppModel()
        let project = model.addProject(directory: "/private/tmp/aidesk-order/moves").id
        model.selectProject(project)
        let tabs = (1...3).compactMap {
            model.addRecord(title: "Task \($0)", provider: .claude, in: project, visibility: .visible)
        }
        model.activate(tabs[2])
        model.moveTab(tabs[0], left: false)
        let first = try #require(model.keyboardTabMove)
        #expect(first.tab == tabs[0].id)
        model.moveTab(tabs[0], left: false)
        let second = try #require(model.keyboardTabMove)
        #expect(second.tab == tabs[0].id)
        #expect(second != first)
        // At the row's end nothing moves, and nothing scrolls.
        model.moveTab(tabs[0], left: false)
        #expect(model.keyboardTabMove == second)
    }

    /// Changes reach the database in order and come back in a new launch.
    @Test func theListSurvivesARelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-list")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "metadata.sqlite")
        let first = AppModel(store: try SQLiteSessionStore(url: url))
        await first.loadProjects()
        let lumen = first.addProject(directory: "/private/tmp/aidesk-list/lumen").id
        let harbor = first.addProject(directory: "/private/tmp/aidesk-list/harbor").id
        first.projects.rename(lumen, to: "lumen-shop")
        first.projects.setPinned(lumen, true)
        first.projects.setGroup(harbor, "Clients")
        first.projects.setGroup(harbor, "Clients 2")
        _ = first.addRecord(title: "a record", provider: .claude, in: lumen, visibility: .visible)
        first.selectProject(lumen)
        await first.persistence.flush()
        #expect(!first.projects.isWriting)

        let second = AppModel(store: try SQLiteSessionStore(url: url))
        await second.loadProjects()
        let loaded = second.projects.projects
        #expect(loaded.map(\.name) == ["lumen-shop", "harbor"])
        #expect(loaded.first?.isFavorite == true)
        #expect(loaded.last?.group == "Clients 2")
        #expect(second.selectedProjectID == lumen, "the project opened last is selected")
        // An older snapshot queued earlier never overwrites the time it was opened.
        let saved = try #require(loaded.first?.lastOpenedAt)
        let opened = try #require(first.projects.project(lumen)?.lastOpenedAt)
        #expect(abs(saved.timeIntervalSince(opened)) < 0.002, "the database keeps milliseconds")
        #expect(second.sessions.map(\.title) == ["a record"])
        #expect(second.projects.sections.map(\.title) == ["Pinned", "Clients 2"])

        second.removeProject(harbor)
        await second.persistence.flush()
        let third = AppModel(store: try SQLiteSessionStore(url: url))
        await third.loadProjects()
        #expect(third.projects.projects.map(\.id) == [lumen])
    }

    /// Switching through projects keeps their order, and switches faster
    /// than the writes are saved once, with the project opened last.
    @Test func quickSwitchesSaveTheProjectOpenedLast() async throws {
        let store = CountingStore()
        let first = AppModel(store: store)
        await first.loadProjects()
        let ids = ["a", "b", "c"].map { first.addProject(directory: "/private/tmp/aidesk-list/\($0)").id }
        let order = first.projects.projects.map(\.id)
        await first.persistence.flush()
        let saves = await store.projectSaves

        for _ in 0..<5 {
            for id in ids { first.selectProject(id) }
        }
        #expect(first.projects.projects.map(\.id) == order, "the order does not follow the opening")
        #expect(first.projects.isWriting, "Quit waits for the queued write")
        await first.persistence.flush()
        #expect(await store.projectSaves == saves + 1)

        let second = AppModel(store: store)
        await second.loadProjects()
        #expect(second.selectedProjectID == ids[2])
    }

    @Test func aStoreThatCannotBeReadIsShown() async throws {
        let model = AppModel(store: CountingStore(failsToRead: true))
        await model.loadProjects()
        #expect(model.persistence.problem?.contains("could not be read") == true)
        #expect(model.projects.isLoaded)
        #expect(model.selectedProjectID == nil)
    }
}
