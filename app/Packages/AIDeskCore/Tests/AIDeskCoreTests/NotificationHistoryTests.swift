import AIDeskCore
import Foundation
import Testing

/// The last notifications (phase 21, F28) and the Markdown view modes (F32).
struct NotificationHistoryTests {
    private let session = SessionID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)

    private func notice(_ number: Int) -> SavedNotice {
        SavedNotice(
            session: session, title: "Codex finished", sessionTitle: "Task \(number)", project: "shop",
            date: Date(timeIntervalSince1970: 1_800_000_000 + Double(number)))
    }

    @Test func theNewestComesFirstAndOnlyTwentyAreKept() {
        var history = NotificationHistory()
        for number in 1...23 { history.record(notice(number)) }
        #expect(history.notices.count == NotificationHistory.limit)
        #expect(history.notices.first?.sessionTitle == "Task 23")
        #expect(history.notices.last?.sessionTitle == "Task 4")
        #expect(NotificationHistory((1...30).map(notice)).notices.count == 20)
        history.clear()
        #expect(history.isEmpty)
    }

    @Test func theBodyIsWhatTheNotificationShowed() {
        #expect(notice(1).body == "Task 1 · shop")
    }

    @Test func aMarkdownFileOpensInSplitUntilTheUserChooses() {
        var modes = MarkdownModes()
        #expect(modes.mode(for: "/p/README.md") == .split)
        let first = modes.set(.preview, for: "/p/README.md")
        let again = modes.set(.preview, for: "/p/README.md")
        #expect(first && !again)
        #expect(modes.mode(for: "/p/README.md") == .preview)
        modes.set(.code, for: "/p/docs/a.md")
        modes.set(.split, for: "/p/README.md")
        #expect(modes.saved.map(\.path) == ["/p/docs/a.md", "/p/README.md"])
    }

    @Test func theOldestChoicesAreForgottenPastTheLimit() {
        var modes = MarkdownModes()
        for number in 0...MarkdownModes.limit { modes.set(.preview, for: "/p/\(number).md") }
        #expect(modes.saved.count == MarkdownModes.limit)
        #expect(modes.mode(for: "/p/0.md") == .split)
        #expect(modes.mode(for: "/p/1.md") == .preview)
        let duplicated = MarkdownModes([
            SavedMarkdownMode(path: "/a.md", mode: .code), SavedMarkdownMode(path: "/a.md", mode: .preview),
        ])
        #expect(duplicated.saved == [SavedMarkdownMode(path: "/a.md", mode: .preview)])
    }

    @Test func markdownIsKnownByItsExtension() {
        #expect(MarkdownViewMode.isMarkdown("/p/README.md"))
        #expect(MarkdownViewMode.isMarkdown("/p/notes.MARKDOWN"))
        #expect(!MarkdownViewMode.isMarkdown("/p/main.swift"))
        #expect(!MarkdownViewMode.isMarkdown("/p/md"))
    }
}
