import Foundation
import Testing

@testable import AIDeskCore

/// Phase 17: what a program that forges a hook line can reach. Every value
/// here came through `HookMessage.parse`, as from the socket.
@Suite(.disabled("SEC-02 waits for the user's decision; each of these stops the test process"))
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

    @Test func aFarFutureResetDoesNotStopTheApp() throws {
        let message = try parsed(fields: #"{"five_hour_used":"10","five_hour_resets":"1e300"}"#)
        let usage = try #require(ProviderUsage(message, sessionTitle: "s"))
        let window = try #require(usage.fiveHour)
        _ = text.resetLine(window, now: now)
    }

    @Test func aFarPastReportDoesNotStopTheApp() throws {
        let message = try parsed(sentAt: "-1e300", fields: #"{"five_hour_used":"10"}"#)
        let usage = try #require(ProviderUsage(message, sessionTitle: "s"))
        _ = text.sourceLine(usage, isSessionLive: true, now: now)
    }

    @Test func aFarFutureEventDoesNotStopTheTimeline() throws {
        let message = try parsed(sentAt: "1e300")
        _ = MeasuredDuration.between(now, message.sentAt)
    }
}
