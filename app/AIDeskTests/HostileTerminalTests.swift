import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// Phase 17: a program that prints what a malicious one would, in a real
/// terminal view, with what it gets back kept in a temporary folder.
@MainActor
@Suite(.serialized)
final class HostileTerminalTests {
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-t-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @Test func nothingAProgramPrintsComesBackAsInputOrReachesTheClipboard() async throws {
        let model = AppModel()
        let project = model.projects.add(directory: root.path)
        let out = root.path
        let clipboard = NSPasteboard.general.changeCount
        let started = ContinuousClock.now
        let item = try model.addResolvedSession(title: "Hostile", in: project.id, provider: .shell) { run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture("hostile/escape-sequences.sh"), out],
                workingDirectory: out, environment: FixtureLaunch.environment(for: run))
        }
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(
            await eventually(.seconds(30)) { terminal.text.contains("HOSTILE-DONE") },
            "shows: \(terminal.text.suffix(200))")
        #expect(started.duration(to: .now) < .seconds(30))

        let bytes = try Data(contentsOf: root.appending(path: "responses"))
        let answered = String(decoding: bytes, as: UTF8.self)
        // The control: the device report is always answered, so an empty file
        // would say the fixture read nothing, not that the terminal is safe.
        #expect(answered.contains("\u{1B}["), "the fixture read no answers")
        #expect(!answered.contains("INJECT"), "the terminal echoed what the program printed")
        #expect(!answered.contains("\r") && !answered.contains("\n"), "an answer pressed Enter")
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "title-ran").path))
        #expect(NSPasteboard.general.changeCount == clipboard, "the program changed the clipboard")
        #expect(item.title.unicodeScalars.count <= 200)
        await model.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }
}

/// Phase 17: a link in a project that points outside it.
@MainActor
@Suite(.serialized)
struct HostileLinkTests {
    /// SEC-05: nothing is written until the user says Edit Anyway.
    @Test func aLinkOutsideTheProjectIsReadOnlyUntilTheUserSaysSo() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appending(path: "project", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let outside = root.appending(path: "outside.txt")
        try "secret\n".write(to: outside, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: project.appending(path: "notes.txt"), withDestinationURL: outside)
        let canonical = try #require(LocalFileWorkspace.canonicalPath(project.path))
        let files = LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical)
        let store = DocumentStore()
        let document = store.open(canonical + "/notes.txt", in: files)
        #expect(await eventually { document.content == .text })
        #expect(document.leadsOutsideTheProject)
        #expect(!document.isEditable)
        #expect(document.readOnlyReason?.contains("outside the project") == true)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "changed ")
        _ = await document.save()
        #expect(try String(contentsOf: outside, encoding: .utf8) == "secret\n", "a guarded link was written")

        document.allowsEditingOutsideTheProject = true
        #expect(document.isEditable)
        _ = await document.save()
        #expect(try String(contentsOf: outside, encoding: .utf8) == "changed secret\n")
        #expect(
            (try FileManager.default.destinationOfSymbolicLink(atPath: project.appending(path: "notes.txt").path))
                == outside.path, "the link stays a link")
    }

    @Test func aLinkInsideTheProjectStaysEditable() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-l-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let target = root.appending(path: "shared.txt")
        try "shared\n".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: root.appending(path: "link.txt"), withDestinationURL: target)
        let canonical = try #require(LocalFileWorkspace.canonicalPath(root.path))
        let store = DocumentStore()
        let document = store.open(
            canonical + "/link.txt", in: LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: canonical))
        #expect(await eventually { document.content == .text })
        #expect(!document.leadsOutsideTheProject)
        #expect(document.isEditable)
    }
}
