import Foundation
import Testing

@testable import AIDeskCore

struct ProviderUsageTests {
    private let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private var text: UsageText {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Chisinau") ?? .gmt
        return UsageText(format: ActivityTimeFormat(calendar: calendar, locale: Locale(identifier: "en_GB")))
    }

    private func message(_ fields: [String: String], at sentAt: Date? = nil) -> HookMessage {
        HookMessage(
            id: UUID(), run: run, provider: .claude, event: "StatusLine", sentAt: sentAt ?? now, fields: fields)
    }

    @Test func claudeStatusLineInputGivesOnlyTheLimits() throws {
        let input = #"""
            {"model":{"display_name":"secret"},"cwd":"/secret","cost":{"total_cost_usd":3},
             "rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1800003600},
             "seven_day":{"used_percentage":41,"resets_at":1800400000}}}
            """#
        let fields = HookWire.claudeUsage(statusLineInput: Data(input.utf8))
        #expect(
            fields == [
                "five_hour_used": "23.5", "five_hour_resets": "1800003600", "week_used": "41",
                "week_resets": "1800400000",
            ])
    }

    @Test func aStatusLineInputWithoutLimitsGivesNothing() {
        #expect(HookWire.claudeUsage(statusLineInput: Data(#"{"model":{}}"#.utf8)).isEmpty)
        #expect(HookWire.claudeUsage(statusLineInput: Data("not json".utf8)).isEmpty)
    }

    private func codexLine(_ limits: String, type: String = "token_count") -> String {
        #"{"timestamp":"2026-10-30T12:00:00.500Z","type":"event_msg","payload":{"type":"\#(type)","rate_limits":\#(limits)}}"#
    }

    @Test func codexTakesTheLastReportAndTellsTheWindowsByTheirMinutes() throws {
        let older = codexLine(
            #"{"limit_id":"codex","primary":{"used_percent":1.0,"window_minutes":300,"resets_at":1}}"#)
        let last = codexLine(
            #"{"limit_id":"codex","primary":{"used_percent":30.0,"window_minutes":10080,"resets_at":1800400000},"#
                + #""secondary":{"used_percent":12.0,"window_minutes":300,"resets_at":1800003600}}"#)
        let tail = [older, last, #"{"type":"response_item","payload":{"type":"message"}}"#, ""]
            .joined(separator: "\n")
        let fields = HookWire.codexUsage(rolloutTail: Data(tail.utf8))
        #expect(fields["five_hour_used"] == "12")
        #expect(fields["week_used"] == "30")
        #expect(fields["week_resets"] == "1800400000")
        #expect(Double(try #require(fields["usage_at"])) == 1_793_361_600.5)
    }

    @Test func codexIgnoresOtherLimitsAndWordsInAMessage() {
        let other = codexLine(
            #"{"limit_id":"codex_other","primary":{"used_percent":99.0,"window_minutes":300,"resets_at":1}}"#)
        let quoted = codexLine(#"{"primary":{"used_percent":99.0,"window_minutes":300}}"#, type: "user_message")
        let null = codexLine("null")
        #expect(HookWire.codexUsage(rolloutTail: Data([other, quoted, null].joined(separator: "\n").utf8)).isEmpty)
    }

    @Test func aMessageBecomesAReportKeepingAWindowItDoesNotMention() throws {
        let first = try #require(
            ProviderUsage(message(["five_hour_used": "42.4", "five_hour_resets": "1800003600"]), sessionTitle: "A"))
        #expect(first.fiveHour == UsageWindow(usedPercent: 42, resetsAt: Date(timeIntervalSince1970: 1_800_003_600)))
        #expect(first.week == nil, "a dash in the tile, not 0%")
        let second = try #require(ProviderUsage(message(["week_used": "130"]), sessionTitle: "B"))
        let merged = second.merged(after: first)
        #expect(merged.fiveHour == first.fiveHour)
        #expect(merged.week?.usedPercent == 100)
        #expect(merged.sessionTitle == "B")
        #expect(ProviderUsage(message(["tool_name": "Bash"]), sessionTitle: "A") == nil)
    }

    /// A level is never reached before the CLI reports it.
    @Test(arguments: [
        ("79.5", 79, UsageWindow.Level.normal), ("94.5", 94, .high), ("99.5", 99, .critical), ("100", 100, .limit),
        ("-3", 0, .normal),
    ])
    func aFractionIsRoundedDown(used: String, percent: Int, level: UsageWindow.Level) throws {
        let report = try #require(ProviderUsage(message(["week_used": used]), sessionTitle: "A"))
        #expect(report.week?.usedPercent == percent)
        #expect(report.week?.level == level)
    }

    @Test func aSessionFileSaysWhenItsReportWasMade() throws {
        let report = try #require(
            ProviderUsage(message(["week_used": "1", "usage_at": "1700000000"]), sessionTitle: "A"))
        #expect(report.reportedAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test(arguments: [
        (0, UsageWindow.Level.normal, String?.none), (79, .normal, nil), (80, .high, "high"), (94, .high, "high"),
        (95, .critical, "critical"), (99, .critical, "critical"), (100, .limit, "limit"),
    ])
    func theLevelsAreThoseOfTheBoard(percent: Int, level: UsageWindow.Level, word: String?) {
        let window = UsageWindow(usedPercent: percent, resetsAt: nil)
        #expect(window.level == level)
        #expect(window.level.word == word)
    }

    @Test func theResetLineSaysWhenAndHowLong() {
        func line(_ seconds: TimeInterval) -> String {
            text.resetLine(UsageWindow(usedPercent: 1, resetsAt: now.addingTimeInterval(seconds)), now: now)
        }
        // 1 800 000 000 is a Friday, 15 Jan 2027, 10:00 in Chisinau.
        #expect(line(3 * 3600 + 18 * 60 + 30) == "13:18 · 3 h 18 min")
        #expect(line(42 * 60) == "10:42 · 42 min")
        #expect(line(3600) == "11:00 · 1 h")
        #expect(line(30) == "10:00 · under a minute")
        #expect(line(2 * 24 * 3600) == "Sun 10:00 · 2 days")
        #expect(line(-1800) == "Was reset 09:30")
        #expect(
            text.resetLine(UsageWindow(usedPercent: 1, resetsAt: nil), now: now) == "No reset time reported")
    }

    @Test func theSourceSaysWhenAndFromWhichSession() throws {
        let report = ProviderUsage(
            fiveHour: nil, week: nil, reportedAt: now, session: run.session, sessionTitle: "Checkout totals")
        #expect(
            text.sourceLine(report, isSessionLive: true, now: now.addingTimeInterval(60))
                == "Reported 10:00:00 · Checkout totals")
        #expect(
            text.sourceLine(report, isSessionLive: false, now: now.addingTimeInterval(3 * 3600 + 5))
                == "Reported 3 h ago · Checkout totals, closed")
        #expect(
            text.sourceLine(report, isSessionLive: false, now: now.addingTimeInterval(25 * 3600))
                == "Reported 1 day ago · Checkout totals, closed")
    }

    @Test func aFoldedIslandShowsTheHigherWindowWhoseResetHasNotPassed() {
        let passed = UsageWindow(usedPercent: 90, resetsAt: now.addingTimeInterval(-1))
        let open = UsageWindow(usedPercent: 30, resetsAt: now.addingTimeInterval(60))
        let report = ProviderUsage(
            fiveHour: passed, week: open, reportedAt: now, session: run.session, sessionTitle: "A")
        #expect(report.higherWindow(at: now) == open)
    }

    @Test func theUsersGlobalStatusLineIsReadAndAProjectsIsNot() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "aidesk-usage-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let folder = home.appending(path: ".claude")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(ClaudeAdapter.userStatusLine(environment: ["HOME": home.path]).command == nil)
        try Data(#"{"statusLine":{"type":"command","command":"echo mine","padding":2},"apiKeyHelper":"x"}"#.utf8)
            .write(to: folder.appending(path: "settings.json"))
        let line = ClaudeAdapter.userStatusLine(environment: ["HOME": home.path])
        #expect(line.command == "echo mine")
        let json = try #require(
            JSONSerialization.jsonObject(with: Data(ClaudeAdapter.settingsJSON(userStatusLine: line).utf8))
                as? [String: Any])
        let statusLine = try #require(json["statusLine"] as? [String: Any])
        #expect(statusLine["padding"] as? Double == 2, "the user's other settings stay")
        #expect(statusLine["command"] as? String == "\"$AIDESK_HOOK\" claude StatusLine")
        #expect(json["apiKeyHelper"] == nil)
        let elsewhere = ClaudeAdapter.userStatusLine(environment: [
            "HOME": "/nowhere", "CLAUDE_CONFIG_DIR": folder.path,
        ])
        #expect(elsewhere.command == "echo mine")
    }

    @Test func aLaunchPassesTheUsersCommandOnlyThroughItsVariable() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "aidesk-usage-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(
            at: home.appending(path: ".claude"), withIntermediateDirectories: true)
        try Data(#"{"statusLine":{"type":"command","command":"echo secret-path"}}"#.utf8)
            .write(to: home.appending(path: ".claude/settings.json"))
        let additions = await ClaudeAdapter().launchAdditions(
            for: run,
            context: LaunchContext(
                executable: "/bin/claude", workingDirectory: "/tmp", environment: ["HOME": home.path],
                hooks: HookEndpoint(command: "/hook", socket: "/socket")))
        #expect(additions.environment[HookWire.userStatusLineVariable] == "echo secret-path")
        #expect(!additions.arguments.joined().contains("secret-path"))
    }
}
