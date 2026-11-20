import XCTest
@testable import StayCleanCore

final class SelfTestTests: XCTestCase {
    private static let report = SelfTest().run()

    func testEverySampleIsRecognised() {
        let report = SelfTestTests.report
        for outcome in report.outcomes {
            XCTAssertTrue(outcome.passed, "missed: \(outcome.name) (\(outcome.recognised) of \(outcome.planted))")
        }
        XCTAssertTrue(report.passed)
        XCTAssertEqual(report.planted, report.recognised)
    }

    func testEveryBuiltInIndicatorHasASample() {
        let campaigns = SelfTestTests.report.outcomes.filter { $0.group == SelfTest.campaignsGroup }
        XCTAssertEqual(campaigns.count, IndicatorSet.builtIn.campaigns.count)
        let expected = IndicatorSet.builtIn.campaigns.reduce(0) { $0 + $1.indicatorCount - $1.processPatterns.count }
        XCTAssertEqual(campaigns.reduce(0) { $0 + $1.planted }, expected)
    }

    func testEveryMachineCheckHasAtLeastOneSample() {
        let covered = Set(MachineSample.all(indicators: .builtIn).map(\.check.id))
        XCTAssertEqual(covered, Set(MachineScanner.standardChecks.map(\.id)))
    }

    func testCampaignAddedByTheUserIsTestedToo() {
        let extra = IndicatorSet(campaigns: [Campaign(
            id: "mine", name: "Mine", firstSeen: "2026-11", summary: "",
            strings: ["unique-sample-token"], fileNames: ["mine-payload.js"],
            homePaths: [".mine-staging"], packages: ["mine-package@1.0.0"]
        )])
        let report = SelfTest(indicators: IndicatorSet.builtIn.merging(extra)).run()
        let mine = report.outcomes.first { $0.name.hasPrefix("Mine: ") }
        XCTAssertEqual(mine?.planted, 4)
        XCTAssertEqual(mine?.recognised, 4)
    }

    func testIndicatorThatCannotMatchIsReportedAsMissed() {
        // Without a version this entry can never equal an installed package. The loader
        // rejects it in a file; here it stands in for any indicator that stops working.
        let broken = IndicatorSet(campaigns: [Campaign(
            id: "broken", name: "Broken", firstSeen: "", summary: "", packages: ["no-version"]
        )])
        let report = SelfTest(indicators: broken).run()
        XCTAssertFalse(report.passed)
        XCTAssertTrue(report.text().contains("MISS  Broken: 1 compromised release"))
        XCTAssertTrue(report.summary.hasPrefix("SELF-TEST FAILED"))
    }

    func testReportTextListsGroupsAndTheResult() {
        let text = SelfTestTests.report.text()
        XCTAssertTrue(text.contains("== \(SelfTest.campaignsGroup)\n"))
        XCTAssertTrue(text.contains("== \(SelfTest.cleanGroup)\n"))
        XCTAssertTrue(text.contains("ok    modified npm command\n"))
        XCTAssertTrue(text.hasSuffix("SELF-TEST passed  (\(SelfTestTests.report.planted) of \(SelfTestTests.report.planted) samples recognised)\n"))
        XCTAssertFalse(text.contains("\u{1B}["))
    }

    func testNothingIsLeftBehind() throws {
        _ = SelfTest().run()
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
            .filter { $0.hasPrefix("stayclean-selftest-") }
        XCTAssertEqual(leftovers, [])
    }
}
