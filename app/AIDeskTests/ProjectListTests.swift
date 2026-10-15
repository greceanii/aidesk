import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The sidebar's project list and its saving through the store contract
/// (03.1, 03.12).
@MainActor
@Suite(.serialized)
struct ProjectListTests {
    @Test func addingADirectoryTwiceKeepsOneProject() {
        let model = AppModel()
        let first = model.addProject(directory: "/private/tmp/aidesk-list/air radar/")
        let again = model.addProject(directory: "/private/tmp/aidesk-list/air radar")
        #expect(first.id == again.id)
        #expect(first.name == "air radar")
        #expect(first.rootPath == "/private/tmp/aidesk-list/air radar")
        #expect(model.projects.projects.count == 1)
        #expect(model.selectedProjectID == first.id)
        #expect(model.selectedProject?.lastOpenedAt != nil)
    }

    /// Changes reach a JSON file in order and come back in a new launch;
    /// sessions are not saved (phase 05).
    @Test func theListSurvivesARelaunchWithoutItsSessions() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-list")
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "projects.json")
        let first = AppModel(projectStore: JSONProjectStore(file: file))
        await first.loadProjects()
        let radar = first.addProject(directory: "/private/tmp/aidesk-list/radar").id
        let stars = first.addProject(directory: "/private/tmp/aidesk-list/stars").id
        first.projects.rename(radar, to: "AI Radar")
        first.projects.setPinned(radar, true)
        first.projects.setGroup(stars, "Clients")
        first.projects.setGroup(stars, "Clients 2")
        _ = first.addRecord(title: "not saved", provider: .claude, in: radar, visibility: .visible)
        first.selectProject(radar)
        await first.projects.flush()
        #expect(!first.projects.isWriting)

        let second = AppModel(projectStore: JSONProjectStore(file: file))
        await second.loadProjects()
        let loaded = second.projects.projects
        #expect(loaded.map(\.name) == ["AI Radar", "stars"])
        #expect(loaded.first?.isFavorite == true)
        #expect(loaded.last?.group == "Clients 2")
        #expect(second.selectedProjectID == radar, "the project opened last is selected")
        #expect(second.sessions.isEmpty)
        #expect(second.projects.sections.map(\.title) == ["Pinned", "Clients 2"])

        second.removeProject(stars)
        await second.projects.flush()
        let third = AppModel(projectStore: JSONProjectStore(file: file))
        await third.loadProjects()
        #expect(third.projects.projects.map(\.id) == [radar])
    }

    /// Switching through projects keeps their order, and switches faster
    /// than the writes are saved once, with the project opened last.
    @Test func quickSwitchesSaveTheProjectOpenedLast() async throws {
        let store = CountingStore()
        let first = AppModel(projectStore: store)
        await first.loadProjects()
        let ids = ["a", "b", "c"].map { first.addProject(directory: "/private/tmp/aidesk-list/\($0)").id }
        let order = first.projects.projects.map(\.id)
        await first.projects.flush()
        let saves = await store.saves

        for _ in 0..<5 {
            for id in ids { first.selectProject(id) }
        }
        #expect(first.projects.projects.map(\.id) == order, "the order does not follow the opening")
        #expect(first.projects.isWriting, "Quit waits for the queued write")
        await first.projects.flush()
        #expect(await store.saves == saves + 1)

        let second = AppModel(projectStore: store)
        await second.loadProjects()
        #expect(second.selectedProjectID == ids[2])
    }

    @Test func aDamagedListIsShownAndKept() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-damaged")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: directory.appending(path: "projects.json"))
        let model = AppModel(projectStore: JSONProjectStore(file: directory.appending(path: "projects.json")))
        await model.loadProjects()
        #expect(model.projects.problem?.contains("could not be read") == true)
        #expect(model.projects.isLoaded)
        #expect(model.selectedProjectID == nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.contains { $0.hasPrefix("projects.unreadable-") })
    }
}

/// A project list in memory that counts its writes.
private actor CountingStore: ProjectStore {
    private let saved = InMemoryProjectStore()
    private(set) var saves = 0

    func projects() async throws -> [Project] {
        await saved.projects()
    }

    func save(_ project: Project) async throws {
        saves += 1
        await saved.save(project)
    }

    func deleteProject(_ id: ProjectID) async throws {
        await saved.deleteProject(id)
    }
}
