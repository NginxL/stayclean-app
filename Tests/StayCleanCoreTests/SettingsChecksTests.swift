import XCTest
@testable import StayCleanCore

/// Checks that read per-user settings: package managers, git and AI agents.
final class SettingsChecksTests: XCTestCase {
    private var machine: Fixture!

    override func setUpWithError() throws {
        machine = try Fixture()
    }

    // MARK: Package managers

    func testDefaultsWithoutNodeAreFine() {
        XCTAssertEqual(DeveloperSettingsCheck().run(machine.context).severities(), [.ok])
    }

    func testNodeWithoutIgnoreScriptsIsAWarning() throws {
        try machine.homeFolder(".nvm/versions/node/v22.1.0/lib/node_modules")
        let findings = DeveloperSettingsCheck().run(machine.context)
        XCTAssertEqual(findings.severities(), [.warning])
        XCTAssertTrue(findings[0].message.contains("ignore-scripts"))
    }

    func testIgnoreScriptsSettingIsRecognised() throws {
        try machine.homeFolder(".nvm/versions/node/v22.1.0/lib/node_modules")
        try machine.home(".npmrc", "; comment\nignore-scripts = true\n")
        XCTAssertEqual(DeveloperSettingsCheck().run(machine.context), [.ok("npm ignore-scripts=true")])
    }

    func testForeignNpmRegistryIsAWarningAndScopedOneIsNoted() throws {
        try machine.home(".npmrc", """
        registry=https://packages.example.invalid/npm/
        @acme:registry=https://npm.acme.example/
        ignore-scripts=true
        """)
        let findings = DeveloperSettingsCheck().run(machine.context)
        XCTAssertEqual(findings.count(.warning), 1)
        XCTAssertEqual(findings.count(.info), 1)
        XCTAssertTrue(findings.messages(.info)[0].contains("@acme packages"))
    }

    func testOfficialRegistryIsNotReported() throws {
        try machine.home(".npmrc", "registry=https://registry.npmjs.org/\nignore-scripts=true\n")
        XCTAssertEqual(DeveloperSettingsCheck().run(machine.context).severities(), [.ok])
    }

    func testPipIndexAndYarnPathAreWarnings() throws {
        try machine.home(".config/pip/pip.conf", "[global]\nextra-index-url = https://pkgs.example.invalid/simple\n")
        try machine.home(".pip/pip.conf", "[global]\nindex-url = https://pypi.org/simple\n")
        try machine.home(".yarnrc.yml", "yarnPath: .yarn/releases/yarn-9.9.9.cjs\n")
        let warnings = DeveloperSettingsCheck().run(machine.context).messages(.warning)
        XCTAssertEqual(warnings.count, 2)
    }

    func testNpmSettingsThatWeakenTheConnectionAreReported() throws {
        try machine.home(".npmrc", """
        ignore-scripts=true
        strict-ssl=false
        https-proxy=http://203.0.113.9:8080
        cafile=/Users/me/corp.pem
        """)
        let findings = DeveloperSettingsCheck().run(machine.context)
        XCTAssertEqual(findings.count(.warning), 2)
        XCTAssertEqual(findings.count(.info), 1)
    }

    // MARK: git

    func testOrdinaryGitConfigIsFine() throws {
        try machine.home(".gitconfig", """
        [user]
            name = Someone
        [core]
            editor = vim
            fsmonitor = true
        [filter "lfs"]
            clean = git-lfs clean -- %f
        [credential]
            helper = osxkeychain
        """)
        XCTAssertEqual(DeveloperSettingsCheck().run(machine.context).severities(), [.ok])
    }

    func testGitSettingsThatRunProgramsAreWarnings() throws {
        try machine.home(".gitconfig", """
        [core]
            hooksPath = /Users/me/.hooks
            sshCommand = ssh -o ProxyCommand=/tmp/p
            fsmonitor = /tmp/watch.sh
        [url "https://mirror.example.invalid/"]
            insteadOf = https://github.com/
        [credential]
            helper = store
        [filter "secret"]
            smudge = /tmp/decode.sh
        """)
        let warnings = DeveloperSettingsCheck().run(machine.context).messages(.warning)
        XCTAssertEqual(warnings.count, 6)
        XCTAssertTrue(warnings.contains { $0.contains("hooks from /Users/me/.hooks") })
        XCTAssertTrue(warnings.contains { $0.contains("plain text") })
    }

