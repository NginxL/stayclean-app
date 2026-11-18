import XCTest
@testable import StayCleanCore

final class ScanSummaryTests: XCTestCase {
    private func summary(_ kind: ScanReport.Kind, _ findings: [Finding]...) -> ScanSummary {
        let sections = findings.enumerated().map { SectionResult(id: "s\($0.offset)", title: "S", findings: $0.element) }
        return ScanSummary(report: ScanReport(
            kind: kind, target: "t", toolVersion: "1", startedAt: Date(), finishedAt: Date(), sections: sections
        ))
    }

    func testCleanMachine() {
        let result = summary(.machine, [.ok("a")], [.ok("b"), .info("c")])
        XCTAssertEqual(result.headline, "This Mac looks clean")
        XCTAssertTrue(result.detail.hasPrefix("2 of 2 checks passed."))
        XCTAssertEqual(result.symbol, "checkmark.shield.fill")
    }

    func testMachineWithWarningsCountsThem() {
        XCTAssertEqual(summary(.machine, [.warning("a")]).headline, "1 thing to look at")
        let two = summary(.machine, [.warning("a")], [.warning("b"), .ok("c")])
        XCTAssertEqual(two.headline, "2 things to look at")
        XCTAssertEqual(two.symbol, "exclamationmark.shield.fill")
    }

    func testInfectedMachineSaysStop() {
        let result = summary(.machine, [.bad("a"), .warning("b")])
        XCTAssertEqual(result.headline, "Backdoor found")
        XCTAssertTrue(result.detail.hasPrefix("Stop using npm"))
        XCTAssertEqual(result.symbol, "xmark.shield.fill")
    }

    func testCleanRepositoryMentionsThingsThatRunCode() {
        XCTAssertEqual(summary(.repository, [.ok("a")]).detail, "Nothing in this repository runs code on install or open.")
        XCTAssertTrue(summary(.repository, [.ok("a"), .info("b"), .info("c")]).detail.hasPrefix("2 items can run code"))
        XCTAssertTrue(summary(.repository, [.info("b")]).detail.hasPrefix("1 item can run code"))
    }

    func testRepositoryWithWarningsAndPayload() {
        XCTAssertEqual(summary(.repository, [.warning("a")]).headline, "1 thing to look at first")
        let infected = summary(.repository, [.bad("a")])
        XCTAssertEqual(infected.headline, "Payload found")
        XCTAssertEqual(infected.detail, "Do not install, build or open this repository.")
    }
}
