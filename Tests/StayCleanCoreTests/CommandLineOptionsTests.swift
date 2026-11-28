import XCTest
@testable import StayCleanCore

final class CommandLineOptionsTests: XCTestCase {
    private func parse(_ arguments: String...) throws -> CommandLineOptions {
        try CommandLineOptions.parse(arguments)
    }

    private func assertUsageError(_ arguments: String..., contains text: String, line: UInt = #line) {
        XCTAssertThrowsError(try CommandLineOptions.parse(arguments), line: line) { error in
            XCTAssertTrue("\(error)".contains(text), "\(error)", line: line)
        }
    }

    func testNoArgumentsScansTheMachineAsText() throws {
        let options = try parse()
        XCTAssertEqual(options.command, .machine)
        XCTAssertEqual(options.format, .text)
        XCTAssertFalse(options.quiet)
        XCTAssertNil(options.reportDirectory)
        XCTAssertEqual(options.indicatorFiles, [])
    }

    func testScanWordIsOptional() throws {
        XCTAssertEqual(try parse("scan"), try parse())
    }

    func testRepositoryCommandTakesOneFolder() throws {
        XCTAssertEqual(try parse("repo", "/tmp/app").command, .repository("/tmp/app"))
        XCTAssertEqual(try parse("--quiet", "repo", "my folder", "--json").command, .repository("my folder"))
        assertUsageError("repo", contains: "exactly one folder")
        assertUsageError("repo", "a", "b", contains: "exactly one folder")
    }

    func testSelfTestCommandTakesNoArguments() throws {
        XCTAssertEqual(try parse("selftest").command, .selfTest)
        assertUsageError("selftest", "extra", contains: "unexpected argument extra")
    }

    func testOutputOptions() throws {
        XCTAssertEqual(try parse("--json").format, .json)
        XCTAssertEqual(try parse("--markdown").format, .markdown)
        XCTAssertTrue(try parse("--quiet").quiet)
    }

    func testReportOptions() throws {
        XCTAssertEqual(try parse("--report").reportDirectory, CommandLineOptions.defaultReportDirectory)
        XCTAssertEqual(try parse("--report-dir", "/tmp/r").reportDirectory, "/tmp/r")
        XCTAssertEqual(try parse("--report-dir", "/tmp/r", "--report").reportDirectory, "/tmp/r")
        assertUsageError("--report-dir", contains: "needs a value")
        assertUsageError("--report-dir", "--json", contains: "needs a value")
    }

    func testIndicatorFilesCanBeRepeated() throws {
        XCTAssertEqual(try parse("--indicators", "a.json", "--indicators", "b.json").indicatorFiles, ["a.json", "b.json"])
    }

    func testVersionAndHelpWinOverEverythingElse() throws {
        XCTAssertEqual(try parse("--version").command, .version)
        XCTAssertEqual(try parse("repo", "--help").command, .help)
        XCTAssertEqual(try parse("-h").command, .help)
    }

    func testIndicatorsCommand() throws {
        XCTAssertEqual(try parse("indicators").command, .indicators)
    }

    func testUnknownInputIsRejected() {
        assertUsageError("--frobnicate", contains: "unknown option --frobnicate")
        assertUsageError("clean", contains: "unknown command clean")
        assertUsageError("scan", "extra", contains: "unexpected argument extra")
    }

    func testUsageNamesEveryOption() {
        for option in ["--json", "--markdown", "--quiet", "--report", "--report-dir", "--indicators", "--version"] {
            XCTAssertTrue(CommandLineOptions.usage.contains(option), option)
        }
    }
}
