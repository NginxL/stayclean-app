import Foundation

/// AI coding agents start helper programs (MCP servers) and can be allowed to run
/// shell commands without asking. Both are set in per-user files that an
/// attacker, or a careless copy-paste, can change.
public struct AgentSettingsCheck: Check {
    public let id = "agent-settings"
    public let title = "AI coding agents"

    static let files = [
        ".claude.json",
        ".claude/settings.json",
        ".cursor/mcp.json",
        ".codeium/windsurf/mcp_config.json",
        ".gemini/settings.json",
        "Library/Application Support/Claude/claude_desktop_config.json"
    ]

    /// Commands that download a package and run it in one step.
    static let fetchingRunners: Set<String> = ["npx", "bunx", "pnpx", "uvx"]

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        var servers = 0
        for file in AgentSettingsCheck.files.map(context.inHome) {
            guard let data = try? Data(contentsOf: file),
                  let json = try? JSONSerialization.jsonObject(with: data) else { continue }
            for (name, server) in AgentSettingsCheck.servers(in: json) {
                servers += 1
                if let finding = AgentSettingsCheck.finding(server: name, settings: server, path: file.path) {
                    findings.append(finding)
                }
            }
            findings.append(contentsOf: AgentSettingsCheck.permissionFindings(json, path: file.path))
        }
        if findings.isEmpty {
            let noun = servers == 1 ? "server" : "servers"
            return [.ok("\(servers) MCP \(noun) configured, none downloads unpinned code")]
        }
        return findings
    }

    /// Every entry under any `mcpServers` key, however deep (project entries nest them).
    static func servers(in json: Any) -> [(name: String, settings: [String: Any])] {
        var found: [(String, [String: Any])] = []
        if let object = json as? [String: Any] {
            for key in object.keys.sorted() {
                guard let value = object[key] else { continue }
                if key == "mcpServers", let servers = value as? [String: Any] {
                    for name in servers.keys.sorted() {
                        if let settings = servers[name] as? [String: Any] { found.append((name, settings)) }
                    }
                } else {
                    found.append(contentsOf: servers(in: value))
                }
            }
        } else if let list = json as? [Any] {
            for value in list { found.append(contentsOf: servers(in: value)) }
        }
        return found
    }

    static func finding(server name: String, settings: [String: Any], path: String) -> Finding? {
        guard let command = settings["command"] as? String else { return nil }
        let arguments = settings["args"] as? [String] ?? []
        let tool = (command as NSString).lastPathComponent
        guard fetchingRunners.contains(tool) else { return nil }
        guard let package = arguments.first(where: { !$0.hasPrefix("-") }) else { return nil }
        if isPinned(package) { return nil }
        return .warning(
            "MCP server '\(name.truncated(60))' downloads and runs the newest \(package.truncated(80)) every time it starts; pin an exact version",
            path: path
        )
    }

    /// True for `name@1.2.3` and `@scope/name@1.2.3`; false for a bare name or a tag like `@latest`.
    static func isPinned(_ package: String) -> Bool {
        package.matches(#"^(@[^/@]+/)?[^@]+@\d+\.\d+\.\d+"#) || package.matches(#"==\d"#)
    }

    static func permissionFindings(_ json: Any, path: String) -> [Finding] {
        guard let object = json as? [String: Any],
              let permissions = object["permissions"] as? [String: Any] else { return [] }
        var findings: [Finding] = []
        if permissions["defaultMode"] as? String == "bypassPermissions" {
            findings.append(.warning("agent runs every command without asking (bypassPermissions)", path: path))
        }
        let allowed = permissions["allow"] as? [String] ?? []
        let risky = allowed.filter { $0.matches(#"^Bash\((curl|wget|node|npm|npx|python3?|bash|sh)\b[^)]*\*"#) }
        if !risky.isEmpty {
            findings.append(.info(
                "agent may run \(risky.count) broad shell command pattern(s) without asking, for example \(risky[0].truncated(60))",
                path: path
            ))
        }
        return findings
    }
}
