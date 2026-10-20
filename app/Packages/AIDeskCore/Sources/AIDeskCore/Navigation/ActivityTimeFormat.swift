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

    /// "14:03:12": the time with seconds, for a row under its day.
    public func time(_ date: Date) -> String {
        date.formatted(style.hour().minute().second())
    }

    /// "GMT+3" (or "GMT" for UTC): the zone's offset on that date, so the
    /// two hours a DST change repeats are told apart.
    public func zone(_ date: Date) -> String {
        date.formatted(style.timeZone(.localizedGMT(.short)))
    }

    /// "Tuesday, 20 October 2026": the heading of a day in the timeline.
    public func day(_ date: Date) -> String {
        date.formatted(style.weekday(.wide).day().month(.wide).year())
    }

    /// The start of the day that holds `date`, in the display zone.
    public func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// "20 October 2026 at 14:03:12 GMT+3 · 11:03:12 UTC": the exact form
    /// of a tooltip, with the stored UTC time beside the displayed one.
    public func exact(_ date: Date) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let utcTime = date.formatted(
            Date.FormatStyle(locale: locale, calendar: utc, timeZone: utc.timeZone).hour().minute().second())
        return "\(full(date)) · \(utcTime) UTC"
    }

    /// The short form with the exact one after it: "Today, 14:03 (20 October
    /// 2026 at 14:03:12 GMT+3)". A short form never stands alone where it
    /// cannot have a tooltip (`UX.md`, "Time and context").
    public func shortAndFull(_ date: Date, now: Date) -> String {
        "\(short(date, now: now)) (\(full(date)))"
    }

    private var style: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
}
