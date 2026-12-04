import XCTest
@testable import StayCleanCore

final class IndicatorTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("stayclean-indicators-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ json: String, to name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data(json.utf8).write(to: url)
        return url
    }

    // MARK: Built-in set

    func testBuiltInSetIsValid() throws {
        XCTAssertNoThrow(try IndicatorSet.builtIn.validate())
        XCTAssertFalse(IndicatorSet.builtIn.campaigns.isEmpty)
    }

    func testEveryBuiltInCampaignIsDocumentedAndDetectsSomething() {
        for campaign in IndicatorSet.builtIn.campaigns {
            XCTAssertFalse(campaign.name.isEmpty, campaign.id)
            XCTAssertFalse(campaign.summary.isEmpty, campaign.id)
            XCTAssertFalse(campaign.references.isEmpty, campaign.id)
            XCTAssertNotNil(campaign.firstSeen.range(of: #"^\d{4}-\d{2}$"#, options: .regularExpression), campaign.id)
            XCTAssertGreaterThan(campaign.indicatorCount, 0, campaign.id)
        }
    }

    func testBuiltInMarkersKeepTheirCampaign() {
        let markers = IndicatorSet.builtIn.markers
        XCTAssertTrue(markers.contains(.init(campaign: "padded-build-config", text: "C2605" + "21A")))
        XCTAssertTrue(markers.contains(.init(campaign: "shai-hulud-2", text: "SHA1" + "HULUD")))
        XCTAssertEqual(IndicatorSet.builtIn.fileNames["setup_bun.js"], "shai-hulud-2")
    }

    func testUaParserJsCampaignIncludesAllCompromisedReleases() throws {
        let campaign = try XCTUnwrap(IndicatorSet.builtIn.campaign("ua-parser-js-2021"))

        XCTAssertEqual(Set(campaign.packages), [
            "ua-parser-js@0.7.29",
            "ua-parser-js@0.8.0",
            "ua-parser-js@1.0.0",
        ])
        XCTAssertEqual(campaign.references, [
            "https://github.com/faisalman/ua-parser-js/issues/536"
        ])
    }

    func testSourceFilesDoNotContainTheirOwnMarkers() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let scanner = ContentScanner(markers: IndicatorSet.builtIn.markers)
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
        var checked = 0
        for case let file as URL in files where file.pathExtension == "swift" {
            let hits = scanner.scan(try Data(contentsOf: file), checks: .markers)
            XCTAssertEqual(hits, [], "\(file.lastPathComponent) matches a built-in marker")
            checked += 1
        }
        XCTAssertGreaterThan(checked, 3)
    }

    // MARK: Validation

    func testRejectsShortStrings() {
        let set = IndicatorSet(campaigns: [Campaign(id: "a", name: "A", firstSeen: "", summary: "", strings: ["eval"])])
        XCTAssertThrowsError(try set.validate()) { error in
            XCTAssertEqual(error as? IndicatorError, .stringTooShort(campaign: "a", value: "eval"))
        }
    }

    func testRejectsDuplicateAndEmptyIdentifiers() {
        let twice = IndicatorSet(campaigns: [
            Campaign(id: "a", name: "A", firstSeen: "", summary: ""),
            Campaign(id: "a", name: "B", firstSeen: "", summary: "")
        ])
        XCTAssertThrowsError(try twice.validate()) { error in
            XCTAssertEqual(error as? IndicatorError, .duplicateIdentifier("a"))
        }
        let empty = IndicatorSet(campaigns: [Campaign(id: "", name: "A", firstSeen: "", summary: "")])
        XCTAssertThrowsError(try empty.validate()) { error in
            XCTAssertEqual(error as? IndicatorError, .emptyIdentifier)
        }
    }

    func testRejectsPathsThatLeaveTheHomeFolder() {
        for path in ["/etc/passwd", "../other", "a/../../b", "~/.ssh", ""] {
            let set = IndicatorSet(campaigns: [Campaign(id: "a", name: "A", firstSeen: "", summary: "", homePaths: [path])])
            XCTAssertThrowsError(try set.validate(), path)
        }
    }

    func testRejectsFileNamesWithFoldersAndBrokenPatterns() {
        let name = IndicatorSet(campaigns: [Campaign(id: "a", name: "A", firstSeen: "", summary: "", fileNames: ["dir/x.js"])])
        XCTAssertThrowsError(try name.validate())
        let pattern = IndicatorSet(campaigns: [Campaign(id: "a", name: "A", firstSeen: "", summary: "", processPatterns: ["("])])
        XCTAssertThrowsError(try pattern.validate())
    }

    func testRejectsPackagesWithoutAnExactVersion() {
        for package in ["left-pad", "left-pad@^1.3.0", "left-pad@latest", "@scope/@1.0.0", "a b@1.0.0"] {
            let set = IndicatorSet(campaigns: [Campaign(id: "a", name: "A", firstSeen: "", summary: "", packages: [package])])
            XCTAssertThrowsError(try set.validate(), package) { error in
                XCTAssertEqual(error as? IndicatorError, .invalidPackage(campaign: "a", value: package))
            }
        }
        let exact = IndicatorSet(campaigns: [Campaign(
            id: "a", name: "A", firstSeen: "", summary: "", packages: ["left-pad@1.3.0", "@scope/tool@2.0.0-beta.1"]
        )])
        XCTAssertNoThrow(try exact.validate())
        XCTAssertEqual(exact.packages, ["left-pad@1.3.0": "a", "@scope/tool@2.0.0-beta.1": "a"])
    }

    // MARK: Loading and merging

    func testLoadsFileWithOnlyRequiredFields() throws {
        let url = try write(#"{"campaigns":[{"id":"mine","name":"Mine","strings":["unique-token-1"]}]}"#, to: "mine.json")
        let set = try IndicatorSet.load(contentsOf: url)
        XCTAssertEqual(set.campaigns.map(\.id), ["mine"])
        XCTAssertEqual(set.campaigns[0].strings, ["unique-token-1"])
        XCTAssertEqual(set.campaigns[0].fileNames, [])
    }

    func testExampleFileInRepositoryLoads() throws {
        let example = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("indicators/example.json")
        let set = try IndicatorSet.load(contentsOf: example)
        XCTAssertEqual(set.campaigns.count, 1)
        XCTAssertEqual(set.processPatterns.count, 1)
    }

    func testLoadReportsInvalidFileWithItsPath() throws {
        let url = try write(#"{"campaigns":[{"id":"x","name":"X","strings":["ab"]}]}"#, to: "bad.json")
        XCTAssertThrowsError(try IndicatorSet.load(contentsOf: url)) { error in
            XCTAssertTrue("\(error)".contains("bad.json"), "\(error)")
            XCTAssertTrue("\(error)".contains("shorter than"), "\(error)")
        }
    }

    func testMergingAddsNewCampaignsAndReplacesSameIdentifier() {
        let base = IndicatorSet(campaigns: [
            Campaign(id: "a", name: "old", firstSeen: "", summary: ""),
            Campaign(id: "b", name: "keep", firstSeen: "", summary: "")
        ])
        let extra = IndicatorSet(campaigns: [
            Campaign(id: "a", name: "new", firstSeen: "", summary: ""),
            Campaign(id: "c", name: "added", firstSeen: "", summary: "")
        ])
        XCTAssertEqual(base.merging(extra).campaigns.map(\.name), ["new", "keep", "added"])
    }

    func testStandardSetAddsUserFilesAndSkipsBrokenOnes() throws {
        _ = try write(#"{"campaigns":[{"id":"mine","name":"Mine","strings":["unique-token-1"]}]}"#, to: "10-mine.json")
        _ = try write("{ not json", to: "20-broken.json")
        _ = try write("ignored", to: "notes.txt")

        let (set, problems) = IndicatorSet.standard(userDirectory: folder)
        XCTAssertEqual(set.campaigns.count, IndicatorSet.builtIn.campaigns.count + 1)
        XCTAssertNotNil(set.campaign("mine"))
        XCTAssertEqual(problems.count, 1)
        XCTAssertTrue(problems[0].description.contains("20-broken.json"))
    }

    func testStandardSetWithoutUserFolderIsTheBuiltInSet() {
        let (set, problems) = IndicatorSet.standard(userDirectory: folder.appendingPathComponent("missing"))
        XCTAssertEqual(set, IndicatorSet.builtIn)
        XCTAssertEqual(problems, [])
    }
}
