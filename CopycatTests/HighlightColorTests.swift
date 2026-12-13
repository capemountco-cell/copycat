import XCTest
@testable import Copycat

final class HighlightColorTests: XCTestCase {
    func testSixColoursAvoidPinnedReminderAndDelete() {
        XCTAssertEqual(HighlightColor.allCases.count, 6)
        let reserved: Set<UInt32> = [0xFACC15, 0xF5B44A, 0xD93036]
        XCTAssertTrue(Set(HighlightColor.allCases.map(\.hex)).isDisjoint(with: reserved))
    }

    func testStoredValuesFallBackToGreen() {
        XCTAssertEqual(HighlightColor(stored: "blue"), .blue)
        XCTAssertEqual(HighlightColor(stored: nil), .green)
        XCTAssertEqual(HighlightColor(stored: "chartreuse"), .green)
    }

    func testNames() {
        XCTAssertEqual(HighlightColor.purple.name, "Purple")
    }

    func testClipHighlightOnlyWhenHighlighted() {
        let clip = Clip(kind: .text, content: "x")
        clip.highlightColor = .pink
        XCTAssertNil(clip.highlight)
        clip.highlighted = true
        XCTAssertEqual(clip.highlight, .pink)
    }
}
