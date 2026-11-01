import AIDeskCore
import Foundation
import Testing

/// The times of Hide Until… on a fixed clock and zone (phase 16, F10).
struct HideUntilTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Chisinau")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func theTimesAreTheOnesTheUserChose() {
        #expect(
            HideUntilChoice.allCases.map(\.title) == [
                "30 Minutes", "1 Hour", "3 Hours", "Tomorrow 9:00", "Monday 9:00",
            ])
        // Friday 30 October 2026, 14:21.
        let now = date(2026, 10, 30, 14, 21)
        #expect(HideUntilChoice.thirtyMinutes.moment(after: now, calendar: calendar) == date(2026, 10, 30, 14, 51))
        #expect(HideUntilChoice.oneHour.moment(after: now, calendar: calendar) == date(2026, 10, 30, 15, 21))
        #expect(HideUntilChoice.threeHours.moment(after: now, calendar: calendar) == date(2026, 10, 30, 17, 21))
        #expect(HideUntilChoice.tomorrow.moment(after: now, calendar: calendar) == date(2026, 10, 31, 9))
        #expect(HideUntilChoice.monday.moment(after: now, calendar: calendar) == date(2026, 11, 2, 9))
        #expect(HideUntilChoice.oneHour.detail(after: now, calendar: calendar) == "15:21")
        #expect(HideUntilChoice.tomorrow.detail(after: now, calendar: calendar) == "Sat 31 Oct")
        #expect(HideUntilChoice.monday.detail(after: now, calendar: calendar) == "Mon 2 Nov")
    }

    @Test func mondayOnAMondayIsTheNextOne() {
        #expect(
            HideUntilChoice.monday.moment(after: date(2026, 11, 2, 8), calendar: calendar) == date(2026, 11, 9, 9))
        // Sunday: tomorrow.
        #expect(
            HideUntilChoice.monday.moment(after: date(2026, 11, 1, 23), calendar: calendar) == date(2026, 11, 2, 9))
    }

    /// Late evening: "3 hours" passes midnight, and says the day.
    @Test func aMomentOnTheNextDaySaysSo() {
        let now = date(2026, 10, 30, 22, 30)
        #expect(HideUntilChoice.threeHours.detail(after: now, calendar: calendar) == "Sat 01:30")
    }

    /// The change to winter time on 25 October 2026: 9:00 stays 9:00.
    @Test func tomorrowIsOnTheWallClockAcrossAChangeOfTime() {
        let moment = HideUntilChoice.tomorrow.moment(after: date(2026, 10, 24, 20), calendar: calendar)
        #expect(calendar.component(.hour, from: moment) == 9)
        #expect(calendar.component(.day, from: moment) == 25)
    }

    @Test func theRowSaysUntilWhen() {
        let now = date(2026, 10, 30, 14, 21)
        #expect(HideUntilText.row(date(2026, 10, 30, 17, 21), now: now, calendar: calendar) == "until 17:21")
        #expect(HideUntilText.row(date(2026, 11, 2, 9), now: now, calendar: calendar) == "until Mon 9:00")
        #expect(HideUntilText.row(date(2026, 11, 12, 9), now: now, calendar: calendar) == "until 12 Nov 9:00")
        #expect(HideUntilText.exact(date(2026, 11, 2, 9), calendar: calendar) == "Monday 2 November 2026, 09:00")
    }
}
