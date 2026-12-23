import Foundation

struct ReminderPreset: Identifiable, Equatable {
    var id: String
    var label: String
    var date: Date
}

/// Pure date logic for reminders: quick presets, repeats and the labels the UI shows.
struct ReminderMath {
    var calendar: Calendar
    var locale: Locale

    init(calendar: Calendar = .current, locale: Locale = .current) {
        var cal = calendar
        cal.locale = locale
        self.calendar = cal
        self.locale = locale
    }

    // MARK: Presets

    func presets(now: Date) -> [ReminderPreset] {
        let inAnHour = roundUp(now.addingTimeInterval(3600), toMinutes: 5)
        let tonight = at(hour: 20, on: now)
        let evening: ReminderPreset
        if tonight.timeIntervalSince(now) > 30 * 60 {
            evening = ReminderPreset(id: "tonight", label: "Tonight", date: tonight)
        } else {
            evening = ReminderPreset(id: "tonight", label: "Tomorrow night", date: at(hour: 20, on: addDays(1, to: now)))
        }
        let tomorrow = at(hour: 9, on: addDays(1, to: now))
        return [
            ReminderPreset(id: "hour", label: "In 1 hour", date: inAnHour),
            evening,
            ReminderPreset(id: "tomorrow", label: "Tomorrow", date: tomorrow),
            ReminderPreset(id: "week", label: "Next week", date: nextMonday(after: now))
        ]
    }

    func at(hour: Int, minute: Int = 0, on day: Date) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    func addDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    func roundUp(_ date: Date, toMinutes step: Int) -> Date {
        let comps = calendar.dateComponents([.minute, .second], from: date)
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0
        let remainder = minute % step
        if remainder == 0 && second == 0 { return date }
        let add = (step - remainder) * 60 - second
        return date.addingTimeInterval(TimeInterval(add))
    }

    func nextMonday(after date: Date) -> Date {
        let weekday = calendar.component(.weekday, from: date) // 1 = Sunday, 2 = Monday
        var days = (2 - weekday + 7) % 7
        if days == 0 { days = 7 }
        return at(hour: 9, on: addDays(days, to: date))
    }

    // MARK: Month grid

    func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    func addMonths(_ months: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: months, to: date) ?? date
    }

    /// The days of a month in week order, with nil for the empty cells before the 1st.
    func monthGrid(for month: Date) -> [Date?] {
        let first = startOfMonth(month)
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let blanks = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: blanks) + (0..<count).map { addDays($0, to: first) }
    }

    /// "Sun", "Mon"… starting on the calendar's first weekday.
    func weekdaySymbols() -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    /// The same hour and minute on another day.
    func moving(_ date: Date, toDay day: Date) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return at(hour: time.hour ?? 9, minute: time.minute ?? 0, on: day)
    }

    // MARK: Repeats

    /// When the reminder next fires, or nil if a one-off reminder has passed.
    func nextOccurrence(anchor: Date, rule: RepeatRule, after now: Date) -> Date? {
        if anchor > now { return anchor }
        guard rule != .once else { return nil }
        let match = calendar.dateComponents(Set(componentsToMatch(rule)), from: anchor)
        return calendar.nextDate(after: now, matching: match, matchingPolicy: .nextTimePreservingSmallerComponents)
    }

    func componentsToMatch(_ rule: RepeatRule) -> [Calendar.Component] {
        switch rule {
        case .once: return [.year, .month, .day, .hour, .minute]
        case .daily: return [.hour, .minute]
        case .weekly: return [.weekday, .hour, .minute]
        case .monthly: return [.day, .hour, .minute]
        }
    }

    func triggerComponents(anchor: Date, rule: RepeatRule) -> DateComponents {
        calendar.dateComponents(Set(componentsToMatch(rule)), from: anchor)
    }

    // MARK: Labels

    func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.setLocalizedDateFormatFromTemplate("jmm")
        // iOS uses a narrow no-break space before AM/PM; a plain space reads the same and wraps predictably.
        return f.string(from: date).replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// "Today 6:00 PM", "Tomorrow 9:00 AM", "Mon 9:00 AM", "Dec 24, 9:00 AM"
    func label(for date: Date, now: Date) -> String {
        let time = timeString(date)
        if calendar.isDate(date, inSameDayAs: now) { return "Today \(time)" }
        if calendar.isDate(date, inSameDayAs: addDays(1, to: now)) { return "Tomorrow \(time)" }
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 99
        if days > 1 && days < 7 {
            f.setLocalizedDateFormatFromTemplate("EEE")
        } else {
            f.setLocalizedDateFormatFromTemplate("MMMd")
            return "\(f.string(from: date)), \(time)"
        }
        return "\(f.string(from: date)) \(time)"
    }

    /// The amber line shown on a clip, or nil when no reminder is pending.
    func reminderLabel(anchor: Date?, rule: RepeatRule, now: Date) -> String? {
        guard let anchor, let next = nextOccurrence(anchor: anchor, rule: rule, after: now) else { return nil }
        let base = label(for: next, now: now)
        return rule == .once ? base : "\(base) · \(rule.label)"
    }

    private func formatted(_ date: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    func monthTitle(_ date: Date) -> String { formatted(date, "MMMMy") }

    /// "Tue, Dec 29", with the year once the date is far enough away to be ambiguous.
    private func shortDay(_ date: Date, now: Date) -> String {
        formatted(date, date > addMonths(6, to: now) ? "EEEMMMdy" : "EEEMMMd")
    }

    /// The Date row: "Today, Dec 23", "Tomorrow, Dec 24", "Tue, Dec 29".
    func dayLabel(_ date: Date, now: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today, \(formatted(date, "MMMd"))" }
        if calendar.isDate(date, inSameDayAs: addDays(1, to: now)) { return "Tomorrow, \(formatted(date, "MMMd"))" }
        return shortDay(date, now: now)
    }

    private func ordinalDay(_ date: Date) -> String {
        let day = calendar.component(.day, from: date)
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .ordinal
        return f.string(from: NSNumber(value: day)) ?? "\(day)"
    }

    /// The Repeat row, spelled out for the chosen day: "Never", "Every Tuesday", "Monthly on the 29th".
    func repeatLabel(_ rule: RepeatRule, on date: Date) -> String {
        switch rule {
        case .once: return "Never"
        case .daily: return "Every day"
        case .weekly: return "Every \(formatted(date, "EEEE"))"
        case .monthly: return "Monthly on the \(ordinalDay(date))"
        }
    }

    /// The sheet's main button: "Remind me today at 8:50 AM", "Remind me every Tue at 2:30 PM".
    func actionLabel(for date: Date, rule: RepeatRule, now: Date) -> String {
        let when: String
        switch rule {
        case .once:
            if calendar.isDate(date, inSameDayAs: now) {
                when = "today"
            } else if calendar.isDate(date, inSameDayAs: addDays(1, to: now)) {
                when = "tomorrow"
            } else {
                when = shortDay(date, now: now)
            }
        case .daily: when = "daily"
        case .weekly: when = "every \(formatted(date, "EEE"))"
        case .monthly: when = "monthly on the \(ordinalDay(date))"
        }
        return "Remind me \(when) at \(timeString(date))"
    }
}
