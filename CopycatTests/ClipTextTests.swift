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
        XCTAssertEqual(ClipboardImporter.quickClip(text: " Gate code 4821 ")?.content, "Gate code 4821")
        XCTAssertEqual(ClipboardImporter.quickClip(text: "example.com/menu")?.content, "https://example.com/menu")
        XCTAssertEqual(ClipboardImporter.quickClip(text: "example.com/menu")?.kind, .link)
        XCTAssertNil(ClipboardImporter.quickClip(text: "  "))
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

    func testPreviewSkipsTheLineUsedAsTitle() {
        XCTAssertEqual(ClipText.preview(custom: "", content: "Title\nline two\nline three", kind: .text), "line two\nline three")
        XCTAssertNil(ClipText.preview(custom: "", content: "Only one line", kind: .text))
        XCTAssertNil(ClipText.preview(custom: "", content: "   ", kind: .text))
    }

    func testPreviewShowsEverythingWithCustomTitleOrLink() {
        XCTAssertEqual(ClipText.preview(custom: "Password for iMac", content: "abc", kind: .text), "abc")
        XCTAssertEqual(ClipText.preview(custom: "", content: "https://a.com/x", kind: .link), "https://a.com/x")
        let long = String(repeating: "a", count: 120)
        XCTAssertEqual(ClipText.preview(custom: "", content: long, kind: .text), long)
    }

    func testSecretsAreDetectedByTitle() {
        XCTAssertTrue(ClipText.looksSecret(title: "Password for iMac", content: "hunter2", kind: .text))
        XCTAssertTrue(ClipText.looksSecret(title: "HELIUS_API_KEY_7", content: "abc", kind: .text))
        XCTAssertTrue(ClipText.looksSecret(title: "GitHub token", content: "x", kind: .text))
        XCTAssertFalse(ClipText.looksSecret(title: "Keynote outline", content: "Slides", kind: .text))
        XCTAssertFalse(ClipText.looksSecret(title: "Send mom $20 tomorrow", content: "Send mom $20 tomorrow", kind: .text))
        XCTAssertFalse(ClipText.looksSecret(title: "password reset link", content: "https://a.com", kind: .link))
    }

    func testSecretsAreDetectedByRandomContent() {
        XCTAssertTrue(ClipText.looksRandom("80e2c59981c62be40bc3ead9d3bc1f2a"))
        XCTAssertFalse(ClipText.looksRandom("VALERiCA STEELE"))
        XCTAssertFalse(ClipText.looksRandom("short1234"))
        XCTAssertFalse(ClipText.looksRandom("https://x.com/a/status/1341795057364439040"))
        XCTAssertFalse(ClipText.looksRandom("supercalifragilisticexpialidocious"))
    }

    func testMaskedTitle() {
        XCTAssertEqual(ClipText.maskedTitle("80e2c59981c62be40bc3e"), "80e2c5••••••")
    }
}
