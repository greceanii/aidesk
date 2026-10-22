import AIDeskCore
import AIDeskStore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// A tiny disk of its own (phase 10, 10.6): a disk image in a temporary
/// folder, attached without showing in Finder and detached at the end. The
/// real disk is never filled. (The package tests have `SmallVolume`; the
/// app tests do not link the test support, `docs/BUILD.md`.)
final class TestVolume {
    let mountPoint: URL
    private let container: URL

    init(megabytes: Int) throws {
        container = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-volume-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        mountPoint = container.appending(path: "mount", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        let image = container.appending(path: "small.dmg").path
        try Self.hdiutil([
            "create", "-size", "\(megabytes)m", "-fs", "HFS+", "-volname", "AIDeskFull", "-layout", "NONE", image,
        ])
        try Self.hdiutil(["attach", image, "-nobrowse", "-noautoopen", "-noverify", "-mountpoint", mountPoint.path])
    }

    deinit {
        try? Self.hdiutil(["detach", mountPoint.path, "-force"])
        try? FileManager.default.removeItem(at: container)
    }

    /// Writes a filler file until the volume is full.
    func fill() throws {
        let path = mountPoint.appending(path: "filler").path
        FileManager.default.createFile(atPath: path, contents: nil)
        let handle = try FileHandle(forWritingTo: URL(filePath: path))
        defer { try? handle.close() }
        for size in [64 * 1024, 4096, 512, 1] {
            let chunk = Data(count: size)
            while (try? handle.write(contentsOf: chunk)) != nil {}
        }
    }

    func freeFiller() throws {
        try FileManager.default.removeItem(at: mountPoint.appending(path: "filler"))
    }

    struct Failure: Error {
        let message: String
    }

    private static func hdiutil(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(message: "hdiutil \(arguments[0]) failed") }
    }
}

/// The whole app on a full disk (phase 10, 10.6): the recording stops and
/// says so, the store says what it could not save, the editor says why the
/// file was not saved; every run goes on, nothing is retried in a loop and
/// the write queue does not grow.
@MainActor
@Suite(.serialized)
struct DiskFullTests {
    @Test func aFullDiskIsVisibleEverywhereAndHoldsNothingInMemory() async throws {
        let volume = try TestVolume(megabytes: 8)
        let data = volume.mountPoint.appending(path: "data", directoryHint: .isDirectory)
        let paths = AppPaths(root: data, caches: data.appending(path: "Caches"))
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        let project = volume.mountPoint.appending(path: "project", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let file = project.appending(path: "a.php")
        try Data("<?php\n".utf8).write(to: file)

        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths)
        model.editorSettings.setAutosave(true)
        model.editorSettings.setDelay(1.0)
        await model.loadProjects()
        let id = model.addProject(directory: project.path).id
        let item = try model.addResolvedSession(title: "ticker", in: id) { run in
            FixtureLaunch.zsh("ticker.sh", ["0.02"], in: project.path, run: run)
        }
        model.activate(item)
        #expect(await eventually { item.recording.state == .recording && item.recording.recordedBytes > 0 })
        let document = try #require(model.openFile(file.path))
        #expect(await eventually { document.content == .text })
        await model.persistence.flush()

        try volume.fill()
        // Output keeps coming; the session's title changes keep being saved.
        for number in 0..<20 {
            model.rename(item, to: "ticker \(number) \(String(repeating: "x", count: 2000))")
            try await Task.sleep(for: .milliseconds(100))
        }
        document.storage.replaceCharacters(
            in: NSRange(location: 0, length: 0), with: String(repeating: "x", count: 64_000))

        #expect(await eventually(.seconds(15)) { item.recording.state == .failed }, "the recording did not stop")
        #expect(item.recording.lostBytes > 0)
        #expect(item.lifecycle.state == .running, "the run goes on")
        #expect(await eventually(.seconds(10)) { model.persistence.problem != nil }, "the store said nothing")
        #expect(await eventually(.seconds(5)) { document.failedWrites == 1 })
        #expect(document.problem?.lowercased().contains("space") == true, "\(document.problem ?? "")")
        #expect(try String(contentsOf: file, encoding: .utf8) == "<?php\n", "the file was not touched")
        try await Task.sleep(for: .seconds(2.5))
        #expect(document.failedWrites == 1, "no retry loop")
        // Nothing piles up: every queued write ended (failed), none waits.
        await model.persistence.flush()
        #expect(!model.persistence.writer.isWriting)

        // Room again: the next edit saves, the store writes again.
        try volume.freeFiller()
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "y")
        #expect(await eventually(.seconds(5)) { document.writes == 1 })
        model.persistence.problem = nil
        model.rename(item, to: "after")
        await model.persistence.flush()
        #expect(model.persistence.problem == nil)
        model.fileWatcher?.stop()
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }
}
