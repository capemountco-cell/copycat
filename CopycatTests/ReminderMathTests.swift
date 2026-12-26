import XCTest
@testable import Copycat

final class ReminderMathTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    private lazy var math = ReminderMath(calendar: calendar, locale: Locale(identifier: "en_US"))

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // Saturday 12 Dec 2026, 5:50 PM
    private var saturdayEvening: Date { date(2026, 12, 12, 17, 50) }

    func testPresets() {
        let presets = math.presets(now: saturdayEvening)
        XCTAssertEqual(presets.map(\.id), ["hour", "tonight", "tomorrow", "week"])
        XCTAssertEqual(presets[0].date, date(2026, 12, 12, 18, 50))
        XCTAssertEqual(presets[1].label, "Tonight")
        XCTAssertEqual(presets[1].date, date(2026, 12, 12, 20))
        XCTAssertEqual(presets[2].date, date(2026, 12, 13, 9))
        XCTAssertEqual(presets[3].date, date(2026, 12, 14, 9)) // Monday
    }

    func testTonightRollsToTomorrowLateInTheEvening() {
        let presets = math.presets(now: date(2026, 12, 12, 19, 45))
        XCTAssertEqual(presets[1].label, "Tomorrow night")
        XCTAssertEqual(presets[1].date, date(2026, 12, 13, 20))
    }

    func testRoundUpToFiveMinutes() {
        XCTAssertEqual(math.roundUp(date(2026, 1, 1, 10, 2), toMinutes: 5), date(2026, 1, 1, 10, 5))
        XCTAssertEqual(math.roundUp(date(2026, 1, 1, 10, 5), toMinutes: 5), date(2026, 1, 1, 10, 5))
    }

    func testNextMondayFromMondayIsAWeekLater() {
        XCTAssertEqual(math.nextMonday(after: date(2026, 12, 14, 8)), date(2026, 12, 21, 9))
    }

    func testOnceReminderExpires() {
        let anchor = date(2026, 12, 12, 18)
        XCTAssertEqual(math.nextOccurrence(anchor: anchor, rule: .once, after: saturdayEvening), anchor)
        XCTAssertNil(math.nextOccurrence(anchor: anchor, rule: .once, after: date(2026, 12, 12, 19)))
    }

    func testRepeatingReminders() {
        let anchor = date(2026, 12, 1, 9) // Tuesday
        XCTAssertEqual(math.nextOccurrence(anchor: anchor, rule: .daily, after: saturdayEvening), date(2026, 12, 13, 9))
        XCTAssertEqual(math.nextOccurrence(anchor: anchor, rule: .weekly, after: saturdayEvening), date(2026, 12, 15, 9))
        XCTAssertEqual(math.nextOccurrence(anchor: anchor, rule: .monthly, after: saturdayEvening), date(2027, 1, 1, 9))
    }

    func testTriggerComponents() {
        let c = math.triggerComponents(anchor: date(2026, 12, 1, 9, 30), rule: .weekly)
        XCTAssertEqual(c.weekday, 3)
        XCTAssertEqual(c.hour, 9)
        XCTAssertEqual(c.minute, 30)
        XCTAssertNil(c.day)
    }

    func testLabels() {
        XCTAssertEqual(math.label(for: date(2026, 12, 12, 18), now: saturdayEvening), "Today 6:00 PM")
        XCTAssertEqual(math.label(for: date(2026, 12, 13, 9), now: saturdayEvening), "Tomorrow 9:00 AM")
        XCTAssertEqual(math.label(for: date(2026, 12, 15, 9), now: saturdayEvening), "Tue 9:00 AM")
        XCTAssertEqual(math.label(for: date(2026, 12, 24, 9), now: saturdayEvening), "Dec 24, 9:00 AM")
    }

    func testReminderLabelAddsRepeat() {
        XCTAssertEqual(math.reminderLabel(anchor: date(2026, 12, 1, 9), rule: .daily, now: saturdayEvening),
                       "Tomorrow 9:00 AM · Daily")
        XCTAssertNil(math.reminderLabel(anchor: nil, rule: .once, now: saturdayEvening))
    }

    func testMonthGridPadsToTheFirstWeekday() {
        let grid = math.monthGrid(for: saturdayEvening) // 1 Dec 2026 is a Tuesday
        XCTAssertEqual(grid.count, 33)
        XCTAssertNil(grid[0])
        XCTAssertNil(grid[1])
        XCTAssertEqual(grid[2], date(2026, 12, 1, 0))
        XCTAssertEqual(grid.last, date(2026, 12, 31, 0))
        XCTAssertEqual(math.weekdaySymbols().first, "Sun")
    }

    func testMonthGridFollowsAMondayFirstCalendar() {
        var monday = calendar
        monday.firstWeekday = 2
        let math = ReminderMath(calendar: monday, locale: Locale(identifier: "en_GB"))
        XCTAssertEqual(math.weekdaySymbols().first, "Mon")
        XCTAssertEqual(math.monthGrid(for: saturdayEvening).firstIndex(of: date(2026, 12, 1, 0)), 1)
    }

    func testMovingKeepsTheTime() {
        XCTAssertEqual(math.moving(date(2026, 12, 12, 8, 50), toDay: date(2026, 12, 29, 0)), date(2026, 12, 29, 8, 50))
    }

    func testDayLabels() {
        XCTAssertEqual(math.dayLabel(date(2026, 12, 12, 18), now: saturdayEvening), "Today, Dec 12")
        XCTAssertEqual(math.dayLabel(date(2026, 12, 13, 9), now: saturdayEvening), "Tomorrow, Dec 13")
        XCTAssertEqual(math.dayLabel(date(2026, 12, 29, 9), now: saturdayEvening), "Tue, Dec 29")
        XCTAssertEqual(math.dayLabel(date(2027, 12, 29, 9), now: saturdayEvening), "Wed, Dec 29, 2027")
    }

    func testRepeatLabels() {
        let tuesday = date(2026, 12, 29, 14, 30)
        XCTAssertEqual(math.repeatLabel(.once, on: tuesday), "Never")
        XCTAssertEqual(math.repeatLabel(.daily, on: tuesday), "Every day")
        XCTAssertEqual(math.repeatLabel(.weekly, on: tuesday), "Every Tuesday")
        XCTAssertEqual(math.repeatLabel(.monthly, on: tuesday), "Monthly on the 29th")
    }

    func testActionLabels() {
        let tuesday = date(2026, 12, 29, 14, 30)
        XCTAssertEqual(math.actionLabel(for: date(2026, 12, 12, 18, 50), rule: .once, now: saturdayEvening), "Remind me today at 6:50 PM")
        XCTAssertEqual(math.actionLabel(for: date(2026, 12, 13, 9), rule: .once, now: saturdayEvening), "Remind me tomorrow at 9:00 AM")
        XCTAssertEqual(math.actionLabel(for: tuesday, rule: .once, now: saturdayEvening), "Remind me Tue, Dec 29 at 2:30 PM")
        XCTAssertEqual(math.actionLabel(for: tuesday, rule: .daily, now: saturdayEvening), "Remind me daily at 2:30 PM")
        XCTAssertEqual(math.actionLabel(for: tuesday, rule: .weekly, now: saturdayEvening), "Remind me every Tue at 2:30 PM")
        XCTAssertEqual(math.actionLabel(for: tuesday, rule: .monthly, now: saturdayEvening), "Remind me monthly on the 29th at 2:30 PM")
    }
}
