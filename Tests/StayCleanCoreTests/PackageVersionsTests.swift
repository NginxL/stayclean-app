import XCTest
@testable import StayCleanCore

final class PackageVersionsTests: XCTestCase {
    private func locked(_ fileName: String, _ text: String) -> Set<String> {
        PackageVersions.locked(fileName: fileName, data: Data(text.utf8))
    }

    func testNpmLockFileListsEveryInstalledFolder() {
        let found = locked("package-lock.json", """
        {"name": "app", "version": "1.0.0", "lockfileVersion": 3, "packages": {
          "": {"name": "app", "version": "1.0.0"},
          "node_modules/chalk": {"version": "5.3.0"},
          "node_modules/@scope/tool": {"version": "2.0.0"},
          "node_modules/chalk/node_modules/ansi-styles": {"version": "6.2.1"},
          "node_modules/alias": {"name": "real-name", "version": "0.1.0"}
        }}
        """)
        XCTAssertEqual(found, ["app@1.0.0", "chalk@5.3.0", "@scope/tool@2.0.0", "ansi-styles@6.2.1", "real-name@0.1.0"])
    }

    func testOldNpmLockFileWithNestedDependencies() {
        let found = locked("npm-shrinkwrap.json", """
        {"lockfileVersion": 1, "dependencies": {
          "debug": {"version": "4.3.4", "dependencies": {"ms": {"version": "2.1.2"}}}
        }}
        """)
        XCTAssertEqual(found, ["debug@4.3.4", "ms@2.1.2"])
    }

    func testYarnLockFilesOldAndNew() {
        let classic = locked("yarn.lock", """
        # yarn lockfile v1

        "@scope/tool@^2.0.0", "@scope/tool@^2.1.0":
          version "2.1.3"
          resolved "https://registry.yarnpkg.com/@scope/tool/-/tool-2.1.3.tgz"

        chalk@^5.0.0:
          version "5.3.0"
          dependencies:
            version-range "^1.0.0"
        """)
        XCTAssertEqual(classic, ["@scope/tool@2.1.3", "chalk@5.3.0"])

        let berry = locked("yarn.lock", """
        "chalk@npm:^5.0.0":
          version: 5.3.0
          resolution: "chalk@npm:5.3.0"
        """)
        XCTAssertEqual(berry, ["chalk@5.3.0"])
    }

    func testPnpmLockFileFormats() {
        let found = locked("pnpm-lock.yaml", """
        lockfileVersion: '9.0'
        packages:
          chalk@5.3.0:
            resolution: {integrity: sha512-x}
          '@scope/tool@2.0.0':
            resolution: {integrity: sha512-y}
          /debug@4.3.4(supports-color@8.1.1):
            resolution: {integrity: sha512-z}
          /ms/2.1.2:
            resolution: {integrity: sha512-w}
        """)
        XCTAssertEqual(found, ["chalk@5.3.0", "@scope/tool@2.0.0", "debug@4.3.4", "ms@2.1.2"])
    }

    func testBunLockFile() {
        let found = locked("bun.lock", """
        { "lockfileVersion": 1, "packages": {
            "chalk": ["chalk@5.3.0", "", {}, "sha512-x"],
            "@scope/tool": ["@scope/tool@2.0.0", "", {}, "sha512-y"],
        } }
        """)
        XCTAssertEqual(found, ["chalk@5.3.0", "@scope/tool@2.0.0"])
    }

    func testUnknownOrBrokenFilesGiveNothing() {
        XCTAssertEqual(locked("Cargo.lock", "name = \"x\""), [])
        XCTAssertEqual(locked("package-lock.json", "{ not json"), [])
    }

    func testInstalledPackageNameAndVersion() {
        XCTAssertEqual(PackageVersions.installed(Data(#"{"name": "@scope/tool", "version": "2.0.0"}"#.utf8)), "@scope/tool@2.0.0")
        XCTAssertNil(PackageVersions.installed(Data(#"{"private": true}"#.utf8)))
        XCTAssertNil(PackageVersions.installed(Data("oops".utf8)))
    }
}
