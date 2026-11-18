import XCTest
@testable import StayCleanCore

final class ByteMatcherTests: XCTestCase {
    private func matches(_ patterns: [String], in text: String) -> Set<Int> {
        ByteMatcher(strings: patterns).matches(in: Data(text.utf8))
    }

    func testFindsEveryPatternThatOccurs() {
        XCTAssertEqual(matches(["he", "she", "his", "hers"], in: "ushers"), [0, 1, 3])
    }

    func testReportsNothingForCleanInput() {
        XCTAssertEqual(matches(["needle", "pin"], in: "a haystack with no sharp objects"), [])
    }

    func testFindsPatternThatIsSuffixOfAnother() {
        XCTAssertEqual(matches(["abcd", "bc"], in: "xxabcxx"), [1])
    }

    func testFindsPatternAfterPartialMatchRestarts() {
        XCTAssertEqual(matches(["aab"], in: "aaab"), [0])
    }

    func testFindsPatternAtStartAndEnd() {
        XCTAssertEqual(matches(["start", "end"], in: "start middle end"), [0, 1])
    }

    func testIgnoresEmptyPatterns() {
        XCTAssertEqual(matches(["", "x"], in: "x"), [1])
    }

    func testHandlesNoPatterns() {
        XCTAssertEqual(matches([], in: "anything"), [])
    }

    func testMatchesNonAsciiBytes() {
        XCTAssertEqual(matches(["سلام"], in: "می‌گوید سلام دنیا"), [0])
    }
}
