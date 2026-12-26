import XCTest
import SwiftData
@testable import Copycat

final class CategoryPickTests: XCTestCase {
    let a = UUID(), b = UUID(), c = UUID()

    func testToggleAddsAndRemovesKeepingOrder() {
        var ids: [UUID] = []
        ids = CategoryPick.toggle(a, in: ids)
        ids = CategoryPick.toggle(b, in: ids)
        XCTAssertEqual(ids, [a, b])
        ids = CategoryPick.toggle(a, in: ids)
        XCTAssertEqual(ids, [b])
    }

    func testRawRoundTripAndLegacyFallback() {
        XCTAssertEqual(CategoryPick.ids(raw: CategoryPick.raw([a, b, a]), legacy: nil), [a, b])
        XCTAssertEqual(CategoryPick.ids(raw: "", legacy: c), [c], "Clips saved by older versions keep their category")
        XCTAssertEqual(CategoryPick.ids(raw: "", legacy: nil), [])
        XCTAssertEqual(CategoryPick.ids(raw: "junk,\(a.uuidString)", legacy: nil), [a])
    }

    func testLabel() {
        XCTAssertNil(CategoryPick.label([]))
        XCTAssertEqual(CategoryPick.label(["Email"]), "Email")
        XCTAssertEqual(CategoryPick.label(["Email", "Clients"]), "Email, Clients")
        XCTAssertEqual(CategoryPick.label(["Email", "Clients", "Apps"]), "Email +2")
    }

    func testAppsAndDomainsAddedOnlyWhenMissing() {
        XCTAssertEqual(CategoryPick.missing(["Apps", "Domains"], existing: ["Email", "domains"]), ["Apps"])
        XCTAssertTrue(ClipCategory.defaults.map(\.0).contains("Apps"))
        XCTAssertTrue(ClipCategory.defaults.map(\.0).contains("Domains"))
    }

    func testFilterShowsClipsInAnyPickedCategory() {
        XCTAssertTrue(CategoryPick.shows([], filter: []), "All")
        XCTAssertTrue(CategoryPick.shows([a], filter: [a, b]))
        XCTAssertTrue(CategoryPick.shows([b, c], filter: [a, b]))
        XCTAssertFalse(CategoryPick.shows([c], filter: [a, b]))
        XCTAssertFalse(CategoryPick.shows([], filter: [a]))
    }

    func testBrandIsADefaultAndReachesOlderInstalls() {
        XCTAssertTrue(ClipCategory.defaults.map(\.0).contains("Brand"))
        XCTAssertEqual(ClipCategory.addedLater.last?.items.map(\.0), ["Brand"])
        XCTAssertEqual(Set(ClipCategory.addedLater.map(\.key)).count, ClipCategory.addedLater.count)
    }

    func testClipKeepsFirstCategoryForOlderVersions() {
        let clip = Clip(kind: .text, content: "x")
        clip.categoryIDs = [b, a]
        XCTAssertEqual(clip.categoryID, b)
        XCTAssertTrue(clip.isIn(a))
        clip.categoryIDs = []
        XCTAssertNil(clip.categoryID)
        XCTAssertFalse(clip.isIn(a))
    }

    @MainActor
    func testSyncCarriesAllCategoriesAndReadsOldPayloads() throws {
        let container = try ModelContainer(for: Clip.self, ClipCategory.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let engine = SyncEngine(defaults: UserDefaults(suiteName: "copycat.tests.\(UUID().uuidString)")!)
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let multi = ClipPayload(kind: "text", content: "multi", customTitle: "", categoryID: a, tags: [],
                                pinned: false, remindAt: nil, repeatRule: "once", createdAt: t, hasImage: false,
                                categoryIDs: [a, b])
        let old = ClipPayload(kind: "text", content: "old", customTitle: "", categoryID: c, tags: [],
                              pinned: false, remindAt: nil, repeatRule: "once", createdAt: t, hasImage: false)
        let items = try [multi, old].map {
            SyncItem(id: UUID(), kind: .clip, payload: try JSONValue.from($0), updatedAt: t, deleted: false)
        }
        XCTAssertEqual(try engine.apply(items, context: context), 2)
        let clips = try context.fetch(FetchDescriptor<Clip>())
        XCTAssertEqual(clips.first { $0.content == "multi" }?.categoryIDs, [a, b])
        XCTAssertEqual(clips.first { $0.content == "old" }?.categoryIDs, [c])

        let pushed = try engine.localChanges(context: context, since: t.addingTimeInterval(-1))
        let back = try pushed.map { try $0.payload.decode(ClipPayload.self) }.first { $0.content == "multi" }
        XCTAssertEqual(back?.categoryIDs, [a, b])
        XCTAssertEqual(back?.categoryID, a)
    }
}
