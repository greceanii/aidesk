import Foundation

/// The times of Hide Until… (phase 16, F10; the user's decision of 2026-10-30,
/// as in Slack). The moment is on the Mac's wall clock and kept as an absolute
/// time, so a change of zone keeps it.
public enum HideUntilChoice: CaseIterable, Hashable, Sendable {
    case thirtyMinutes
    case oneHour
    case threeHours
    case tomorrow
    case monday

    public var title: String {
        switch self {
        case .thirtyMinutes: "30 Minutes"
        case .oneHour: "1 Hour"
        case .threeHours: "3 Hours"
        case .tomorrow: "Tomorrow 9:00"
        case .monday: "Monday 9:00"
        }
    }

    public func moment(after now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .thirtyMinutes: return now.addingTimeInterval(30 * 60)
        case .oneHour: return now.addingTimeInterval(60 * 60)
        case .threeHours: return now.addingTimeInterval(3 * 60 * 60)
        case .tomorrow: return Self.tomorrowMorning(after: now, calendar: calendar)
        case .monday:
            // From tomorrow on: "Monday" on a Monday is the next Monday.
            let start = calendar.startOfDay(for: Self.tomorrowMorning(after: now, calendar: calendar))
            return calendar.nextDate(
                after: start.addingTimeInterval(-1), matching: DateComponents(hour: 9, minute: 0, weekday: 2),
                matchingPolicy: .nextTime) ?? now
        }
    }

    /// Tomorrow at 9:00: also what Custom… starts from.
    public static func tomorrowMorning(after now: Date, calendar: Calendar = .current) -> Date {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    /// What the choice's menu row says on its right.
    public func detail(after now: Date, calendar: Calendar = .current) -> String {
        let moment = moment(after: now, calendar: calendar)
        switch self {
        case .thirtyMinutes, .oneHour, .threeHours:
            let format = calendar.isDate(moment, inSameDayAs: now) ? "HH:mm" : "EEE HH:mm"
            return HideUntilText.string(moment, format, calendar)
        case .tomorrow, .monday:
            return HideUntilText.string(moment, "EEE d MMM", calendar)
        }
    }
}

/// A hidden project's moment in words.
public enum HideUntilText {
    /// A hidden row's line: "until 17:21", "until Mon 9:00", "until 12 Nov 9:00".
    public static func row(_ moment: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(moment, inSameDayAs: now) { return "until " + string(moment, "HH:mm", calendar) }
        let isSoon = moment.timeIntervalSince(now) < 6 * 24 * 60 * 60
        return "until " + string(moment, isSoon ? "EEE H:mm" : "d MMM H:mm", calendar)
    }

    /// The tooltip's full moment.
    public static func exact(_ moment: Date, calendar: Calendar = .current) -> String {
        string(moment, "EEEE d MMMM yyyy, HH:mm", calendar)
    }

    static func string(_ date: Date, _ format: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

/// A project hidden until a moment, as saved (phase 16, F10).
public struct SavedHiddenUntil: Hashable, Sendable, Codable {
    public let project: ProjectID
    public let until: Date

    public init(project: ProjectID, until: Date) {
        self.project = project
        self.until = until
    }
}
