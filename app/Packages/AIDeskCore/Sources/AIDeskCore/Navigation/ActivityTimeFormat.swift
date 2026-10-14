import Foundation

/// Times as lists and tooltips show them (`UX.md`, "Time and context"): a
/// short form in a row, the full date with seconds and the time zone in the
/// tooltip. Dates are stored in UTC; the zone is only for display.
public struct ActivityTimeFormat: Sendable {
    public let calendar: Calendar
    public let locale: Locale

    /// `calendar.timeZone` is the display zone: the system one in the app,
    /// a fixed one in tests.
    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.calendar = calendar
        self.locale = locale
    }

    /// "Today, 10:16", "Yesterday, 10:16", "8 Oct, 10:16" in this year,
    /// "8 Oct 2025, 10:16" before it (the order of day and month follows the locale).
    public func short(_ date: Date, now: Date) -> String {
        let time = date.formatted(style.hour().minute())
        if calendar.isDate(date, inSameDayAs: now) { return "Today, \(time)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        {
            return "Yesterday, \(time)"
        }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let day = sameYear ? style.day().month(.abbreviated) : style.day().month(.abbreviated).year()
        return "\(date.formatted(day)), \(time)"
    }

    /// "14 October 2026 at 10:16:08 GMT+3": day, month, year, seconds and the zone.
    public func full(_ date: Date) -> String {
        date.formatted(style.day().month(.wide).year().hour().minute().second().timeZone(.localizedGMT(.short)))
    }

    private var style: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
}
