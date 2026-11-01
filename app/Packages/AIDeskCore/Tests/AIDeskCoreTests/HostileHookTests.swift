import Foundation
import Testing

@testable import AIDeskCore

/// Phase 17: what a program that forges a hook line can reach. Every value
/// here came through `HookMessage.parse`, as from the socket.
struct HostileHookTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func parsed(sentAt: String = "1800000000", fields: String = "{}") throws -> HookMessage {
        let line = """
            {"v":1,"id":"\(UUID().uuidString)","session":"\(UUID().uuidString)","run":"\(UUID().uuidString)",\
            "provider":"claude","event":"StatusLine","sentAt":\(sentAt),"fields":\(fields)}
            """
        return try HookMessage.parse(Data(line.utf8))
    }

    private var text: UsageText {
        UsageText(
            format: ActivityTimeFormat(calendar: Calendar(identifier: .gregorian), locale: Locale(identifier: "en_GB")))
    }

    @Test func aReportWithoutAPlausibleResetTimeHasNone() throws {
        for value in ["1e300", "-1e300", "1e15", "0"] {
            let message = try parsed(fields: #"{"five_hour_used":"10","five_hour_resets":"\#(value)"}"#)
            let usage = try #require(ProviderUsage(message, sessionTitle: "s"))
            let window = try #require(usage.fiveHour)
            #expect(window.resetsAt == nil, "\(value)")
            #expect(text.resetLine(window, now: now) == "No reset time reported")
        }
    }

    @Test func aLineWithAnImplausibleTimeIsRefused() throws {
        for value in ["1e300", "-1e300", "4200000000", "0"] {
            #expect(throws: HookMessage.Problem.implausibleTime, "\(value)") { try parsed(sentAt: value) }
        }
        #expect(try parsed(sentAt: "1800000000").sentAt == now)
    }

    /// A time that did reach the text or the timeline by another way (an old
    /// message, a test) must not stop the app either.
    @Test func noConversionOfAFarDateStopsTheApp() {
        let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))
        let far = Date(timeIntervalSince1970: 1e300)
        let past = HookMessage(
            id: UUID(), run: run, provider: .claude, event: "StatusLine", sentAt: Date(timeIntervalSince1970: -1e300),
            fields: ["five_hour_used": "10"])
        #expect(text.span(from: now, to: far).hasSuffix("days"))
        if let usage = ProviderUsage(past, sessionTitle: "s") {
            #expect(text.sourceLine(usage, isSessionLive: true, now: now).hasPrefix("Reported"))
        } else {
            Issue.record("no report")
        }
        #expect(MeasuredDuration.between(now, far).value == nil)
    }

    @Test func aTimeAheadOfTheArrivalCountsAsTheArrival() throws {
        let ahead = try parsed(sentAt: "\(now.timeIntervalSince1970 + 3600)")
        #expect(ahead.arrived(at: now).sentAt == now)
        #expect(ahead.arrived(at: now).id == ahead.id)
        let slightly = try parsed(sentAt: "\(now.timeIntervalSince1970 + 30)")
        #expect(slightly.arrived(at: now).sentAt == slightly.sentAt, "a moment ahead is left to `ReportOrder`")
        let earlier = try parsed(sentAt: "\(now.timeIntervalSince1970 - 30)")
        #expect(earlier.arrived(at: now).sentAt == earlier.sentAt)
    }

    @Test func onlyASessionsNameCanBeAReference() {
        for good in [
            "4f3c2a10-0000-4000-8000-000000000001", "019a0000-1111-7222-8333-444455556666", "old-conversation", "a",
            "A_1",
        ] {
            #expect(ProviderSessionRef.isSessionName(good), "\(good)")
        }
        let tooLong = String(repeating: "a", count: 129)
        for bad in [
            "", "-", "--dangerously-skip-permissions", "--settings={}", "-c", "_x", "a b", "a\nb", "a=b", "a/b", "é",
            tooLong,
        ] {
            #expect(!ProviderSessionRef.isSessionName(bad), "\(bad)")
        }
    }
}
