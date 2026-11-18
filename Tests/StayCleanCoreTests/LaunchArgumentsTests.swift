import XCTest
@testable import StayCleanCore

final class LaunchArgumentsTests: XCTestCase {
    private let arguments = ["/Applications/StayClean.app/Contents/MacOS/StayClean", "--scan", "--repo=/Users/me/my app", "--empty="]

    func testFindsFlags() {
        XCTAssertTrue(LaunchArguments.has("--scan", in: arguments))
        XCTAssertFalse(LaunchArguments.has("--quiet", in: arguments))
    }

    func testProgramPathIsNotAnArgument() {
        XCTAssertFalse(LaunchArguments.has("--scan", in: ["--scan"]))
    }

    func testReadsValuesAfterEqualsSign() {
        XCTAssertEqual(LaunchArguments.value("--repo", in: arguments), "/Users/me/my app")
        XCTAssertNil(LaunchArguments.value("--snapshot", in: arguments))
        XCTAssertNil(LaunchArguments.value("--empty", in: arguments))
    }

    func testNameMustMatchExactly() {
        XCTAssertNil(LaunchArguments.value("--rep", in: arguments))
        XCTAssertNil(LaunchArguments.value("--repo", in: ["app", "--repository=/x"]))
    }
}
