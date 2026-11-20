import XCTest
@testable import StayCleanCore

/// Checks that read installed JavaScript: global packages, caches, apps, staging folders.
final class PackageChecksTests: XCTestCase {
    private var machine: Fixture!

    override func setUpWithError() throws {
        machine = try Fixture()
    }

    // MARK: Node installs

    func testNoNodeInstallIsFine() {
        let findings = NodeInstallsCheck().run(machine.context)
        XCTAssertEqual(findings, [.ok("no global node_modules found")])
    }

    func testCleanNpmInstallListsPackages() throws {
        try machine.system("opt/homebrew/lib/node_modules/npm/lib/cli.js", String(repeating: "x", count: 407))
        try machine.system("opt/homebrew/lib/node_modules/typescript/index.js", Payload.clean)

        let findings = NodeInstallsCheck().run(machine.context)
        XCTAssertEqual(findings.severities(), [.ok, .ok])
        XCTAssertTrue(findings[0].message.contains("407 bytes"))
        XCTAssertTrue(findings[1].message.contains("2 packages: npm typescript"), findings[1].message)
    }

    func testModifiedNpmCliIsBad() throws {
        let cli = try machine.system("usr/local/lib/node_modules/npm/lib/cli.js", String(repeating: "x", count: 9000))
        let findings = NodeInstallsCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 1)
        XCTAssertEqual(findings.first { $0.severity == .bad }?.path, cli.path)
    }

    func testPayloadInVersionManagerInstallIsFound() throws {
        try machine.home(".nvm/versions/node/v22.1.0/lib/node_modules/some-tool/index.js", "x = '\(Payload.marker)'")
        let findings = NodeInstallsCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 1)
        XCTAssertEqual(findings[0].campaign, "padded-build-config")
    }

    func testFindsFoldersOfEveryVersionManager() throws {
        try machine.homeFolder(".volta/tools/image/node/20.0.0/lib/node_modules")
        try machine.homeFolder(".local/share/fnm/node-versions/v20/installation/lib/node_modules")
        try machine.homeFolder(".asdf/installs/nodejs/20.0.0/lib/node_modules")
        try machine.homeFolder(".nodenv/versions/20.0.0/lib/node_modules")
        XCTAssertEqual(NodeInstallsCheck.folders(machine.context).count, 4)
    }

    // MARK: Caches and extensions

    func testNoCachesIsFine() {
        XCTAssertEqual(PackageCachesCheck().run(machine.context).severities(), [.ok])
    }

    func testPaddedFileInNpxCacheIsBad() throws {
        try machine.home(".npm/_npx/abc/node_modules/tool/babel.config.js", Payload.padded)
        try machine.home(".vscode/extensions/good.ext/out/main.js", Payload.clean)

        let findings = PackageCachesCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 1)
        XCTAssertEqual(findings.count(.ok), 1)
        XCTAssertTrue(findings.messages(.ok)[0].contains(".vscode/extensions"))
    }

    func testWormFileNameInExtensionIsBad() throws {
        try machine.home(".cursor/extensions/evil.ext/setup_bun.js", "// anything")
        let findings = PackageCachesCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 1)
        XCTAssertEqual(findings[0].campaign, "shai-hulud-2")
    }

    func testInvisibleTextInExtensionIsAWarning() throws {
        let hidden = String(repeating: "\u{E0101}", count: 40)
        try machine.home(".vscode/extensions/odd.ext/extension.js", "const a = '\(hidden)';")
        XCTAssertEqual(PackageCachesCheck().run(machine.context).severities(), [.warning])
    }

    func testFilesThatAreNotJavaScriptAreNotRead() throws {
        try machine.home(".vscode/extensions/ext/README.md", Payload.marker + Payload.padded)
        try machine.home(".vscode/extensions/ext/data.json", Payload.padded)
        XCTAssertEqual(PackageCachesCheck().run(machine.context).severities(), [.ok])
    }

    func testMarkerInsideJsonIsFound() throws {
        try machine.home(".vscode/extensions/ext/package.json", #"{"scripts":{"x":"\#(Payload.marker)"}}"#)
        XCTAssertEqual(PackageCachesCheck().run(machine.context).count(.bad), 1)
    }

    func testStopsAfterAFewFindingsPerFolder() throws {
        for index in 0..<12 {
            try machine.home(".npm/_npx/a/node_modules/p\(index)/index.js", Payload.padded)
        }
        XCTAssertEqual(PackageCachesCheck().run(machine.context).count(.bad), 5)
    }

    // MARK: Electron apps

    func testCompromisedReleaseAmongGlobalPackagesIsBad() throws {
        try machine.system("opt/homebrew/lib/node_modules/debug/package.json", #"{"name": "debug", "version": "4.4.2"}"#)
        try machine.system("opt/homebrew/lib/node_modules/ms/package.json", #"{"name": "ms", "version": "2.1.3"}"#)
        let findings = NodeInstallsCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 1)
        XCTAssertEqual(findings[0].campaign, "npm-wallet-clipper")
        XCTAssertTrue(findings[0].message.hasPrefix("debug@4.4.2 is a release published by attackers"))
    }

    func testCountsElectronAppsAndSkipsNativeOnes() throws {
        try machine.system("Applications/Editor.app/Contents/Resources/app.asar", "bundle " + Payload.clean)
        try machine.system("Applications/Native.app/Contents/Resources/icon.icns", "")
        try machine.home("Applications/Chat.app/Contents/Resources/app/main.js", Payload.clean)

        let findings = ElectronAppsCheck().run(machine.context)
        XCTAssertEqual(findings, [.ok("Electron apps checked: 2")])
    }

    func testMarkerInsideAppArchiveIsBad() throws {
        let archive = try machine.system("Applications/Editor.app/Contents/Resources/app.asar", "....\(Payload.marker)....")
        let findings = ElectronAppsCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 1)
        XCTAssertEqual(findings[0].path, archive.path)
    }

    // MARK: Staging folders

    func testNoHiddenFoldersIsFine() throws {
        try machine.homeFolder("Projects/app/node_modules")
        XCTAssertEqual(StagingFoldersCheck().run(machine.context), [.ok("none")])
    }

    func testKnownStagingFolderIsBad() throws {
        try machine.homeFolder(".node_modules")
        try machine.homeFolder(".truffler-cache")
        let findings = StagingFoldersCheck().run(machine.context)
        XCTAssertEqual(findings.count(.bad), 2)
        XCTAssertEqual(Set(findings.compactMap(\.campaign)), ["padded-build-config", "shai-hulud-2"])
    }

    func testNodeModulesInsideHiddenFolderIsAWarning() throws {
        try machine.homeFolder(".config/node_modules")
        try machine.homeFolder(".Trash/node_modules")
        let findings = StagingFoldersCheck().run(machine.context)
        XCTAssertEqual(findings.severities(), [.warning])
        XCTAssertTrue(findings[0].path?.hasSuffix(".config/node_modules") == true)
    }
}
