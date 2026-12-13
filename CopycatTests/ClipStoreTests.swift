import XCTest
import UserNotifications
@testable import Copycat

final class FakeNotificationCenter: NotificationScheduling {
    var added: [UNNotificationRequest] = []
    var removed: [String] = []

    func add(_ request: UNNotificationRequest) async throws { added.append(request) }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) { removed.append(contentsOf: identifiers) }
    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {}
}

final class ClipStoreTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func makeStore(now: Date = Date()) -> ClipStore {
        ClipStore(
            storage: FileLibraryStorage(directory: dir),
            images: ImageStore(directory: dir.appendingPathComponent("Images")),
            scheduler: nil,
            now: { now }
        )
    }

    func testFirstLaunchSeedsDefaultCategories() {
        let store = makeStore()
        XCTAssertEqual(store.categories.map(\.name), ["Email", "Meetings", "Clients", "Links", "Office", "Personal"])
        XCTAssertTrue(store.clips.isEmpty)
    }

    func testAddPersistsAcrossLaunches() {
        let store = makeStore()
        let category = store.categories[0]
        store.add(Clip(title: "Work email", content: "hi@teostudio.mx", kind: .text, categoryID: category.id, tags: ["#Work", "work"]))

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.clips.count, 1)
        XCTAssertEqual(reloaded.clips[0].title, "Work email")
        XCTAssertEqual(reloaded.clips[0].tags, ["work"])
        XCTAssertEqual(reloaded.clips[0].categoryID, category.id)
        XCTAssertEqual(reloaded.count(in: category.id), 1)
    }

    func testUpdatePinCopyAndDelete() {
        let store = makeStore()
        var clip = store.add(Clip(title: "A", content: "alpha", kind: .text))
        clip.content = "beta"
        store.update(clip)
        XCTAssertEqual(store.clip(id: clip.id)?.content, "beta")

        store.togglePin(clip.id)
        XCTAssertEqual(store.pinnedClips.map(\.id), [clip.id])

        store.markCopied(clip.id)
        store.markCopied(clip.id)
        XCTAssertEqual(store.clip(id: clip.id)?.copyCount, 2)
        XCTAssertNotNil(store.clip(id: clip.id)?.lastCopiedAt)

        store.delete(clip.id)
        XCTAssertNil(store.clip(id: clip.id))
        XCTAssertTrue(makeStore().clips.isEmpty)
    }

    func testDeletingCategoryKeepsClipsUncategorised() {
        let store = makeStore()
        let category = store.addCategory(name: " Banking ", emoji: "🏦", color: .teal)
        XCTAssertEqual(category.name, "Banking")
        let clip = store.add(Clip(title: "Swift", content: "BCMRMXMMPYM", kind: .text, categoryID: category.id))
        store.deleteCategory(category.id)
        XCTAssertNil(store.category(id: category.id))
        XCTAssertNil(store.clip(id: clip.id)?.categoryID)
    }

    func testTagCountsAndRemoveTag() {
        let store = makeStore()
        store.add(Clip(title: "1", content: "x", kind: .text, tags: ["work", "email"]))
        store.add(Clip(title: "2", content: "y", kind: .text, tags: ["work"]))
        XCTAssertEqual(store.tagCounts.map(\.tag), ["work", "email"])
        XCTAssertEqual(store.tagCounts.first?.count, 2)
        store.removeTag("work")
        XCTAssertEqual(store.tagCounts.map(\.tag), ["email"])
    }

    func testPruneExpiredRemindersKeepsRepeating() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let store = makeStore(now: now)
        let expired = store.add(Clip(title: "old", content: "x", kind: .text, reminder: Reminder(date: now.addingTimeInterval(-60))))
        let daily = store.add(Clip(title: "daily", content: "y", kind: .text, reminder: Reminder(date: now.addingTimeInterval(-86400 * 2 + 1200), repeatRule: .daily)))
        let future = store.add(Clip(title: "soon", content: "z", kind: .text, reminder: Reminder(date: now.addingTimeInterval(600))))
        store.pruneExpiredReminders()
        XCTAssertNil(store.clip(id: expired.id)?.reminder)
        XCTAssertNotNil(store.clip(id: daily.id)?.reminder)
        XCTAssertNotNil(store.clip(id: future.id)?.reminder)
        XCTAssertEqual(store.upcomingReminders.map(\.title), ["soon", "daily"])
    }

    func testImageFilesAreCleanedUp() throws {
        let store = makeStore()
        let file = try store.images.save(Data([0xFF, 0xD8, 0xFF]))
        let clip = store.add(Clip(title: "pic", content: "", kind: .image, imageFilename: file))
        XCTAssertNotNil(store.images.data(for: file))
        store.delete(clip.id)
        XCTAssertNil(store.images.data(for: file))
    }

    func testExportRoundTrips() throws {
        let store = makeStore()
        store.add(Clip(title: "Link", content: "https://example.com", kind: .link))
        let data = try store.exportData()
        let snapshot = try FileLibraryStorage.decoder().decode(LibrarySnapshot.self, from: data)
        XCTAssertEqual(snapshot.clips.count, 1)
        XCTAssertEqual(snapshot.categories.count, 6)
    }

    func testCorruptFileFallsBackToDefaults() throws {
        try Data("not json".utf8).write(to: dir.appendingPathComponent("library.json"))
        let store = makeStore()
        XCTAssertNotNil(store.lastError)
        XCTAssertEqual(store.categories.count, 6)
    }
}

