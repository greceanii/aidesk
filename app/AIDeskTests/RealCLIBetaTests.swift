import AIDeskCore
import AIDeskStore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// Phase 11.8 with the real Claude Code and Codex (the first beta day's
/// F1–F4), through the app's own path as `RealCLIResumeTests` does. Off
/// unless `AIDESK_REAL_CLI_BETA=1` reaches the test process (`Scripts/test.sh
/// cli-beta`).
///
/// - Codex: an image pasted with Cmd+V reaches its prompt (F2); no request.
/// - Claude: the same paste (F2), cleared again; then one short paid turn
///   that starts a background command (F3: the session stays working, no
///   notice, until the command wakes it for a second short turn) and prints
///   a Markdown link (F1: an OSC 8 hyperlink in the output). The run is
///   recorded; its recording (fixture output only) is kept in
///   `validation/11-beta-acceptance/raw/cli/` for the CPU replay (F4).
///
/// Both CLIs read the image from the system clipboard themselves, so the
/// test puts a fixture image there and gives the user's clipboard back
/// afterwards; its content is never read into the report.
@MainActor
@Suite(.serialized, .enabled(if: RealCLIBeta.enabled, "set AIDESK_REAL_CLI_BETA=1"))
struct RealCLIBetaTests {
    @Test func codexAttachesAPastedImage() async throws {
        let session = try await RealCLIBeta.start(
            .codex, kittyFlags: 7, arguments: ["-c", "projects={\"\(RealCLI.fixture)\"={trust_level=\"trusted\"}}"])
        defer { session.close() }
        try await RealCLIBeta.pasteImageAndClear(
            session, attached: { $0.contains("[Image #") || $0.contains("[image ") })
        await session.stop()
    }

    @Test func claudeLinksImagesAndBackgroundWork() async throws {
        let readme = URL(filePath: RealCLI.fixture).appending(path: "README.md")
        try "# Fixture\n".write(to: readme, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: readme) }
        let session = try await RealCLIBeta.start(
            .claude, kittyFlags: 5, arguments: ["--permission-mode", "default", "--allowedTools", "Bash(sleep:*)"])
        defer { session.close() }
        try await RealCLIBeta.pasteImageAndClear(session, attached: { $0.contains("[Image #1]") })

        let (model, item, terminal) = (session.model, session.item, session.terminal)
        let prompt =
            "Use the Bash tool with run_in_background set to true to run exactly: sleep 20 "
            + "Do not wait for it and do not check on it. Then reply with exactly one line: "
            + "the Markdown link [README](README.md) followed by the word STARTED."
        model.runtime.write(Array(prompt.utf8), to: item.run)
        #expect(await eventually { RealCLI.screen(terminal).contains("STARTED.") }, "the prompt was not typed")
        try await Task.sleep(for: .milliseconds(700))
        model.runtime.write([13], to: item.run)
        let clock = ContinuousClock()
        let asked = clock.now

        // F3: the turn ends with the command still running.
        let paused = await eventually(.seconds(180)) { item.agentStatus.detail == .background }
        RealCLIBeta.save(terminal, "claude-1-background")
        RealCLIBeta.note("background after \(clock.now - asked): \(item.agentDescription ?? "-")")
        #expect(paused, "the session did not say its background work goes on")
        #expect(item.agentStatus.state == .working)
        try await Task.sleep(for: .seconds(1))
        #expect(model.attention.item(for: item.id) == nil, "a paused session asked for attention")
        #expect(session.notifier.posted.isEmpty, "a paused session posted a notice")

        // The command ends and wakes the agent; its turn finishes.
        let finished = await eventually(.seconds(180)) { item.agentStatus.state == .taskCompleted }
        try await Task.sleep(for: .seconds(2))
        RealCLIBeta.save(terminal, "claude-2-finished")
        RealCLIBeta.note("finished after \(clock.now - asked); notices \(session.notifier.posted.map(\.title))")
        #expect(finished, "the woken turn did not finish")
        let stops = item.agentEvents.filter { $0.metadata["event"] == "Stop" }.map {
            $0.metadata["background_tasks"] ?? "-"
        }
        RealCLIBeta.note("Stop hooks, background tasks: \(stops)")

        let outcome = await model.runtime.stop(item.run, mode: .graceful(timeout: .seconds(8), then: .standard))
        #expect(outcome.lifecycle.exitCode == 0)
        #expect(await eventually { !item.isLive })
        await session.stop()

        // F1 and F4: the recorded output.
        let recording = try RealCLIBeta.keepRecording(session)
        RealCLIBeta.note(
            "recorded \(recording.bytes) bytes in \(recording.records) records over \(recording.seconds) s; "
                + "OSC 8 hyperlinks \(recording.hyperlinks)")
        #expect(recording.hyperlinks > 0, "Claude printed no OSC 8 link")
    }
}

