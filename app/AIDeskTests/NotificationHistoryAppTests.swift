import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// The notification history after "Attention" (phase 21, F28): kept across
/// a restart, a click opens the session, a closed one says so, Clear
/// History empties it. No login shell: nothing is launched.
@MainActor
@Suite(.serialized)
final class NotificationHistoryAppTests {
    private let root: URL
    private let database: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "notice-history")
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

    private func notice(_ item: SessionItem, _ title: String, at seconds: TimeInterval) -> SavedNotice {
        SavedNotice(
            session: item.id, title: title, sessionTitle: item.title, project: "shop",
            date: Date(timeIntervalSince1970: 1_800_000_000 + seconds))
    }

    @Test func theHistoryOutlivesARestartOpensItsSessionsAndClears() async throws {
        let first = try launch()
        await first.loadProjects()
        first.addProject(directory: root.path)
        let open = try #require(first.newSession(.claude))
        let closed = try #require(first.newSession(.codex))
        first.remember(notice(open, "Claude Code finished its task", at: 0))
        first.remember(notice(closed, "Codex is waiting for permission", at: 60))
        first.closeTab(closed)
        #expect(
            first.notificationHistory.notices.map(\.title) == [
                "Codex is waiting for permission", "Claude Code finished its task",
            ])
        await first.projects.flush()
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        let notices = second.notificationHistory.notices
        #expect(notices.map(\.session) == [closed.id, open.id])
        #expect(notices.first?.body == "\(closed.title) · shop")
        let closedNotice = try #require(notices.first)
        #expect(second.noticeIsClosed(closedNotice))
        #expect(!second.noticeIsClosed(notices[1]))

        // A click opens the session and closes the popup; the closed tab comes back.
        second.shell.showsNotificationHistory = true
        second.openNotice(closedNotice)
        #expect(!second.shell.showsNotificationHistory)
        #expect(second.activeSession?.id == closed.id)
        #expect(!second.noticeIsClosed(closedNotice))

        second.clearNotificationHistory()
        #expect(second.notificationHistory.isEmpty)
        await second.persistence.flush()
        #expect(try await SQLiteSessionStore(url: database).savedState().notices.isEmpty)
    }

    @Test func onlyTheLastTwentyAreKept() async throws {
        let model = try launch()
        await model.loadProjects()
        model.addProject(directory: root.path)
        let item = try #require(model.newSession(.claude))
        for second in 0..<25 {
            model.remember(notice(item, "Claude Code finished its task \(second)", at: TimeInterval(second)))
        }
        #expect(model.notificationHistory.notices.count == NotificationHistory.limit)
        #expect(model.notificationHistory.notices.first?.title == "Claude Code finished its task 24")
        #expect(model.notificationHistory.notices.last?.title == "Claude Code finished its task 5")
    }
}
