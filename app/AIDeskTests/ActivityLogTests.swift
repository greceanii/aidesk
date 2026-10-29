import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// The beta's activity log (phase 11, the user's request of 2026-10-28): a
/// launch line, samples with the load and the counts, a Quit line; numbers
/// and states only, never a name or a path; days older than kept go.
@MainActor
struct ActivityLogTests {
    @Test func linesHoldNumbersAndStatesButNoNameOrPath() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "aidesk-activity-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let projectFolder = folder.appending(path: "secret-client-project").path
        try FileManager.default.createDirectory(atPath: projectFolder, withIntermediateDirectories: true)
        // A day older than kept, and a file that is not the log's.
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = folder.appending(path: "activity-2000-01-01.jsonl")
        let other = folder.appending(path: "notes.txt")
        for file in [old, other] { FileManager.default.createFile(atPath: file.path, contents: Data("x".utf8)) }

        let model = AppModel()
        defer { model.fileWatcher?.stop() }
        _ = model.addProject(directory: projectFolder)
        let log = ActivityLog(model: model, folder: folder)
        log.start()
        // The launch's own sample runs in a task of its own: wait for its
        // line, or it races the test's samples and the rates lack a second.
        let deadline = ContinuousClock.now + .seconds(10)
        while log.written < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        // Rates need a second between two samples.
        try await Task.sleep(for: .milliseconds(1100))
        await log.sample()
        log.stop()

        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
        let file = folder.appending(path: ActivityLog.fileName(for: Date()))
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let text = try String(contentsOf: file, encoding: .utf8)
        let lines = try text.split(separator: "\n").map {
            try #require(try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
        let events = lines.compactMap { $0["event"] as? String }
        #expect(events.first == "launch" && events.last == "quit")
        #expect(events.filter { $0 == "sample" }.count >= 2)
        let launch = try #require(lines.first)
        let versions = try #require(launch["versions"] as? [String: Any])
        #expect((versions["cores"] as? Int ?? 0) > 0 && (versions["memoryGB"] as? Int ?? 0) > 0)
        #expect((launch["counts"] as? [String: Any])?["projects"] as? Int == 1)
        // A later sample has the rates since the one before.
        let samples = lines.filter { $0["event"] as? String == "sample" }
        let app = try #require(samples.last?["app"] as? [String: Any])
        #expect(app["cpuPercentOfCore"] is Double && app["wakeupsPerSecond"] is Double)
        #expect((app["footprintMB"] as? Double ?? 0) > 0)
        #expect((samples.last?["system"] as? [String: Any])?["thermalState"] is String)
        #expect(samples.last?["mainThread"] is [String: Any])
        // No path, no name: not the project's, not the user's.
        #expect(!text.contains("secret-client-project"))
        #expect(!text.contains("/"))
        #expect(!text.contains(NSUserName()))
    }
}