final class ReminderSchedulerTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testSyncSchedulesFutureReminder() async {
        let center = FakeNotificationCenter()
        let scheduler = ReminderScheduler(center: center)
        let clip = Clip(title: "Pay rent", content: "IBAN 123", kind: .text, reminder: Reminder(date: now.addingTimeInterval(3600)))
        await scheduler.sync(clip, now: now)
        XCTAssertEqual(center.added.count, 1)
        let request = center.added[0]
        XCTAssertEqual(request.identifier, ReminderScheduler.identifier(for: clip.id))
        XCTAssertEqual(request.content.title, "Pay rent")
        XCTAssertEqual(request.content.body, "IBAN 123")
        XCTAssertEqual(request.content.categoryIdentifier, ReminderConstants.categoryIdentifier)
        XCTAssertEqual(request.content.userInfo[ReminderConstants.clipIDKey] as? String, clip.id.uuidString)
        XCTAssertEqual((request.trigger as? UNCalendarNotificationTrigger)?.repeats, false)
        XCTAssertEqual(center.removed, [ReminderScheduler.identifier(for: clip.id)])
    }

    func testRepeatingTriggerRepeats() async {
        let center = FakeNotificationCenter()
        let scheduler = ReminderScheduler(center: center)
        let clip = Clip(title: "Standup", content: "link", kind: .text, reminder: Reminder(date: now.addingTimeInterval(-86400), repeatRule: .daily))
        await scheduler.sync(clip, now: now)
        XCTAssertEqual((center.added.first?.trigger as? UNCalendarNotificationTrigger)?.repeats, true)
    }

    func testPastOrMissingReminderOnlyCancels() async {
        let center = FakeNotificationCenter()
        let scheduler = ReminderScheduler(center: center)
        await scheduler.sync(Clip(title: "x", content: "x", kind: .text, reminder: Reminder(date: now.addingTimeInterval(-10))), now: now)
        await scheduler.sync(Clip(title: "y", content: "y", kind: .text), now: now)
        XCTAssertTrue(center.added.isEmpty)
        XCTAssertEqual(center.removed.count, 2)
    }
}

final class WidgetCopyApplyTests: XCTestCase {
    func testApplyWidgetCopiesUpdatesCounts() {
        let store = ClipStore(storage: MemoryLibraryStorage(), images: ImageStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)), scheduler: nil)
        let clip = store.add(Clip(title: "x", content: "x", kind: .text))
        let when = Date().addingTimeInterval(100)
        store.applyWidgetCopies([.init(clipID: clip.id, date: when), .init(clipID: UUID(), date: when)])
        XCTAssertEqual(store.clip(id: clip.id)?.copyCount, 1)
        XCTAssertEqual(store.clip(id: clip.id)?.lastCopiedAt, when)
    }
}
