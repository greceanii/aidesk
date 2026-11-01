import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// F12 through the real `aidesk-hook` of the app bundle (phase 16): the user's
/// status line comes out as it would without AIDesk, and only the limits go on.
@MainActor
@Suite(.serialized)
struct UsageTests {
    /// Runs `aidesk-hook <arguments>` with `input`; what it printed and its exit code.
    private func hook(
        _ arguments: [String], input: Data, environment: [String: String] = [:]
    ) async throws -> (out: Data, err: Data, status: Int32) {
        let process = Process()
        process.executableURL = URL(filePath: try #require(AgentHub.bundledHookCommand))
        process.arguments = arguments
        process.environment = environment.merging(["PATH": "/usr/bin:/bin"]) { own, _ in own }
        let (stdin, stdout, stderr) = (Pipe(), Pipe(), Pipe())
        (process.standardInput, process.standardOutput, process.standardError) = (stdin, stdout, stderr)
        try process.run()
        try stdin.fileHandleForWriting.write(contentsOf: input)
        try stdin.fileHandleForWriting.close()
        let out = stdout.fileHandleForReading.readDataToEndOfFile()
        let err = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (out, err, process.terminationStatus)
    }

    private let input = Data(
        #"{"model":{"display_name":"M"},"rate_limits":{"five_hour":{"used_percentage":12,"resets_at":1800003600}}}"#
            .utf8)

    @Test func theUsersStatusLineIsPrintedUnchangedWithItsInputAndItsExitCode() async throws {
        // Bytes a formatter would change: colours, spaces, no last newline.
        let command = #"cat >/dev/null; printf '\033[31m  red  \033[0m\n\ttab'; echo oops >&2; exit 3"#
        let result = try await hook(
            ["claude", "StatusLine"], input: input, environment: ["AIDESK_USER_STATUS_LINE": command])
        #expect(result.out == Data("\u{1B}[31m  red  \u{1B}[0m\n\ttab".utf8))
        #expect(result.err == Data("oops\n".utf8))
        #expect(result.status == 3)
    }

    @Test func theUsersStatusLineGetsTheInputTheCliSent() async throws {
        let result = try await hook(
            ["claude", "StatusLine"], input: input, environment: ["AIDESK_USER_STATUS_LINE": "cat"])
        #expect(result.out == input)
    }

    @Test func withoutAStatusLineOfTheUsersNothingIsPrinted() async throws {
        let result = try await hook(["claude", "StatusLine"], input: input)
        #expect(result.out.isEmpty)
        #expect(result.status == 0)
    }

    @Test func anOrdinaryHookStillRunsNoStatusLineAndPrintsNothing() async throws {
        let result = try await hook(
            ["claude", "Stop"], input: input, environment: ["AIDESK_USER_STATUS_LINE": "echo no"])
        #expect(result.out.isEmpty)
        #expect(result.status == 0)
    }

    /// The numbers stay; a working CLI's repeats do not redraw anything.
    @Test func aReportReachesTheBoardAndTheSameNumbersChangeNothingForAWhile() throws {
        let board = UsageBoard()
        let model = AppModel()
        let root = FileManager.default.temporaryDirectory.appending(path: "aidesk-usage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let project = model.projects.add(directory: root.path)
        let item = try #require(
            model.addRecord(title: "Checkout", provider: .claude, in: project.id, visibility: .hidden))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func message(_ used: String, at time: Date) -> HookMessage {
            HookMessage(
                id: UUID(), run: item.run, provider: .claude, event: "StatusLine", sentAt: time,
                fields: ["five_hour_used": used])
        }
        let later = now.addingTimeInterval(60)
        board.receive(message("10", at: now), from: item, now: later)
        #expect(board.reports[.claude]?.fiveHour?.usedPercent == 10)
        #expect(board.reports[.claude]?.sessionTitle == "Checkout")
        board.receive(message("10", at: now.addingTimeInterval(5)), from: item, now: later)
        #expect(board.reports[.claude]?.reportedAt == now, "the same numbers within the quiet interval")
        board.receive(message("11", at: now.addingTimeInterval(6)), from: item, now: later)
        #expect(board.reports[.claude]?.fiveHour?.usedPercent == 11)
        board.receive(message("9", at: now), from: item, now: later)
        #expect(board.reports[.claude]?.fiveHour?.usedPercent == 11, "an older report never replaces a newer one")
        #expect(board.reports[.codex] == nil)

        // The clock was an hour ahead and has been set back: the report dated
        // then no longer keeps out the ones that follow.
        let ahead = later.addingTimeInterval(3600)
        board.receive(message("20", at: ahead), from: item, now: ahead)
        let setBack = later.addingTimeInterval(1)
        board.receive(message("21", at: setBack), from: item, now: setBack)
        #expect(board.reports[.claude]?.fiveHour?.usedPercent == 21)
        #expect(board.reports[.claude]?.reportedAt == setBack)
    }

    @Test func theColumnsHeightsStayInRange() {
        let open = IslandLayout.sideColumnHeights(height: 700, usage: 320, isFolded: false)
        #expect(open.usage == 320)
        #expect(open.panel + open.usage + DesignTokens.islandGap == 700)
        #expect(
            IslandLayout.sideColumnHeights(height: 700, usage: 9000, isFolded: false).panel
                == IslandLayout.sidePanelMinimum)
        #expect(
            IslandLayout.sideColumnHeights(height: 700, usage: 0, isFolded: false).usage == IslandLayout.usageMinimum)
        #expect(IslandLayout.sideColumnHeights(height: 700, usage: 320, isFolded: true).usage == DesignTokens.barHeight)
        #expect(IslandLayout.usageHeight(height: 700, from: 320, by: 20) == 300)
    }

    @Test func theLogosAreInTheAssetCatalog() {
        #expect(NSImage(named: "AgentClaude") != nil)
        #expect(NSImage(named: "AgentCodex") != nil)
    }
}