    func testGitWithoutCertificateChecksOrThroughAProxyIsAWarning() throws {
        try machine.home(".gitconfig", """
        [http]
            sslVerify = false
        [http "https://github.com"]
            proxy = socks5://203.0.113.9:1080
        """)
        let warnings = DeveloperSettingsCheck().run(machine.context).messages(.warning)
        XCTAssertEqual(warnings.count, 2)
        XCTAssertTrue(warnings.contains { $0.contains("sslVerify") })
    }

    // MARK: AI agents

    func testNoAgentSettingsIsFine() {
        XCTAssertEqual(AgentSettingsCheck().run(machine.context), [.ok("0 MCP servers configured, none downloads unpinned code")])
    }

    func testUnpinnedDownloadingServerIsAWarning() throws {
        try machine.home(".cursor/mcp.json", """
        {"mcpServers": {
          "files": {"command": "npx", "args": ["-y", "@example/files-mcp"]},
          "latest": {"command": "/opt/homebrew/bin/npx", "args": ["some-mcp@latest"]},
          "pinned": {"command": "npx", "args": ["-y", "@example/db-mcp@1.4.2"]},
          "python": {"command": "uvx", "args": ["tool==2.0.1"]},
          "local": {"command": "/usr/local/bin/my-server", "args": []},
          "remote": {"url": "https://mcp.example.invalid/sse"}
        }}
        """)
        let findings = AgentSettingsCheck().run(machine.context)
        XCTAssertEqual(findings.severities(), [.warning, .warning])
        XCTAssertTrue(findings[0].message.contains("'files'"))
        XCTAssertTrue(findings[1].message.contains("'latest'"))
    }

    func testFindsServersNestedInsideProjects() throws {
        try machine.home(".claude.json", """
        {"projects": {"/Users/me/app": {"mcpServers": {"x": {"command": "bunx", "args": ["thing"]}}}}}
        """)
        XCTAssertEqual(AgentSettingsCheck().run(machine.context).severities(), [.warning])
    }

    func testCountsServersWhenAllArePinned() throws {
        try machine.home(".cursor/mcp.json", #"{"mcpServers": {"a": {"command": "npx", "args": ["a-mcp@1.0.0"]}}}"#)
        XCTAssertEqual(AgentSettingsCheck().run(machine.context), [.ok("1 MCP server configured, none downloads unpinned code")])
    }

    func testBypassModeIsAWarningAndBroadShellRulesAreNoted() throws {
        try machine.home(".claude/settings.json", """
        {"permissions": {"defaultMode": "bypassPermissions",
                         "allow": ["Bash(curl:*)", "Bash(git status)", "Read(*)"]}}
        """)
        let findings = AgentSettingsCheck().run(machine.context)
        XCTAssertEqual(findings.severities(), [.warning, .info])
        XCTAssertTrue(findings[1].message.contains("Bash(curl:*)"))
    }

    func testPinnedPackageNames() {
        XCTAssertTrue(AgentSettingsCheck.isPinned("pkg@1.2.3"))
        XCTAssertTrue(AgentSettingsCheck.isPinned("@scope/pkg@0.10.0-beta.1"))
        XCTAssertFalse(AgentSettingsCheck.isPinned("pkg"))
        XCTAssertFalse(AgentSettingsCheck.isPinned("@scope/pkg"))
        XCTAssertFalse(AgentSettingsCheck.isPinned("pkg@latest"))
        XCTAssertFalse(AgentSettingsCheck.isPinned("pkg@^1.2.3"))
    }

    // MARK: Whole scan

    func testMachineScanRunsEveryCheckInOrder() throws {
        try machine.homeFolder(".node_modules")
        var started: [String] = []
        let report = MachineScanner(context: machine.context).run(started: { started.append($0.id) })

        XCTAssertEqual(started, MachineScanner.standardChecks.map(\.id))
        XCTAssertEqual(report.sections.map(\.id), started)
        XCTAssertEqual(report.kind, .machine)
        XCTAssertEqual(report.target, "test-mac")
        XCTAssertEqual(report.verdict, .infected)
        XCTAssertEqual(report.badCount, 1)
    }

    func testCheckIdentifiersAreUnique() {
        let ids = MachineScanner.standardChecks.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }
}
