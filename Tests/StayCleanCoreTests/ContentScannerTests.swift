import XCTest
@testable import StayCleanCore

final class ContentScannerTests: XCTestCase {
    private let scanner = ContentScanner(markers: [
        .init(campaign: "test-campaign", text: "EVIL_" + "MARKER"),
        .init(campaign: "other", text: "second-" + "marker")
    ])

    private func scan(_ text: String, _ checks: ContentScanner.Checks = .all) -> Set<ContentHit> {
        scanner.scan(Data(text.utf8), checks: checks)
    }

    private func spaces(_ count: Int) -> String {
        String(repeating: " ", count: count)
    }

    func testCleanSourceHasNoHits() {
        XCTAssertEqual(scan("module.exports = { presets: ['next/babel'] };\n"), [])
    }

    func testFindsMarkerAndNamesItsCampaign() {
        let hits = scan("const a = 1; // EVIL_" + "MARKER")
        XCTAssertEqual(hits, [.marker(campaign: "test-campaign", text: "EVIL_" + "MARKER")])
    }

    func testFindsPaddingBeforeCode() {
        XCTAssertEqual(scan("module.exports = {};" + spaces(300) + "run()\n"), [.padding])
    }

    func testPaddingJustUnderThresholdIsIgnored() {
        XCTAssertEqual(scan("a" + spaces(299) + "b"), [])
    }

    func testTrailingSpacesAtEndOfLineAreNotPadding() {
        XCTAssertEqual(scan("a" + spaces(400) + "\nb"), [])
        XCTAssertEqual(scan("a" + spaces(400) + "\r\nb"), [])
        XCTAssertEqual(scan("a" + spaces(400)), [])
    }

    func testFindsBidiOverride() {
        XCTAssertEqual(scan("if (isAdmin\u{202E}) {"), [.bidiControl])
        XCTAssertEqual(scan("x\u{2066}y"), [.bidiControl])
    }

    func testOrdinaryRightToLeftTextIsNotFlagged() {
        XCTAssertEqual(scan("const title = 'خانه‌ی کارگر'; // \u{200C} zero-width non-joiner"), [])
    }

    func testFindsLongRunOfInvisibleCharacters() {
        let hidden = String(repeating: "\u{E0101}", count: 16)
        XCTAssertEqual(scan("const s = '\(hidden)';"), [.invisibleText])
    }

    func testFindsHiddenTagCharacters() {
        let hidden = String(String.UnicodeScalarView((0..<20).map { _ in Unicode.Scalar(0xE0061)! }))
        XCTAssertEqual(scan("Summarise this file.\(hidden)"), [.invisibleText])
    }

    func testShortInvisibleRunsLikeFlagEmojiAreIgnored() {
        XCTAssertEqual(scan("🏴󠁧󠁢󠁥󠁮󠁧󠁿 and 🏴󠁧󠁢󠁳󠁣󠁴󠁿"), [])
    }

    func testInvisibleRunIsBrokenByVisibleText() {
        let half = String(repeating: "\u{E0101}", count: 10)
        XCTAssertEqual(scan(half + "x" + half), [])
    }

    func testChecksCanBeLimitedToMarkers() {
        let text = "EVIL_" + "MARKER" + spaces(500) + "x\u{202E}"
        XCTAssertEqual(scan(text, .markers), [.marker(campaign: "test-campaign", text: "EVIL_" + "MARKER")])
        XCTAssertEqual(scan(text, [.padding]), [.padding])
    }

    func testReportsSeveralHitsAtOnce() {
        let text = "second-" + "marker" + spaces(300) + "x"
        XCTAssertEqual(scan(text), [.marker(campaign: "other", text: "second-" + "marker"), .padding])
    }

    func testScannerWithoutMarkersStillFindsTricks() {
        let empty = ContentScanner(markers: [])
        XCTAssertEqual(empty.scan(Data(("a" + spaces(300) + "b").utf8)), [.padding])
    }

    // MARK: Obfuscation

    func testFindsTextThatIsDecodedAndRun() {
        XCTAssertEqual(scan("eval(" + "atob('Y29uc29sZS5sb2coMSk='))"), [.decodeAndRun])
        XCTAssertEqual(scan("new Function(" + "Buffer.from(blob, 'base64').toString())()"), [.decodeAndRun])
        XCTAssertEqual(scan("eval(" + "String.fromCharCode(97, 108, 101, 114, 116))"), [.decodeAndRun])
    }

    func testDecodingOrRunningAloneIsNotFlagged() {
        XCTAssertEqual(scan("const text = atob(payload); const data = Buffer.from(text, 'utf8');"), [])
        XCTAssertEqual(scan("const add = new Function('a', 'b', 'return a + b');"), [])
    }

    func testFindsMachineScrambledNames() {
        let names = (0..<50).map { "var _0x" + String(0x1a2b + $0, radix: 16) + "=1;" }.joined()
        XCTAssertEqual(scan(names), [.obfuscatedNames])
    }

    func testAFewScrambledLookingNamesAreIgnored() {
        let names = (0..<49).map { "var _0x" + String(0x1a2b + $0, radix: 16) + "=1;" }.joined()
        XCTAssertEqual(scan(names + " const _0xab = 1; const mask_0x = 2; const _0xzz99 = 3;"), [])
    }

    func testObfuscationCanBeLeftOut() {
        XCTAssertEqual(scan("eval(" + "atob(x))", [.markers, .padding, .unicode]), [])
    }
}
