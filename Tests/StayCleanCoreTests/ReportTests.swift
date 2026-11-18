import XCTest
@testable import StayCleanCore

final class ReportTests: XCTestCase {
    private func report(_ findings: [Finding], kind: ScanReport.Kind = .machine) -> ScanReport {
        ScanReport(
            kind: kind,
            target: kind == .machine ? "test-mac" : "/repos/app",
            toolVersion: "9.9.9",
            startedAt: Date(timeIntervalSince1970: 1_800_000_000),
            finishedAt: Date(timeIntervalSince1970: 1_800_000_060),
            sections: [
                SectionResult(id: "first", title: "First section", findings: findings),
                SectionResult(id: "empty", title: "Second section", findings: [])
            ]
        )
    }

    private let mixed: [Finding] = [
        .ok("all fine"),
        .info("worth knowing", path: "/a/b"),
        .warning("look at this"),
        .bad("payload here", path: "/x/y.js", campaign: "c")
    ]

    // MARK: Verdict

    func testVerdictFollowsTheWorstFinding() {
        XCTAssertEqual(report([.ok("a"), .info("b")]).verdict, .clean)
        XCTAssertEqual(report([.ok("a"), .warning("b")]).verdict, .warnings)
        XCTAssertEqual(report(mixed).verdict, .infected)
        XCTAssertEqual(report([]).verdict, .clean)
    }

    func testExitCodesMatchTheShellScanners() {
        XCTAssertEqual(Verdict.clean.exitCode, 0)
        XCTAssertEqual(Verdict.infected.exitCode, 1)
        XCTAssertEqual(Verdict.warnings.exitCode, 2)
    }

    func testSeverityOrderAndSectionWorst() {
        XCTAssertEqual(Severity.allCases.sorted(), [.ok, .info, .warning, .bad])
        XCTAssertEqual(SectionResult(id: "s", title: "S", findings: mixed).worst, .bad)
        XCTAssertEqual(SectionResult(id: "s", title: "S", findings: []).worst, .ok)
    }

    // MARK: Text

    func testTextListsSectionsFindingsAndResult() {
        let text = ReportFormatter().text(report(mixed))
        XCTAssertEqual(text, """
        == First section
        ok    all fine
        info  worth knowing: /a/b
        WARN  look at this
        BAD   payload here: /x/y.js
        == Second section

        RESULT INFECTED  (1 bad, 1 warnings)
        Stop: don't run npm, node or builds on this machine until it is cleaned.

        """)
    }

    func testQuietTextKeepsOnlyWhatNeedsAttention() {
        let text = ReportFormatter(quiet: true).text(report(mixed))
        XCTAssertEqual(text, """
        WARN  look at this
        BAD   payload here: /x/y.js

        RESULT INFECTED  (1 bad, 1 warnings)
        Stop: don't run npm, node or builds on this machine until it is cleaned.

        """)
    }

    func testCleanResultLineHasNoStopNotice() {
        let text = ReportFormatter().text(report([.ok("fine")]))
        XCTAssertTrue(text.hasSuffix("RESULT clean  (0 bad, 0 warnings)\n"))
    }

    func testInfectedRepositoryHasItsOwnStopNotice() {
        let text = ReportFormatter().text(report(mixed, kind: .repository))
        XCTAssertTrue(text.contains("Stop: do not install, build or open this repository."))
    }

    func testColourIsOnlyAddedWhenAsked() {
        XCTAssertFalse(ReportFormatter().text(report(mixed)).contains("\u{1B}["))
        let coloured = ReportFormatter(color: true).text(report(mixed))
        XCTAssertTrue(coloured.contains("\u{1B}[1;31mBAD\u{1B}[0m   payload here: /x/y.js"))
        XCTAssertTrue(coloured.contains("\u{1B}[1;31mRESULT INFECTED"))
    }

    // MARK: Markdown and JSON

    func testMarkdownReport() {
        let markdown = ReportFormatter().markdown(report([.warning("look at this")]))
        XCTAssertTrue(markdown.hasPrefix("# stayclean report: test-mac\n\n**Result: warnings** (0 bad, 1 warnings)."))
        XCTAssertTrue(markdown.contains("stayclean 9.9.9"))
        XCTAssertTrue(markdown.contains("## First section\n\n```\nWARN  look at this\n```\n"))
    }

    func testReportFileNameUsesFinishTime() {
        let name = ReportFormatter.fileName(for: report([]), timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(name, "stayclean-2027-01-15-0801.md")
    }

    func testJsonCarriesVerdictCountsAndFindings() throws {
        let json = ReportFormatter().json(report(mixed))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(object["verdict"] as? String, "INFECTED")
        XCTAssertEqual(object["bad"] as? Int, 1)
        XCTAssertEqual(object["warnings"] as? Int, 1)
        let body = try XCTUnwrap(object["report"] as? [String: Any])
        XCTAssertEqual(body["kind"] as? String, "machine")
        XCTAssertEqual(body["finishedAt"] as? String, "2027-01-15T08:01:00Z")
        let sections = try XCTUnwrap(body["sections"] as? [[String: Any]])
        let findings = try XCTUnwrap(sections[0]["findings"] as? [[String: Any]])
        XCTAssertEqual(findings[3]["path"] as? String, "/x/y.js")
        XCTAssertEqual(findings[3]["campaign"] as? String, "c")
    }

    func testReportSurvivesEncodingAndDecoding() throws {
        let original = report(mixed)
        let data = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(ScanReport.self, from: data), original)
    }
}
