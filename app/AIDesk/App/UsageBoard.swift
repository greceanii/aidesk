import AIDeskCore
import Foundation
import Observation

/// The limits the CLIs of this launch reported (phase 16, F12). Fed only by
/// hook messages of AIDesk's own live sessions; never stored, so "nothing yet"
/// is true after a launch. A report of the same numbers within `quietInterval`
/// changes nothing: a working Claude Code renders its status line many times a
/// minute.
@MainActor
@Observable
final class UsageBoard {
    private(set) var reports: [SessionProvider: ProviderUsage] = [:]

    static let quietInterval: TimeInterval = 30

    func receive(_ message: HookMessage, from item: SessionItem, now: Date) {
        guard let report = ProviderUsage(message, sessionTitle: item.title) else { return }
        let earlier = reports[message.provider]
        // Only a moment already past can order reports: one dated ahead, by a
        // clock since set back, would keep out every report until that moment.
        let dated = earlier.flatMap { $0.reportedAt <= now ? $0 : nil }
        // A session file's last report may be older than another session's.
        if let dated, report.reportedAt < dated.reportedAt { return }
        let merged = report.merged(after: earlier)
        if let dated, merged.hasSameValues(as: dated),
            report.reportedAt.timeIntervalSince(dated.reportedAt) < Self.quietInterval
        {
            return
        }
        reports[message.provider] = merged
    }

    /// For tests and pictures.
    func set(_ report: ProviderUsage?, for provider: SessionProvider) {
        reports[provider] = report
    }
}