@MainActor
enum RealCLIBeta {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.environment["AIDESK_REAL_CLI_BETA"] == "1" }

    static var raw: URL {
        let directory = FixturePaths.appDirectory.deletingLastPathComponent()
            .appending(path: "validation/11-beta-acceptance/raw/cli")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @MainActor
    final class Session {
        let root: URL
        let paths: AppPaths
        let model: AppModel
        let item: SessionItem
        let terminal: RunTerminal
        let window: TestWindow
        let notifier: RecordingAttentionNotifier

        init(
            root: URL, paths: AppPaths, model: AppModel, item: SessionItem, terminal: RunTerminal, window: TestWindow,
            notifier: RecordingAttentionNotifier
        ) {
            self.root = root
            self.paths = paths
            self.model = model
            self.item = item
            self.terminal = terminal
            self.window = window
            self.notifier = notifier
        }

        func stop() async {
            await model.stopAll(mode: .forced(.standard))
            await model.finishSavingForQuit()
            model.hub.stop()
        }

        func close() {
            window.close()
            try? FileManager.default.removeItem(at: root)
        }
    }

    static func start(_ provider: SessionProvider, kittyFlags: Int, arguments: [String]) async throws -> Session {
        let root = URL(filePath: "/tmp/aidesk-beta-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: RealCLI.fixture, withIntermediateDirectories: true)
        let paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        let notifier = RecordingAttentionNotifier()
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell.current(), homeDirectory: NSHomeDirectory(),
                appEnvironment: RealCLI.finderEnvironment,
                lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales())),
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths, notifier: notifier,
            agentEventsRoot: root)
        model.launchAdditions = RealCLI.withoutUpdates
        model.shell.isWindowOpen = true
        await model.loadProjects()
        let project = model.addProject(directory: RealCLI.fixture)
        let item = try #require(model.newSession(provider, in: project.id, arguments: arguments))
        #expect(await eventually(.seconds(30)) { model.runtime.terminal(for: item.run) != nil })
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(item.hooks == .attached)
        let window = TestWindow(size: NSSize(width: 1100, height: 700))
        window.show(terminal)
        #expect(await eventually(.seconds(40)) { terminal.view.keyboardEnhancementFlags.rawValue == kittyFlags })
        try await Task.sleep(for: .seconds(2))
        return Session(
            root: root, paths: paths, model: model, item: item, terminal: terminal, window: window, notifier: notifier)
    }

    /// F2: Cmd+V with the fixture image alone on the clipboard; the CLI shows
    /// it in its prompt, and Ctrl+C clears the prompt again (nothing is sent).
    static func pasteImageAndClear(_ session: Session, attached: (String) -> Bool) async throws {
        let provider = session.item.provider.rawValue
        let image = try #require(NSImage(contentsOf: URL(filePath: FixturePaths.fixture("red-square.png"))))
        let clipboard = ClipboardBackup(.general)
        defer { clipboard.restore() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        #expect(ClipboardImage.isImageOnly(.general))
        #expect(session.terminal.view.pastesImagesWithControlV)
        session.terminal.view.paste(self)
        let shown = await eventually(.seconds(15)) { attached(RealCLI.screen(session.terminal)) }
        save(session.terminal, "\(provider)-0-image")
        #expect(shown, "\(provider) did not attach the pasted image")
        note("\(provider): image attached \(shown)")
        let interrupt = ControlKeyNormalizer.encoding(
            letter: "c", shift: false, alt: false, flags: session.terminal.view.keyboardEnhancementFlags)
        session.model.runtime.write(interrupt, to: session.item.run)
        let cleared = await eventually(.seconds(10)) { !attached(RealCLI.screen(session.terminal)) }
        #expect(cleared, "Ctrl+C did not clear the prompt")
        try await Task.sleep(for: .seconds(1))
    }

    struct Recording {
        let bytes: Int
        let records: Int
        let seconds: Double
        let hyperlinks: Int
    }

    /// Copies the run's recording segments to `raw/cli/claude-beta/` and
    /// measures them: output bytes, records, the span and the OSC 8 links.
    static func keepRecording(_ session: Session) throws -> Recording {
        let source = session.paths.transcriptDirectory(for: session.item.run)
        let target = raw.appending(path: "claude-beta", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: source, to: target)
        var output = Data()
        var times: [Date] = []
        let files = try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.contains(TranscriptFormat.fileExtension) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in files {
            var data = try Data(contentsOf: file)
            if file.lastPathComponent.hasSuffix(TranscriptFormat.compressedSuffix) {
                data = try TranscriptFormat.decompress(data)
            }
            for case .output(let bytes, let at) in try TranscriptFormat.decode(data).records {
                output.append(bytes)
                times.append(at)
            }
        }
        let span = times.last.map { last in times.first.map { last.timeIntervalSince($0) } ?? 0 } ?? 0
        let hyperlinks = output.ranges(of: Data("\u{1B}]8;".utf8)).count / 2
        return Recording(
            bytes: output.count, records: times.count, seconds: (span * 10).rounded() / 10, hyperlinks: hyperlinks)
    }

    static func save(_ terminal: RunTerminal, _ step: String) {
        try? RealCLI.screen(terminal).write(to: raw.appending(path: "\(step).txt"), atomically: true, encoding: .utf8)
    }

    static func note(_ text: String) {
        print("REAL-CLI-BETA: \(text)")
    }
}

/// The user's clipboard, kept while a test puts its fixture image there and
/// written back after; never read into the report.
@MainActor
struct ClipboardBackup {
    private let pasteboard: NSPasteboard
    private let items: [[(NSPasteboard.PasteboardType, Data)]]

    init(_ pasteboard: NSPasteboard) {
        self.pasteboard = pasteboard
        items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    func restore() {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        pasteboard.writeObjects(
            items.map { types in
                let item = NSPasteboardItem()
                for (type, data) in types { item.setData(data, forType: type) }
                return item
            })
    }
}
