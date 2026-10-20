import Foundation

/// The order of one run's agent reports by when they happened (phase 08):
/// a report older than the newest accepted one is stale.
///
/// Reports are dated by their source (the hook command's clock, or the time
/// the terminal engine read a terminal signal), not by when they arrived, so
/// a hook that was sent before a terminal signal but delivered after it is
/// still older. Both clocks are the Mac's wall clock, which can be set back:
/// - an observation that arrives at an earlier wall time than the last one
///   did says the clock was set back: the earlier times say nothing about
///   the order any more, and it starts again from the new clock;
/// - once the clock was set back, a report dated after it arrived was dated
///   on the earlier clock: its own date is in the future of the new one, so
///   it is ordered by when it arrived instead. Otherwise it would be the
///   newest for as long as the clock was set back, and every later report
///   stale.
public struct ReportOrder: Hashable, Sendable {
    /// When the newest accepted report happened.
    private var latest: Date?
    /// When the newest admitted report arrived, on the wall clock.
    private var latestReceived: Date?
    /// The clock was set back while the run reported.
    private var clockWasSetBack = false
    /// A receive time this much before the last one says the clock was set
    /// back; after that, a report dated this much after it arrived was dated
    /// before.
    public static let clockSetBackTolerance: TimeInterval = 2

    public init() {}

    /// The time a report is ordered by, or nil when it is older than the
    /// newest accepted one (stale). Admitting does not make it the newest:
    /// `accept` does, once the report counts.
    public mutating func admit(occurredAt: Date?, receivedAt: Date) -> Date? {
        if let latestReceived, receivedAt < latestReceived.addingTimeInterval(-Self.clockSetBackTolerance) {
            latest = nil
            self.latestReceived = nil
            clockWasSetBack = true
        }
        var time = occurredAt ?? receivedAt
        if clockWasSetBack, time > receivedAt.addingTimeInterval(Self.clockSetBackTolerance) { time = receivedAt }
        if let latest, time < latest { return nil }
        latestReceived = max(latestReceived ?? receivedAt, receivedAt)
        return time
    }

    /// The report admitted at `time` counts: an older one is stale from now on.
    public mutating func accept(_ time: Date) {
        latest = max(latest ?? time, time)
    }

    /// `admit` and `accept` at once: whether the report is not stale.
    public mutating func acceptIfNewest(occurredAt: Date?, receivedAt: Date) -> Bool {
        guard let time = admit(occurredAt: occurredAt, receivedAt: receivedAt) else { return false }
        accept(time)
        return true
    }
}
