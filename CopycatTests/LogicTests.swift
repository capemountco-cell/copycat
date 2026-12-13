import XCTest
@testable import Copycat

final class TagParserTests: XCTestCase {
    func testParsesMixedSeparatorsAndHashes() {
        XCTAssertEqual(TagParser.parse("work, #Email  urgent;#work"), ["work", "email", "urgent"])
    }

    func testEmptyInput() {
        XCTAssertEqual(TagParser.parse("  , ;"), [])
    }

    func testNormalizeStripsPunctuationButKeepsDashes() {
        XCTAssertEqual(TagParser.normalize("##Follow-up!"), "follow-up")
    }

    func testMergeKeepsOrderAndDedupes() {
        XCTAssertEqual(TagParser.merge(["a", "b"], with: ["B", "c"]), ["a", "b", "c"])
    }
}

final class ContentClassifierTests: XCTestCase {
    func testDetectsLinks() {
        XCTAssertEqual(ContentClassifier.kind(for: "https://meet.example.com/daily-standup"), .link)
        XCTAssertEqual(ContentClassifier.kind(for: "  example.com/path  "), .link)
        XCTAssertEqual(ContentClassifier.kind(for: "www.apple.com"), .link)
        XCTAssertEqual(ContentClassifier.url(from: "example.com")?.absoluteString, "https://example.com")
    }

    func testPlainTextIsText() {
        XCTAssertEqual(ContentClassifier.kind(for: "hi@teostudio.mx"), .text)
        XCTAssertEqual(ContentClassifier.kind(for: "Thanks for your email. I'm away"), .text)
        XCTAssertEqual(ContentClassifier.kind(for: "BCMRMXMMPYM"), .text)
        XCTAssertEqual(ContentClassifier.kind(for: ""), .text)
        XCTAssertEqual(ContentClassifier.kind(for: "file:///etc/passwd"), .text)
    }

    func testMailtoIsLink() {
        XCTAssertEqual(ContentClassifier.kind(for: "mailto:hi@example.com"), .link)
    }
}

final class TitleSuggesterTests: XCTestCase {
    func testLinkUsesHostWithoutWWW() {
        XCTAssertEqual(TitleSuggester.suggest(content: "https://www.example.com/a/b", kind: .link), "example.com")
    }

    func testTextUsesFirstNonEmptyLine() {
        XCTAssertEqual(TitleSuggester.suggest(content: "\n  Sam Rivera\nOperations Manager", kind: .text), "Sam Rivera")
    }

    func testTruncatesLongText() {
        let long = String(repeating: "a", count: 100)
        let title = TitleSuggester.suggest(content: long, kind: .text)
        XCTAssertEqual(title.count, 40)
        XCTAssertTrue(title.hasSuffix("…"))
    }

    func testFallbacks() {
        XCTAssertEqual(TitleSuggester.suggest(content: "", kind: .text), "Untitled")
        XCTAssertEqual(TitleSuggester.suggest(content: "", kind: .image), "Image")
    }

    func testDisplayTitlePrefersTitle() {
        let clip = Clip(title: "  Work email ", content: "hi@teostudio.mx", kind: .text)
        XCTAssertEqual(clip.displayTitle, "Work email")
        let untitled = Clip(title: " ", content: "hi@teostudio.mx", kind: .text)
        XCTAssertEqual(untitled.displayTitle, "hi@teostudio.mx")
    }
}

final class RelativeTimeTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testPastIntervals() {
        XCTAssertEqual(RelativeTime.string(from: now.addingTimeInterval(-10), now: now), "Just now")
        XCTAssertEqual(RelativeTime.string(from: now.addingTimeInterval(-33 * 60), now: now), "33m ago")
        XCTAssertEqual(RelativeTime.string(from: now.addingTimeInterval(-5 * 3600), now: now), "5h ago")
        XCTAssertEqual(RelativeTime.string(from: now.addingTimeInterval(-3 * 86400), now: now), "3d ago")
    }

    func testFutureUsesTodayTomorrow() {
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: now)
        let todayLater = startOfDay.addingTimeInterval(23 * 3600 + 59 * 60)
        if todayLater > now {
            XCTAssertTrue(RelativeTime.upcoming(todayLater, now: now).hasPrefix("Today"))
        }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: startOfDay)!.addingTimeInterval(9 * 3600)
        XCTAssertTrue(RelativeTime.upcoming(tomorrow, now: now).hasPrefix("Tomorrow"))
    }
}

final class ReminderTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testOneOffInFutureFiresAtDate() {
        let date = now.addingTimeInterval(3600)
        XCTAssertEqual(Reminder(date: date).nextFireDate(after: now), date)
    }

    func testOneOffInPastIsExpired() {
        XCTAssertNil(Reminder(date: now.addingTimeInterval(-60)).nextFireDate(after: now))
    }

    func testDailyRollsForward() {
        let date = now.addingTimeInterval(-3 * 86400 - 3600)
        let next = Reminder(date: date, repeatRule: .daily).nextFireDate(after: now)
        XCTAssertNotNil(next)
        XCTAssertGreaterThanOrEqual(next!, now)
        XCTAssertLessThanOrEqual(next!.timeIntervalSince(now), 86400 + 3600)
    }

    func testWeeklyRollsForwardByWeeks() {
        let date = now.addingTimeInterval(-10 * 86400)
        let next = Reminder(date: date, repeatRule: .weekly).nextFireDate(after: now)!
        let days = Calendar.current.dateComponents([.day], from: date, to: next).day!
        XCTAssertEqual(days % 7, 0)
        XCTAssertGreaterThanOrEqual(next, now)
    }

    func testTriggerComponents() {
        let cal = Calendar(identifier: .gregorian)
        let date = now
        let once = ReminderScheduler.triggerComponents(for: Reminder(date: date), calendar: cal)
        XCTAssertNotNil(once.year)
        XCTAssertNotNil(once.minute)
        let daily = ReminderScheduler.triggerComponents(for: Reminder(date: date, repeatRule: .daily), calendar: cal)
        XCTAssertNil(daily.year)
        XCTAssertNil(daily.weekday)
        XCTAssertNotNil(daily.hour)
        let weekly = ReminderScheduler.triggerComponents(for: Reminder(date: date, repeatRule: .weekly), calendar: cal)
        XCTAssertNotNil(weekly.weekday)
        XCTAssertNil(weekly.day)
    }

    func testPresetsAreInTheFuture() {
        let presets = ReminderPresets.presets(now: now)
        XCTAssertFalse(presets.isEmpty)
        for preset in presets { XCTAssertGreaterThan(preset.date, now, preset.label) }
        XCTAssertGreaterThan(ReminderPresets.defaultDate(now: now), now.addingTimeInterval(30 * 60 - 1))
    }
}

