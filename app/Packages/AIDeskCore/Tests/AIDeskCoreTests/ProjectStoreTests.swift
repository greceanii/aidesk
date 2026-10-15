import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

/// The phase 03 project list on disk (user decision: kept between launches
/// before phase 05).
@Suite final class JSONProjectStoreTests {
    private let base: URL
    private let directory: URL
    private let file: URL
    private let time = ManualTimeSource()
    private let ids = SequentialIDSource()

    init() throws {
        // A space and Cyrillic in the path, as in real Application Support names.
        base = try FixturePaths.makeTemporaryDirectory(named: "projects store")
        directory = base.appending(path: "Поддержка", directoryHint: .isDirectory)
        file = directory.appending(path: "projects.json")
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        try? FileManager.default.removeItem(at: base)
    }

    private func project(_ name: String, path: String, order: Int = 0) -> Project {
        Project(id: ids.makeID(), name: name, rootPath: path, sortOrder: order, createdAt: time.now().wall)
    }

    @Test func aMissingFileIsAnEmptyListAndNothingIsCreated() async throws {
        let store = JSONProjectStore(file: file, time: time)
        #expect(try await store.projects().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test func savedProjectsSurviveANewStoreWithAllFields() async throws {
        var radar = project("AI Radar", path: "/Users/someone/Sites/airadar", order: 1)
        radar.group = "Clients"
        radar.isFavorite = true
        radar.lastOpenedAt = time.now().wall.addingTimeInterval(90.25)
        let stars = project("STARS.MD — проект ✳", path: "/Users/someone/Sites/stars md", order: 0)

        let store = JSONProjectStore(file: file, time: time)
        try await store.save(radar)
        try await store.save(stars)

        let reopened = JSONProjectStore(file: file, time: time)
        let loaded = try await reopened.projects()
        #expect(loaded == [stars, radar])
    }

    @Test func saveReplacesByIDAndDeleteRemovesOnlyTheRecord() async throws {
        let projectDirectory = try FixturePaths.makeTemporaryDirectory(named: "project")
        defer { try? FileManager.default.removeItem(at: projectDirectory) }
        var item = project("one", path: projectDirectory.path)
        let store = JSONProjectStore(file: file, time: time)
        try await store.save(item)
        item.name = "renamed"
        try await store.save(item)
        #expect(try await JSONProjectStore(file: file, time: time).projects().map(\.name) == ["renamed"])

        try await store.deleteProject(item.id)
        #expect(try await JSONProjectStore(file: file, time: time).projects().isEmpty)
        // The project's own directory is never touched.
        #expect(FileManager.default.fileExists(atPath: projectDirectory.path))
    }

    @Test func theFileIsVersionedReadableJSONWithUTCDates() async throws {
        let store = JSONProjectStore(file: file, time: time)
        try await store.save(project("a", path: "/tmp/a"))
        let json = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        #expect(json["formatVersion"] as? Int == 1)
        let first = try #require((json["projects"] as? [[String: Any]])?.first)
        #expect(first["rootPath"] as? String == "/tmp/a")
        #expect((first["createdAt"] as? String)?.hasSuffix("Z") == true)
        // Only the list's own fields: no sessions, history or environment.
        #expect(
            Set(first.keys).isSubset(of: [
                "id", "name", "rootPath", "group", "isFavorite", "sortOrder", "createdAt", "lastOpenedAt",
            ]))
    }

    /// A damaged file is kept next to the list and reported once; the next
    /// save does not overwrite it.
    @Test func anUnreadableFileIsKeptAsideAndReportedOnce() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ \"formatVersion\": 1, \"projects\": [ { \"name\": ".utf8).write(to: file)
        let store = JSONProjectStore(file: file, time: time)

        await #expect {
            try await store.projects()
        } throws: { error in
            guard case JSONProjectStore.Problem.unreadable(let kept, _) = error else { return false }
            return kept.hasPrefix("projects.unreadable-") && kept.hasSuffix(".json")
        }
        #expect(try await store.projects().isEmpty)
        try await store.save(project("new", path: "/tmp/new"))

        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        #expect(names.count == 2)
        let kept = try #require(names.first { $0.hasPrefix("projects.unreadable-") })
        #expect(
            try String(contentsOf: directory.appending(path: kept), encoding: .utf8).hasPrefix("{ \"formatVersion\""))
        #expect(try await JSONProjectStore(file: file, time: time).projects().map(\.name) == ["new"])
    }

    @Test func aNewerFormatIsNotReadAsThisOne() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ \"formatVersion\": 2, \"projects\": [] }".utf8).write(to: file)
        await #expect(throws: JSONProjectStore.Problem.self) { try await JSONProjectStore(file: file).projects() }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    /// A file that exists but cannot be read is not replaced by a save.
    @Test func anUnreadableFileBlocksWrites() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ \"formatVersion\": 1, \"projects\": [] }".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }

        let store = JSONProjectStore(file: file, time: time)
        await #expect(throws: JSONProjectStore.Problem.self) { try await store.save(project("x", path: "/tmp/x")) }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        #expect(try String(contentsOf: file, encoding: .utf8) == "{ \"formatVersion\": 1, \"projects\": [] }")
    }

    @Test func aHandEditedFileWithoutMillisecondsAndARepeatedIDIsRead() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = "6F9619FF-8B86-D011-B42D-00C04FC964FF"
        let record = { (name: String) in
            "{\"id\":\"\(id)\",\"name\":\"\(name)\",\"rootPath\":\"/p\",\"isFavorite\":false,\"sortOrder\":0,\"createdAt\":\"2026-10-14T08:00:00Z\"}"
        }
        try Data("{\"formatVersion\":1,\"projects\":[\(record("first")),\(record("second"))]}".utf8).write(to: file)
        let loaded = try await JSONProjectStore(file: file).projects()
        #expect(loaded.map(\.name) == ["second"])
        #expect(loaded.first?.createdAt == Date(timeIntervalSince1970: 1_791_964_800))
    }
}

@Suite struct InMemoryProjectStoreTests {
    @Test func keepsTheListOrder() async {
        let ids = SequentialIDSource()
        let date = Date(timeIntervalSince1970: 0)
        let b = Project(id: ids.makeID(), name: "b", rootPath: "/b", sortOrder: 2, createdAt: date)
        let a = Project(id: ids.makeID(), name: "a", rootPath: "/a", sortOrder: 1, createdAt: date)
        let store = InMemoryProjectStore([b])
        await store.save(a)
        #expect(await store.projects() == [a, b])
        await store.deleteProject(b.id)
        #expect(await store.projects() == [a])
    }
}
