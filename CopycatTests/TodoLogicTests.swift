import XCTest
import SwiftData
@testable import Copycat

final class TodoLogicTests: XCTestCase {
    func testBrainDumpSplitsLinesBulletsAndSemicolons() {
        let input = "call mom\n- buy milk and eggs\n2. email Sam about the invoice; book flights\n\n"
        XCTAssertEqual(TodoLogic.splitBrainDump(input),
                       ["Call mom", "Buy milk and eggs", "Email Sam about the invoice", "Book flights"])
    }

    func testBrainDumpSplitsCommasOnlyWhenEachPartIsATask() {
        XCTAssertEqual(TodoLogic.splitBrainDump("pick up dry cleaning, call the bank, water the plants"),
                       ["Pick up dry cleaning", "Call the bank", "Water the plants"])
        XCTAssertEqual(TodoLogic.splitBrainDump("buy milk, eggs, bread"), ["Buy milk, eggs, bread"])
    }

    func testBrainDumpSplitsSentencesAndDropsDuplicates() {
        XCTAssertEqual(TodoLogic.splitBrainDump("Call mom. Pay rent.\ncall mom\n[ ] Renew passport"),
                       ["Call mom", "Pay rent", "Renew passport"])
        XCTAssertEqual(TodoLogic.splitBrainDump("   \n  - \n"), [])
    }

    func testOneOffTodoExpiresOnceItsTimePasses() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(TodoLogic.isExpired(remindAt: now.addingTimeInterval(-60), rule: .once, now: now))
        XCTAssertTrue(TodoLogic.isExpired(remindAt: now, rule: .once, now: now))
        XCTAssertFalse(TodoLogic.isExpired(remindAt: now.addingTimeInterval(60), rule: .once, now: now))
        XCTAssertFalse(TodoLogic.isExpired(remindAt: nil, rule: .once, now: now), "No time: stays until ticked off")
        XCTAssertFalse(TodoLogic.isExpired(remindAt: now.addingTimeInterval(-60), rule: .daily, now: now),
                       "Repeating to-dos stay")
    }

    func testProgressLabel() {
        XCTAssertNil(TodoLogic.progress(done: 0, total: 0))
        XCTAssertEqual(TodoLogic.progress(done: 2, total: 5), "2 of 5 steps")
        XCTAssertEqual(TodoLogic.progress(done: 3, total: 3), "All 3 steps done")
    }

    func testEditorModesMapKinds() {
        XCTAssertEqual(EditorMode(.text), .text)
        XCTAssertEqual(EditorMode(.link), .media)
        XCTAssertEqual(EditorMode(.image), .media)
        XCTAssertEqual(EditorMode(.todo), .todo)
        XCTAssertEqual(ClipKind.todo.label, "To-do")
    }

    func testTodoTitleAndNotSecret() {
        let todo = Clip(kind: .todo, content: "Renew passport\nphotos first")
        XCTAssertEqual(todo.title, "Renew passport")
        XCTAssertTrue(todo.isTodo)
        XCTAssertFalse(todo.isSecret)
        XCTAssertFalse(todo.done)
        XCTAssertNil(todo.parentID)
    }

    func testTodoOrderPutsTimedFirstSoonestFirst() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let late = Clip(kind: .todo, content: "late", remindAt: base.addingTimeInterval(7200), createdAt: base)
        let soon = Clip(kind: .todo, content: "soon", remindAt: base.addingTimeInterval(600), createdAt: base)
        let noTime = Clip(kind: .todo, content: "none", createdAt: base.addingTimeInterval(100))
        let sorted = [noTime, late, soon].sorted(by: HomeView.todoOrder)
        XCTAssertEqual(sorted.map(\.content), ["soon", "late", "none"])
    }

    @MainActor
    func testStepsSyncWithTheirParent() throws {
        let container = try ModelContainer(for: Clip.self, ClipCategory.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let engine = SyncEngine(defaults: UserDefaults(suiteName: "copycat.tests.\(UUID().uuidString)")!)
        let parent = UUID()
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let payload = ClipPayload(kind: "todo", content: "Buy tape", customTitle: "", categoryID: nil, tags: [],
                                  pinned: false, remindAt: nil, repeatRule: "once", createdAt: t, hasImage: false,
                                  parentID: parent, done: true, sortIndex: 3)
        let item = SyncItem(id: UUID(), kind: .clip, payload: try JSONValue.from(payload), updatedAt: t, deleted: false)
        XCTAssertEqual(try engine.apply([item], context: context), 1)
        let step = try XCTUnwrap(context.fetch(FetchDescriptor<Clip>()).first)
        XCTAssertEqual(step.kind, .todo)
        XCTAssertEqual(step.parentID, parent)
        XCTAssertTrue(step.done)
        XCTAssertEqual(step.sortIndex, 3)

        let pushed = try engine.localChanges(context: context, since: t.addingTimeInterval(-1))
        let back = try pushed[0].payload.decode(ClipPayload.self)
        XCTAssertEqual(back.parentID, parent)
        XCTAssertEqual(back.done, true)
        XCTAssertEqual(back.sortIndex, 3)
    }
}
