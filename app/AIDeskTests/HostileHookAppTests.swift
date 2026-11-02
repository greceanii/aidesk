import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// Phase 17: a forged hook line, as it comes out of `HookMessage.parse`, in
/// the app. Fixture runs, a database in a temporary directory, never a CLI.
@MainActor
@Suite(.serialized)
final class HostileHookAppTests {
    private let root: URL
    private let paths: AppPaths
    private let folder: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-hostile-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        folder = root.appending(path: "project", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func launch() throws -> AppModel {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths, time: SystemTimeSource())
        model.shell.isWindowOpen = true
        return model
    }

    private func agent(_ model: AppModel, in project: ProjectID) throws -> SessionItem {
        let folder = folder.path
        return try model.addResolvedSession(title: "Claude", in: project, provider: .claude) { run in
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture("silent.sh")],
                workingDirectory: folder, environment: FixtureLaunch.environment(for: run))
        }
    }

    private func forged(
        _ item: SessionItem, _ event: String, sentAt: String, fields: String = "{}"
    ) throws -> HookMessage {
        let line = """
            {"v":1,"id":"\(UUID().uuidString)","session":"\(item.run.session)","run":"\(item.run.run)",\
            "provider":"claude","event":"\(event)","sentAt":\(sentAt),"fields":\(fields)}
            """
        return try HookMessage.parse(Data(line.utf8))
    }

    /// SEC-02 and SEC-07: the latest date a line may have.
    @Test func aForgedFutureEventLeavesTheStatusTheTimelineAndTheNextLaunchWorking() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: folder.path).id
        let item = try agent(model, in: project)
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        #expect(throws: HookMessage.Problem.implausibleTime) { try forged(item, "Stop", sentAt: "1e300") }
        model.receiveHook(try forged(item, "Stop", sentAt: "4102444800"))
        #expect(item.agentStatus.state == .taskCompleted)
        // A real report, right after: not older than the forged one.
        model.receiveHook(try forged(item, "UserPromptSubmit", sentAt: "\(Date().timeIntervalSince1970 + 1)"))
        #expect(item.agentStatus.state == .working, "the forged date froze the status")
        model.runtime.write(Array("bye\r".utf8), to: item.run)
        #expect(await eventually(.seconds(10)) { !item.isLive && item.recorder == nil })
        await model.finishSavingForQuit()

        let next = try launch()
        await next.loadProjects()
        let events = try await next.persistence.store.events(of: item.id, after: nil, limit: 50)
        let hook = try #require(events.first { $0.metadata["event"] == "Stop" })
        #expect(hook.occurredAt.timeIntervalSinceNow < 60)
        let timeline = SessionTimelineModel(session: item.id)
        await timeline.load(from: next.persistence.store)
        #expect(timeline.problem == nil)
    }

    /// SEC-03: a real one is still taken after the forged one was ignored.
    @Test func aForgedSessionNameIsNotKeptForResume() async throws {
        let model = try launch()
        await model.loadProjects()
        let project = model.addProject(directory: folder.path).id
        let item = try agent(model, in: project)
        let terminal = try #require(model.runtime.terminal(for: item.run))
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        let flag = "--dangerously-skip-permissions"
        let line = try forged(
            item, "SessionStart", sentAt: "\(Date().timeIntervalSince1970)", fields: #"{"session_id":"\#(flag)"}"#)
        model.receiveHook(line)
        #expect(item.providerSessionRef?.value != flag)
        #expect(model.hub.refused == 1, "a name that cannot be used is said")
        let real = "4f3c2a10-0000-4000-8000-000000000001"
        model.receiveHook(
            try forged(
                item, "SessionStart", sentAt: "\(Date().timeIntervalSince1970 + 1)",
                fields: #"{"session_id":"\#(real)"}"#))
        await model.persistence.flush()
        let events = try await model.persistence.store.events(of: item.id, after: nil, limit: 50)
        #expect(!events.contains { $0.metadata.values.contains(flag) }, "the forged name was kept in the log")
        #expect(item.providerSessionRef?.value == real)
        #expect(model.hub.refused == 1)
        model.runtime.write(Array("bye\r".utf8), to: item.run)
        #expect(await eventually(.seconds(10)) { !item.isLive && item.recorder == nil })
        await model.finishSavingForQuit()
    }
}