final class SearchEngineTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let email = Category(name: "Email", emoji: "✉️", color: .blue)
    let office = Category(name: "Office", emoji: "🏢", color: .green)

    func makeClips() -> [Clip] {
        var signature = Clip(title: "Email signature", content: "Sam Rivera\nOperations Manager · Example Co.", kind: .text, categoryID: email.id, tags: ["work"], isPinned: true)
        signature.updatedAt = now.addingTimeInterval(-33 * 60)
        var standup = Clip(title: "Team standup link", content: "https://meet.example.com/daily-standup", kind: .link, tags: ["meetings"])
        standup.updatedAt = now.addingTimeInterval(-36 * 60)
        var address = Clip(title: "Office address", content: "123 Market Street, Suite 200", kind: .text, categoryID: office.id)
        address.updatedAt = now.addingTimeInterval(-30 * 86400)
        address.reminder = Reminder(date: now.addingTimeInterval(3600))
        var café = Clip(title: "Café wifi", content: "password123", kind: .text)
        café.updatedAt = now.addingTimeInterval(-60)
        return [standup, address, signature, café]
    }

    func results(_ query: String, _ filter: ClipFilter = .all) -> [String] {
        SearchEngine.results(in: makeClips(), query: query, filter: filter, categories: [email, office], now: now).map(\.title)
    }

    func testEmptyQueryPinnedFirstThenRecent() {
        XCTAssertEqual(results(""), ["Email signature", "Café wifi", "Team standup link", "Office address"])
    }

    func testMatchesTitleContentTagsAndCategory() {
        XCTAssertEqual(results("standup"), ["Team standup link"])
        XCTAssertEqual(results("market"), ["Office address"])
        XCTAssertEqual(results("#work"), ["Email signature"])
        XCTAssertEqual(results("office"), ["Office address"])
    }

    func testCaseAndDiacriticInsensitive() {
        XCTAssertEqual(results("CAFE"), ["Café wifi"])
    }

    func testAllTermsMustMatch() {
        XCTAssertEqual(results("sam manager"), ["Email signature"])
        XCTAssertEqual(results("sam standup"), [])
    }

    func testFilters() {
        XCTAssertEqual(results("", .pinned), ["Email signature"])
        XCTAssertEqual(results("", .category(office.id)), ["Office address"])
        XCTAssertEqual(results("", .kind(.link)), ["Team standup link"])
        XCTAssertEqual(results("", .tag("meetings")), ["Team standup link"])
        XCTAssertEqual(results("", .reminders), ["Office address"])
        XCTAssertEqual(results("", .recent), ["Café wifi", "Email signature", "Team standup link"])
    }
}

final class WidgetSupportTests: XCTestCase {
    func testWidgetClipsPinnedFirstAndLimited() {
        let cat = Category(name: "Email", emoji: "✉️", color: .purple)
        var a = Clip(title: "A", content: "line1\nline2", kind: .text, categoryID: cat.id)
        a.updatedAt = Date(timeIntervalSince1970: 300)
        var b = Clip(title: "B", content: "", kind: .image, isPinned: true)
        b.updatedAt = Date(timeIntervalSince1970: 100)
        var c = Clip(title: "C", content: "x", kind: .text)
        c.updatedAt = Date(timeIntervalSince1970: 200)
        let snapshot = LibrarySnapshot(clips: [a, b, c], categories: [cat])

        let clips = WidgetClip.make(from: snapshot, limit: 2)
        XCTAssertEqual(clips.map(\.title), ["B", "A"])
        XCTAssertEqual(clips[0].subtitle, "Image")
        XCTAssertEqual(clips[1].subtitle, "line1 line2")
        XCTAssertEqual(clips[1].color, .purple)
        XCTAssertTrue(WidgetClip.make(from: snapshot, limit: 0).isEmpty)
    }

    func testCopyLogRecordsAndDrains() {
        let suite = "copycat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let id = UUID()
        WidgetCopyLog.record(id, at: Date(timeIntervalSince1970: 10), defaults: defaults)
        WidgetCopyLog.record(id, at: Date(timeIntervalSince1970: 20), defaults: defaults)
        XCTAssertEqual(WidgetCopyLog.last(defaults: defaults)?.date, Date(timeIntervalSince1970: 20))
        XCTAssertEqual(WidgetCopyLog.drain(defaults: defaults).count, 2)
        XCTAssertTrue(WidgetCopyLog.drain(defaults: defaults).isEmpty)
    }
}
