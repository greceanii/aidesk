import Foundation

/// One window of a provider's limit, as a CLI reported it (phase 16, F12).
public struct UsageWindow: Hashable, Sendable {
    public let usedPercent: Int
    public let resetsAt: Date?

    public init(usedPercent: Int, resetsAt: Date?) {
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
    }

    /// How much of the limit is gone: what the bar's colour and the word say.
    public enum Level: Hashable, Sendable {
        case normal, high, critical, limit

        public var word: String? {
            switch self {
            case .normal: nil
            case .high: "high"
            case .critical: "critical"
            case .limit: "limit"
            }
        }
    }

    public var level: Level {
        switch usedPercent {
        case 100...: .limit
        case 95...: .critical
        case 80...: .high
        default: .normal
        }
    }

    /// The reset passed with no report since: AIDesk does not assume 0%.
    public func hasReset(at now: Date) -> Bool {
        resetsAt.map { $0 <= now } ?? false
    }
}

/// A provider's last report: both windows, when, and from which session. Kept
/// for this launch only; it is what the CLI said, not a measurement.
public struct ProviderUsage: Hashable, Sendable {
    public var fiveHour: UsageWindow?
    public var week: UsageWindow?
    public var reportedAt: Date
    public var session: SessionID
    public var sessionTitle: String

    public init(
        fiveHour: UsageWindow?, week: UsageWindow?, reportedAt: Date, session: SessionID, sessionTitle: String
    ) {
        self.fiveHour = fiveHour
        self.week = week
        self.reportedAt = reportedAt
        self.session = session
        self.sessionTitle = sessionTitle
    }

    /// The report in a hook message; nil when it has none. `sessionTitle` is
    /// the session's title now.
    public init?(_ message: HookMessage, sessionTitle: String) {
        fiveHour = Self.window(message.fields, "five_hour")
        week = Self.window(message.fields, "week")
        guard fiveHour != nil || week != nil else { return nil }
        reportedAt = message.fields["usage_at"].flatMap(Self.seconds) ?? message.sentAt
        session = message.run.session
        self.sessionTitle = sessionTitle
    }

    private static func seconds(_ text: String) -> Date? {
        guard let value = Double(text), HookMessage.plausibleTimes.contains(value) else { return nil }
        return Date(timeIntervalSince1970: value)
    }

    private static func window(_ fields: [String: String], _ name: String) -> UsageWindow? {
        guard let used = fields["\(name)_used"].flatMap(Double.init), used.isFinite else { return nil }
        // Rounded down: at 99.5 the limit is not yet reached, and a level says so.
        return UsageWindow(
            usedPercent: Int(min(max(used, 0), 100).rounded(.down)), resetsAt: fields["\(name)_resets"].flatMap(seconds)
        )
    }

    /// This report after `earlier`: a window this one does not mention stays
    /// as reported.
    public func merged(after earlier: ProviderUsage?) -> ProviderUsage {
        var merged = self
        merged.fiveHour = fiveHour ?? earlier?.fiveHour
        merged.week = week ?? earlier?.week
        return merged
    }

    /// Whether the numbers and the session are those of `other`, whenever reported.
    public func hasSameValues(as other: ProviderUsage) -> Bool {
        fiveHour == other.fiveHour && week == other.week && session == other.session
            && sessionTitle == other.sessionTitle
    }

    /// The higher of the windows whose reset has not passed: a folded island.
    public func higherWindow(at now: Date) -> UsageWindow? {
        [fiveHour, week].compactMap { $0 }.filter { !$0.hasReset(at: now) }.max { $0.usedPercent < $1.usedPercent }
    }
}

/// The words of the Usage island (`UX.md`, "Usage").
public struct UsageText: Sendable {
    public let format: ActivityTimeFormat

    public init(format: ActivityTimeFormat = ActivityTimeFormat()) {
        self.format = format
    }

    private var style: Date.FormatStyle {
        Date.FormatStyle(locale: format.locale, calendar: format.calendar, timeZone: format.calendar.timeZone)
    }

    /// "17:40" today, "Mon 9:00" on another day.
    public func clock(_ date: Date, now: Date) -> String {
        let time = date.formatted(style.hour().minute())
        if format.calendar.isDate(date, inSameDayAs: now) { return time }
        return "\(date.formatted(style.weekday(.abbreviated))) \(time)"
    }

    /// More than any real report spans; below it a whole number always fits.
    private static let longestSpan: TimeInterval = 1e12

    /// "42 min", "3 h 18 min", "2 days", rounded down.
    public func span(from now: Date, to date: Date) -> String {
        let minutes = Int(min(max(0, date.timeIntervalSince(now)), Self.longestSpan) / 60)
        if minutes < 1 { return "under a minute" }
        if minutes < 60 { return "\(minutes) min" }
        if minutes < 24 * 60 {
            return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
        }
        let days = minutes / (24 * 60)
        return days == 1 ? "1 day" : "\(days) days"
    }

    /// A tile's last line: "17:40 · 3 h 18 min", "Was reset 12:30".
    public func resetLine(_ window: UsageWindow, now: Date) -> String {
        guard let resets = window.resetsAt else { return "No reset time reported" }
        if window.hasReset(at: now) { return "Was reset \(clock(resets, now: now))" }
        return "\(clock(resets, now: now)) · \(span(from: now, to: resets))"
    }

    /// Under the tiles: "Reported 14:21:08 · Checkout totals", after an hour
    /// "Reported 3 h ago · Checkout totals, closed".
    public func sourceLine(_ usage: ProviderUsage, isSessionLive: Bool, now: Date) -> String {
        let age = min(now.timeIntervalSince(usage.reportedAt), Self.longestSpan)
        let when: String
        if age < 3600 {
            when = format.time(usage.reportedAt)
        } else if age < 24 * 3600 {
            when = "\(Int(age / 3600)) h ago"
        } else {
            let days = Int(age / (24 * 3600))
            when = days == 1 ? "1 day ago" : "\(days) days ago"
        }
        return "Reported \(when) · \(usage.sessionTitle)\(isSessionLive ? "" : ", closed")"
    }

    /// A tile's tooltip: the full moment and the session.
    public func help(
        provider: String, window name: String, _ window: UsageWindow, usage: ProviderUsage, project: String?, now: Date
    ) -> String {
        var lines = ["\(provider) · \(name)", "\(window.usedPercent)% used"]
        if let resets = window.resetsAt {
            lines.append(
                window.hasReset(at: now)
                    ? "Was reset \(format.full(resets)); no report since"
                    : "Resets \(clock(resets, now: now)), in \(span(from: now, to: resets))")
        }
        lines.append("Reported \(format.full(usage.reportedAt))")
        lines.append("From \(usage.sessionTitle)\(project.map { ", \($0)" } ?? "")")
        return lines.joined(separator: "\n")
    }
}
