import XCTest
@testable import Copycat

final class ClipTextTests: XCTestCase {
    func testTitleUsesCustomTitleFirst() {
        XCTAssertEqual(ClipText.displayTitle(custom: "  Notes ", content: "Body", kind: .text), "Notes")
    }

    func testTitleFallsBackToFirstNonEmptyLine() {
        XCTAssertEqual(ClipText.displayTitle(custom: "", content: "\n\n  Hello world  \nsecond", kind: .text), "Hello world")
        XCTAssertEqual(ClipText.displayTitle(custom: "", content: "   ", kind: .text), "Untitled")
    }

    func testLongTitlesAreClamped() {
        let long = String(repeating: "a", count: 200)
        let title = ClipText.displayTitle(custom: "", content: long, kind: .text)
        XCTAssertEqual(title.count, ClipText.maxTitleLength)
        XCTAssertTrue(title.hasSuffix("…"))
    }

    func testLinkTitleIsHostAndPath() {
        XCTAssertEqual(ClipText.displayTitle(custom: "", content: "https://www.example.com/a/b", kind: .link), "example.com/a/b")
        XCTAssertEqual(ClipText.displayTitle(custom: "", content: "https://example.com/", kind: .link), "example.com")
    }

    func testImageTitle() {
        XCTAssertEqual(ClipText.displayTitle(custom: "", content: "", kind: .image), "Image")
        XCTAssertEqual(ClipText.displayTitle(custom: "", content: "Receipt", kind: .image), "Receipt")
    }

    func testParseTags() {
        XCTAssertEqual(ClipText.parseTags("#Work, design  #work #e-mail"), ["work", "design", "e-mail"])
        XCTAssertEqual(ClipText.parseTags("  , # "), [])
    }

    func testNormalizedURL() {
        XCTAssertEqual(ClipText.normalizedURL("https://a.com/x")?.absoluteString, "https://a.com/x")
        XCTAssertEqual(ClipText.normalizedURL("linear.app/copycat/issue/CC-112")?.absoluteString,
                       "https://linear.app/copycat/issue/CC-112")
        XCTAssertNil(ClipText.normalizedURL("just some words"))
        XCTAssertNil(ClipText.normalizedURL("hello"))
        XCTAssertNil(ClipText.normalizedURL("ftp://a.com"))
    }

    func testSearchMatchesEveryWordAcrossFields() {
        XCTAssertTrue(ClipText.matches(query: "", title: "x", content: "", tags: [], category: nil))
        XCTAssertTrue(ClipText.matches(query: "trade notes", title: "Trade timing notes", content: "", tags: [], category: nil))
        XCTAssertTrue(ClipText.matches(query: "#work", title: "A", content: "", tags: ["work"], category: nil))
        XCTAssertTrue(ClipText.matches(query: "clients", title: "A", content: "", tags: [], category: "Clients"))
        XCTAssertTrue(ClipText.matches(query: "cafe", title: "Café", content: "", tags: [], category: nil))
        XCTAssertFalse(ClipText.matches(query: "trade missing", title: "Trade timing notes", content: "", tags: [], category: nil))
    }

    func testImportedTextBecomesLinkWhenItIsAURL() {
        XCTAssertEqual(ClipboardImporter.imported(text: " https://a.com ")?.kind, .link)
        XCTAssertEqual(ClipboardImporter.imported(text: "Hello there")?.kind, .text)
        XCTAssertNil(ClipboardImporter.imported(text: "   "))
    }

    func testDeepLinksRoundTrip() {
        let id = UUID()
        for link in [DeepLink.newClip, .saveClipboard, .open(id), .copy(id)] {
            XCTAssertEqual(DeepLink(url: link.url), link)
        }
        XCTAssertNil(DeepLink(url: URL(string: "copycat://clip/not-a-uuid")!))
        XCTAssertNil(DeepLink(url: URL(string: "https://example.com")!))
    }

    func testLineCountIgnoresBlankEdges() {
        XCTAssertEqual(ClipText.lineCount(""), 0)
        XCTAssertEqual(ClipText.lineCount("one"), 1)
        XCTAssertEqual(ClipText.lineCount("\n\none\ntwo\n\nthree\n\n"), 4)
    }

    func testLengthHint() {
        XCTAssertEqual(ClipText.lengthHint(content: "a\nb\nc", kind: .text), "3 lines")
        XCTAssertEqual(ClipText.lengthHint(content: "a", kind: .text), "1 line")
        XCTAssertEqual(ClipText.lengthHint(content: "", kind: .text), "1 line")
        XCTAssertEqual(ClipText.lengthHint(content: "https://a.com", kind: .link), "Link")
        XCTAssertEqual(ClipText.lengthHint(content: "", kind: .image), "Image")
    }

    func testSizeSummary() {
        XCTAssertEqual(ClipText.sizeSummary(content: "ab\ncd", kind: .text), "2 lines · 5 characters")
        XCTAssertEqual(ClipText.sizeSummary(content: "x", kind: .text), "1 line · 1 character")
        XCTAssertEqual(ClipText.sizeSummary(content: "https://a.com", kind: .link), "Link · 13 characters")
    }
}
