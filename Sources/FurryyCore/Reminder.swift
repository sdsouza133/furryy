import Foundation

/// A daily window in which pets stay silent. Times are minutes after midnight.
public struct QuietHours: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var startMinute: Int
    public var endMinute: Int

    public init(enabled: Bool = false, startMinute: Int = 22 * 60, endMinute: Int = 8 * 60) {
        self.enabled = enabled
        self.startMinute = startMinute
        self.endMinute = endMinute
    }

    /// Handles windows that cross midnight, such as 22:00 to 08:00.
    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard enabled, startMinute != endMinute else { return false }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if startMinute < endMinute {
            return minute >= startMinute && minute < endMinute
        }
        return minute >= startMinute || minute < endMinute
    }
}

public enum ReminderKind: String, Codable, CaseIterable, Sendable {
    case water, stretch, meds, food, walk, grooming, vet, birthday, custom

    public var defaultTitle: String {
        switch self {
        case .water: "Drink some water"
        case .stretch: "Stand up and stretch"
        case .meds: "Give the medicine"
        case .food: "Feeding time"
        case .walk: "Go for a walk"
        case .grooming: "Brush and groom"
        case .vet: "Vet visit"
        case .birthday: "Birthday"
        case .custom: "Reminder"
        }
    }

    /// SF Symbol name.
    public var symbol: String {
        switch self {
        case .water: "drop.fill"
        case .stretch: "figure.cooldown"
        case .meds: "pills.fill"
        case .food: "fork.knife"
        case .walk: "figure.walk"
        case .grooming: "comb.fill"
        case .vet: "cross.case.fill"
        case .birthday: "birthday.cake.fill"
        case .custom: "bell.fill"
        }
    }
}

public enum ReminderSchedule: Codable, Equatable, Sendable {
    /// Every day at a time, in minutes after midnight.
    case daily(minuteOfDay: Int)
    /// Once a week. Weekday uses Calendar numbering: 1 is Sunday.
    case weekly(weekday: Int, minuteOfDay: Int)
    /// Every N hours since it was last done.
    case every(hours: Int)
    case once(Date)
}

public struct Reminder: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var kind: ReminderKind
    public var schedule: ReminderSchedule
    public var enabled: Bool
    public var createdAt: Date
    public var lastDone: Date?
    public var snoozedUntil: Date?

    public init(
        id: UUID = UUID(),
        title: String? = nil,
        kind: ReminderKind,
        schedule: ReminderSchedule,
        enabled: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title ?? kind.defaultTitle
        self.kind = kind
        self.schedule = schedule
        self.enabled = enabled
        self.createdAt = createdAt
    }

    /// The first time this reminder is due after it was last done (or created).
    /// A missed reminder stays due; it does not pile up.
    public func nextDue(calendar: Calendar = .current) -> Date? {
        let anchor = lastDone ?? createdAt
        switch schedule {
        case .daily(let minute):
            let parts = DateComponents(hour: minute / 60, minute: minute % 60, second: 0)
            return calendar.nextDate(after: anchor, matching: parts, matchingPolicy: .nextTime)
        case .weekly(let weekday, let minute):
            let parts = DateComponents(hour: minute / 60, minute: minute % 60, second: 0, weekday: weekday)
            return calendar.nextDate(after: anchor, matching: parts, matchingPolicy: .nextTime)
        case .every(let hours):
            return anchor.addingTimeInterval(TimeInterval(max(1, hours)) * 3600)
        case .once(let date):
            return lastDone == nil ? date : nil
        }
    }

    public func isDue(at now: Date, calendar: Calendar = .current) -> Bool {
        guard enabled, let due = nextDue(calendar: calendar), due <= now else { return false }
        if let snoozedUntil, now < snoozedUntil { return false }
        return true
    }

    public mutating func markDone(at now: Date = Date()) {
        lastDone = now
        snoozedUntil = nil
        if case .once = schedule { enabled = false }
    }

    public mutating func snooze(minutes: Int, from now: Date = Date()) {
        snoozedUntil = now.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    /// Plain-words schedule, such as "Every day at 09:00".
    public func scheduleDescription(calendar: Calendar = .current) -> String {
        func clock(_ minute: Int) -> String {
            String(format: "%02d:%02d", minute / 60, minute % 60)
        }
        switch schedule {
        case .daily(let minute):
            return "Every day at \(clock(minute))"
        case .weekly(let weekday, let minute):
            let names = calendar.weekdaySymbols
            let name = names.indices.contains(weekday - 1) ? names[weekday - 1] : "week"
            return "Every \(name) at \(clock(minute))"
        case .every(let hours):
            return hours == 1 ? "Every hour" : "Every \(hours) hours"
        case .once(let date):
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return "Once, \(formatter.string(from: date))"
        }
    }
}
