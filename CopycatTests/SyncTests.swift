import XCTest
import SwiftData
@testable import Copycat

final class SyncTests: XCTestCase {
    func testMergeIsLastWriterWins() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(SyncMerge.decide(localUpdatedAt: nil, remoteUpdatedAt: t), .insert)
        XCTAssertEqual(SyncMerge.decide(localUpdatedAt: t, remoteUpdatedAt: t.addingTimeInterval(1)), .update)
        XCTAssertEqual(SyncMerge.decide(localUpdatedAt: t, remoteUpdatedAt: t), .skip)
        XCTAssertEqual(SyncMerge.decide(localUpdatedAt: t, remoteUpdatedAt: t.addingTimeInterval(-5)), .skip)
    }

    func testPostgresTimestampsParse() {
        XCTAssertNotNil(SyncCoding.parse("2026-12-13T05:00:00.123456+00:00"))
        XCTAssertNotNil(SyncCoding.parse("2026-12-13T05:00:00Z"))
        XCTAssertNotNil(SyncCoding.parse("2026-12-13T05:00:00.5Z"))
        XCTAssertNil(SyncCoding.parse("yesterday"))
    }

    func testPayloadRoundTripsThroughJSONValue() throws {
        let payload = ClipPayload(kind: "link", content: "https://a.com", customTitle: "", categoryID: UUID(),
                                  tags: ["a"], pinned: true, remindAt: Date(timeIntervalSince1970: 1_800_000_000),
                                  repeatRule: "daily", createdAt: Date(timeIntervalSince1970: 1_799_000_000), hasImage: false,
                                  highlighted: true, sensitivity: "hidden", highlightColor: "purple")
        let value = try JSONValue.from(payload)
        XCTAssertEqual(try value.decode(ClipPayload.self), payload)
    }

    func testOldPayloadWithoutHighlightStillDecodes() throws {
        let old = ClipPayload(kind: "text", content: "x", customTitle: "", categoryID: nil, tags: [],
                              pinned: false, remindAt: nil, repeatRule: "once",
                              createdAt: Date(timeIntervalSince1970: 1_799_000_000), hasImage: false)
        let decoded = try JSONValue.from(old).decode(ClipPayload.self)
        XCTAssertNil(decoded.highlighted)
        XCTAssertNil(decoded.highlightColor)
        XCTAssertNil(decoded.parentID)
        XCTAssertNil(decoded.done)
        XCTAssertEqual(decoded.content, "x")
    }

    func testRecoveryCodeRoundTrip() {
        let creds = DeviceCredentials.generate()
        let code = RecoveryCode.make(creds)
        XCTAssertTrue(code.hasPrefix("CC1-"))
        XCTAssertEqual(RecoveryCode.parse(code), creds)
        XCTAssertEqual(RecoveryCode.parse("  \(code)\n"), creds)
        XCTAssertNil(RecoveryCode.parse("CC1-garbage"))
        XCTAssertNil(RecoveryCode.parse("hello"))
    }

    @MainActor
    func testApplyAndCollectChanges() throws {
        let container = try ModelContainer(for: Clip.self, ClipCategory.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let defaults = UserDefaults(suiteName: "copycat.tests.\(UUID().uuidString)")!
        let engine = SyncEngine(defaults: defaults)

        let id = UUID()
        let t1 = Date(timeIntervalSince1970: 1_800_000_000)
        let payload = ClipPayload(kind: "text", content: "Hello", customTitle: "", categoryID: nil, tags: [],
                                  pinned: false, remindAt: nil, repeatRule: "once", createdAt: t1, hasImage: false)
        let item = SyncItem(id: id, kind: .clip, payload: try JSONValue.from(payload), updatedAt: t1, deleted: false)

        XCTAssertEqual(try engine.apply([item], context: context), 1)
        XCTAssertEqual(try engine.apply([item], context: context), 0, "Same timestamp is skipped")

        var newer = item
        newer.updatedAt = t1.addingTimeInterval(10)
        newer.deleted = true
        XCTAssertEqual(try engine.apply([newer], context: context), 1)
        let clip = try XCTUnwrap(context.fetch(FetchDescriptor<Clip>()).first)
        XCTAssertNotNil(clip.deletedAt)
        XCTAssertEqual(clip.content, "Hello")

        let changes = try engine.localChanges(context: context, since: t1)
        XCTAssertEqual(changes.map(\.id), [id])
        XCTAssertTrue(changes[0].deleted)
        XCTAssertTrue(try engine.localChanges(context: context, since: t1.addingTimeInterval(60)).isEmpty)
    }
}
