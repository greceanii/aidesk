import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

@testable import AIDeskStore

/// Step 05.12: the phase 03 `projects.json` moves into the database once,
/// with its IDs; a damaged file is reported and stays where it is.
@Suite final class ProjectListImportTests {
    private let root: URL
    private let paths: AppPaths
    private let time = ManualTimeSource()
    private let ids = SequentialIDSource()

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "Application Support ✳")
        paths = AppPaths(root: root.appending(path: "dev.aidesk.AIDesk"), caches: root.appending(path: "Caches"))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// The list as phase 03 wrote it: a Cyrillic path, a group, a pinned project.
    private func writePhase03List() async throws -> [Project] {
        let created = Date(timeIntervalSince1970: 1_791_964_800.125)
        let projects = [
            Project(
                id: ids.makeID(), name: "STARS.MD", rootPath: "/Users/someone/Sites/Звёзды проект", group: "Clients",
                isFavorite: true, sortOrder: 0, createdAt: created, lastOpenedAt: created.addingTimeInterval(3600)),
            Project(
                id: ids.makeID(), name: "aidesk", rootPath: "/Users/someone/Sites/aidesk", sortOrder: 1,
                createdAt: created.addingTimeInterval(60)),
        ]
        let json = JSONProjectStore(file: paths.projectList, time: time)
        for project in projects { try await json.save(project) }
        return projects
    }

    private func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: paths.root.path).filter { $0.hasPrefix("projects") }
            .sorted()
    }

    @Test func theListIsImportedOnceWithItsIDsAndTheFileIsKept() async throws {
        let projects = try await writePhase03List()
        let original = try Data(contentsOf: paths.projectList)
        let store = try SQLiteSessionStore(url: paths.metadataDatabase)

        let outcome = await ProjectListImport.run(into: store, file: paths.projectList, time: time)
        guard case .imported(let count, let keptAs) = outcome else {
            Issue.record("not imported: \(outcome)")
            return
        }
        #expect(count == 2)
        #expect(try await store.projects() == projects)
        #expect(keptAs.hasPrefix("projects.imported-") && keptAs.hasSuffix(".json"))
        #expect(try names() == [keptAs])
        #expect(try Data(contentsOf: paths.root.appending(path: keptAs)) == original)

        // A second launch does not import again, even if an older build wrote
        // a new list meanwhile.
        try await JSONProjectStore(file: paths.projectList, time: time).save(
            Project(id: ids.makeID(), name: "later", rootPath: "/later", createdAt: .now))
        let reopened = try SQLiteSessionStore(url: paths.metadataDatabase)
        #expect(await ProjectListImport.run(into: reopened, file: paths.projectList, time: time) == .alreadyImported)
        #expect(try await reopened.projects() == projects)
        #expect(FileManager.default.fileExists(atPath: paths.projectList.path))
    }

    @Test func aDamagedListIsReportedAndLeftInPlace() async throws {
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
        let damaged = Data("{ \"formatVersion\": 1, \"projects\": [ { \"name\": ".utf8)
        try damaged.write(to: paths.projectList)
        let store = try SQLiteSessionStore(url: paths.metadataDatabase)

        let outcome = await ProjectListImport.run(into: store, file: paths.projectList, time: time)
        guard case .unreadable = outcome else {
            Issue.record("expected unreadable: \(outcome)")
            return
        }
        #expect(outcome.message?.contains("left in place") == true)
        #expect(try Data(contentsOf: paths.projectList) == damaged)
        #expect(try names() == ["projects.json"])
        #expect(try await store.projects().isEmpty)

        // Fixed by hand, it is imported at the next launch.
        try FileManager.default.removeItem(at: paths.projectList)
        let projects = try await writePhase03List()
        guard case .imported = await ProjectListImport.run(into: store, file: paths.projectList, time: time) else {
            Issue.record("the fixed list was not imported")
            return
        }
        #expect(try await store.projects() == projects)
    }

    @Test func noListIsNothingToImport() async throws {
        let store = try SQLiteSessionStore(url: paths.metadataDatabase)
        #expect(await ProjectListImport.run(into: store, file: paths.projectList, time: time) == .noFile)
        #expect(try await store.projects().isEmpty)
    }
}
