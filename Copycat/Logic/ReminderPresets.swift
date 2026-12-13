import Foundation

/// Quick "remind me" choices shown on a clip.
enum ReminderPresets {
    struct Preset: Identifiable, Hashable {
        var id: String { label }
        let label: String
        let date: Date
    }

    static func presets(now: Date = Date(), calendar: Calendar = .current) -> [Preset] {
        var result: [Preset] = []
        if let inHour = calendar.date(byAdding: .hour, value: 1, to: now) {
            result.append(Preset(label: "In 1 hour", date: roundedToMinute(inHour, calendar: calendar)))
        }
        if let tonight = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: now),
           tonight.timeIntervalSince(now) > 60 * 60 {
            result.append(Preset(label: "Tonight", date: tonight))
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) {
            result.append(Preset(label: "Tomorrow", date: morning))
        }
        if let nextWeek = nextMonday(after: now, calendar: calendar) {
            result.append(Preset(label: "Next week", date: nextWeek))
        }
        return result
    }

    /// Default date for a brand-new reminder: the next whole hour at least 30 minutes away.
    static func defaultDate(now: Date = Date(), calendar: Calendar = .current) -> Date {
        let base = now.addingTimeInterval(30 * 60)
        var comps = calendar.dateComponents([.year, .month, .day, .hour], from: base)
        comps.hour = (comps.hour ?? 0) + 1
        return calendar.date(from: comps) ?? base
    }

    static func roundedToMinute(_ date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return calendar.date(from: comps) ?? date
    }

    static func nextMonday(after now: Date, calendar: Calendar) -> Date? {
        var comps = DateComponents()
        comps.weekday = 2
        comps.hour = 9
        comps.minute = 0
        return calendar.nextDate(after: now, matching: comps, matchingPolicy: .nextTime)
    }
}
