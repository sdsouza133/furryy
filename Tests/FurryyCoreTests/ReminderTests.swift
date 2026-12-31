import Foundation
import Testing
@testable import FurryyCore

@Suite("Reminders and quiet hours")
struct ReminderTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))!
    }

    @Test func dailyReminderIsDueAtItsTime() {
        let reminder = Reminder(kind: .meds, schedule: .daily(minuteOfDay: 9 * 60), createdAt: date(4, 8))
        #expect(reminder.nextDue(calendar: calendar) == date(4, 9))
        #expect(!reminder.isDue(at: date(4, 8, 59), calendar: calendar))
        #expect(reminder.isDue(at: date(4, 9), calendar: calendar))
    }

    @Test func doneMovesADailyReminderToTomorrow() {
        var reminder = Reminder(kind: .meds, schedule: .daily(minuteOfDay: 9 * 60), createdAt: date(4, 8))
        reminder.markDone(at: date(4, 9, 5))
        #expect(!reminder.isDue(at: date(4, 23), calendar: calendar))
        #expect(reminder.nextDue(calendar: calendar) == date(5, 9))
    }

    @Test func aMissedReminderStaysDueOnceNotThreeTimes() {
        var reminder = Reminder(kind: .walk, schedule: .daily(minuteOfDay: 18 * 60), createdAt: date(4, 8))
        #expect(reminder.isDue(at: date(7, 12), calendar: calendar))
        reminder.markDone(at: date(7, 12))
        #expect(!reminder.isDue(at: date(7, 13), calendar: calendar))
        #expect(reminder.nextDue(calendar: calendar) == date(7, 18))
    }

    @Test func snoozeHidesItForAWhile() {
        var reminder = Reminder(kind: .water, schedule: .every(hours: 2), createdAt: date(4, 8))
        #expect(reminder.isDue(at: date(4, 10), calendar: calendar))
        reminder.snooze(minutes: 10, from: date(4, 10))
        #expect(!reminder.isDue(at: date(4, 10, 9), calendar: calendar))
        #expect(reminder.isDue(at: date(4, 10, 10), calendar: calendar))
    }

    @Test func intervalCountsFromWhenItWasLastDone() {
        var reminder = Reminder(kind: .water, schedule: .every(hours: 2), createdAt: date(4, 8))
        reminder.markDone(at: date(4, 10, 30))
        #expect(reminder.nextDue(calendar: calendar) == date(4, 12, 30))
    }

    @Test func weeklyReminderLandsOnItsWeekday() {
        // 4 January 2027 is a Monday. Weekday 6 is Friday.
        let reminder = Reminder(kind: .vet, schedule: .weekly(weekday: 6, minuteOfDay: 15 * 60), createdAt: date(4, 8))
        #expect(reminder.nextDue(calendar: calendar) == date(8, 15))
    }

    @Test func oneTimeReminderSwitchesOffWhenDone() {
        var reminder = Reminder(kind: .birthday, schedule: .once(date(6, 9)), createdAt: date(4, 8))
        #expect(reminder.isDue(at: date(6, 9), calendar: calendar))
        reminder.markDone(at: date(6, 9, 1))
        #expect(!reminder.enabled)
        #expect(reminder.nextDue(calendar: calendar) == nil)
    }

    @Test func disabledReminderIsNeverDue() {
        var reminder = Reminder(kind: .water, schedule: .every(hours: 1), createdAt: date(4, 8))
        reminder.enabled = false
        #expect(!reminder.isDue(at: date(5, 8), calendar: calendar))
    }

    @Test func describesItsSchedule() {
        #expect(Reminder(kind: .meds, schedule: .daily(minuteOfDay: 9 * 60 + 5)).scheduleDescription() == "Every day at 09:05")
        #expect(Reminder(kind: .water, schedule: .every(hours: 1)).scheduleDescription() == "Every hour")
        #expect(Reminder(kind: .water, schedule: .every(hours: 3)).scheduleDescription() == "Every 3 hours")
    }

    @Test func quietHoursCrossMidnight() {
        let quiet = QuietHours(enabled: true, startMinute: 22 * 60, endMinute: 8 * 60)
        #expect(quiet.contains(date(4, 23), calendar: calendar))
        #expect(quiet.contains(date(4, 3), calendar: calendar))
        #expect(!quiet.contains(date(4, 8), calendar: calendar))
        #expect(!quiet.contains(date(4, 12), calendar: calendar))
    }

    @Test func quietHoursWithinOneDayAndWhenOff() {
        let lunch = QuietHours(enabled: true, startMinute: 12 * 60, endMinute: 13 * 60)
        #expect(lunch.contains(date(4, 12, 30), calendar: calendar))
        #expect(!lunch.contains(date(4, 13), calendar: calendar))
        #expect(!QuietHours(enabled: false).contains(date(4, 23), calendar: calendar))
    }

    @Test func settingsAreQuietWhenSilentOrSnoozed() {
        var settings = Settings()
        #expect(!settings.isQuiet(at: date(4, 12), calendar: calendar))
        settings.quietUntil = date(4, 13)
        #expect(settings.isQuiet(at: date(4, 12), calendar: calendar))
        #expect(!settings.isQuiet(at: date(4, 14), calendar: calendar))
        settings.chattiness = .silent
        #expect(settings.isQuiet(at: date(4, 14), calendar: calendar))
    }
}
