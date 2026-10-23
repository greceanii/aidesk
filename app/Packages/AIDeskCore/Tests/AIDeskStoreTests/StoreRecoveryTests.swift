import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

@testable import AIDeskStore

/// The database after a crash and on a full disk (phase 10, 10.5, 10.6),
/// on copies of a fixture database and on a small disk image of its own.
@Suite(.serialized) final class StoreRecoveryTests {
    private let base: URL
    private let ids = SequentialIDSource()

    init() throws {
        base = try FixturePaths.makeTemporaryDirectory(named: "store recovery")
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    private func project(_ name: String) -> Project {
        Project(
            id: ids.makeID(), name: name, rootPath: "/work/\(name)",
            createdAt: Date(timeIntervalSince1970: 1_792_000_000))
    }

    private func session(in project: Project) -> (Workspace, Session) {
        let workspace = Workspace(
            id: ids.makeID(), projectID: project.id, kind: .shared, workingDirectory: project.rootPath)
        let session = Session(
            id: ids.makeID(), projectID: project.id, workspaceID: workspace.id, provider: .shell, title: "Shell",
            createdAt: project.createdAt)
        return (workspace, session)
    }

    private func events(_ session: SessionID, from first: Int64, count: Int64, padding: Int = 16) -> [SessionEvent] {
        (first..<(first + count)).map { sequence in
            SessionEvent(
                id: ids.makeID(), sessionID: session, runID: nil, sequence: sequence, kind: .titleChanged,
                occurredAt: Date(timeIntervalSince1970: 1_792_000_000 + Double(sequence)),
                receivedAt: Date(timeIntervalSince1970: 1_792_000_000 + Double(sequence)), source: .user,
                confidence: .confirmed, metadata: ["note": String(repeating: "x", count: padding)])
        }
    }

    /// Copies the database with its WAL and shared memory, as a crash left
    /// them: the copy is what the next launch opens.
    private func crashCopy(of folder: URL, into name: String) throws -> URL {
        let copy = base.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] {
            let file = folder.appending(path: "metadata.sqlite\(suffix)")
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.copyItem(at: file, to: copy.appending(path: "metadata.sqlite\(suffix)"))
            }
        }
        return copy.appending(path: "metadata.sqlite")
    }

    /// A crash in the middle of a WAL write leaves a torn last frame: the
    /// next launch reads every committed transaction and drops the tail.
    @Test func aTornWALTailKeepsEveryCommittedWrite() async throws {
        let folder = base.appending(path: "live", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = try SQLiteSessionStore(url: folder.appending(path: "metadata.sqlite"))
        let saved = project("lumen-shop")
        let (workspace, session) = self.session(in: saved)
        try await store.save(saved)
        try await store.save(workspace)
        try await store.save(session)
        try await store.append(events(session.id, from: 1, count: 20))

        // Torn: garbage after the last frame, and a copy cut inside it.
        let torn = try crashCopy(of: folder, into: "torn")
        let wal = FileHandle(forWritingAtPath: torn.path + "-wal")!
        try wal.seekToEnd()
        try wal.write(contentsOf: Data((0..<3000).map { UInt8(truncatingIfNeeded: $0 &* 31) }))
        try wal.close()
        let cut = try crashCopy(of: folder, into: "cut")
        let size = try FileManager.default.attributesOfItem(atPath: cut.path + "-wal")[.size] as! Int
        try FileHandle(forWritingAtPath: cut.path + "-wal")!.truncate(atOffset: UInt64(size - 1500))

        let fromTorn = try SQLiteSessionStore(url: torn)
        #expect(try await fromTorn.projects().map(\.name) == ["lumen-shop"])
        #expect(try await fromTorn.events(of: session.id, after: nil, limit: 100).count == 20)
        // The cut lost at most its last transaction, never the database.
        let fromCut = try SQLiteSessionStore(url: cut)
        #expect(try await fromCut.projects().map(\.name) == ["lumen-shop"])
        let kept = try await fromCut.events(of: session.id, after: nil, limit: 100).map(\.sequence)
        #expect(kept.isEmpty || kept == Array(1...20))
        // And it is writable again: the next sequence follows what was kept.
        try await fromCut.append(events(session.id, from: Int64(kept.count) + 1, count: 1))
        withExtendedLifetime(store) {}
    }

    /// A full disk: the write is refused with an error the app shows, what
    /// was saved stays readable, and once there is room writes work again.
    @Test func aFullDiskRefusesTheWriteAndKeepsWhatWasSaved() async throws {
        let volume = try SmallVolume(megabytes: 6)
        let url = volume.mountPoint.appending(path: "metadata.sqlite")
        let store = try SQLiteSessionStore(url: url)
        let saved = project("harbor-api")
        let (workspace, session) = self.session(in: saved)
        try await store.save(saved)
        try await store.save(workspace)
        try await store.save(session)
        try await store.append(events(session.id, from: 1, count: 5))
        try store.checkpoint()
        try volume.fill()

        var refused: (any Error)?
        var next: Int64 = 6
        for _ in 0..<50 where refused == nil {
            do {
                try await store.append(events(session.id, from: next, count: 200, padding: 2000))
                next += 200
            } catch {
                refused = error
            }
        }
        #expect(refused != nil, "the full disk never refused a write")
        #expect("\(refused.map { String(describing: $0) } ?? "")".lowercased().contains("full"))
        #expect(try await store.projects().map(\.name) == ["harbor-api"])

        try FileManager.default.removeItem(at: volume.mountPoint.appending(path: "filler"))
        try await store.append(events(session.id, from: next, count: 1))
        let reopened = try SQLiteSessionStore(url: url)
        #expect(try await reopened.events(of: session.id, after: nil, limit: 100_000).last?.sequence == next)
    }
}
