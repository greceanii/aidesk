import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// "Codex — Full Access" (phase 21, F31): only the tab the user started so,
/// across a restart; Cmd+T from it and every other agent start as before.
/// No login shell: nothing is launched, only the requests are read.
@MainActor
@Suite(.serialized)
final class FullAccessTests {
    private let root: URL
    private let database: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "full-access")
        database = root.appending(path: "data/metadata.sqlite")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func launch() throws -> AppModel {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: database))
        model.shell.isWindowOpen = true
        return model
    }

    @Test func onlyTheTabStartedSoHasFullAccessAndKeepsItAfterARestart() async throws {
        let first = try launch()
        await first.loadProjects()
        first.addProject(directory: root.path)
        let full = try #require(first.newSession(.codex, fullAccess: true))
        let plain = try #require(first.newSession(.codex))
        let claude = try #require(first.newSession(.claude, fullAccess: true))
        #expect(full.fullAccess && !plain.fullAccess && !claude.fullAccess)
        #expect(first.request(for: full).fullAccess)
        #expect(!first.request(for: plain).fullAccess)
        #expect(!first.request(for: claude).fullAccess)
        await first.projects.flush()
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        let restored = try #require(second.session(full.id))
        #expect(restored.fullAccess)
        // The resume of the tab keeps it.
        #expect(second.request(for: restored, resume: ProviderSessionRef(provider: .codex, value: "abc")).fullAccess)
        #expect(second.session(plain.id)?.fullAccess == false)
        #expect(second.session(claude.id)?.fullAccess == false)
        // Deleted, it leaves the saved list.
        #expect(second.delete(restored))
        await second.persistence.flush()
        #expect(try await SQLiteSessionStore(url: database).savedState().fullAccess.isEmpty)
    }
}
