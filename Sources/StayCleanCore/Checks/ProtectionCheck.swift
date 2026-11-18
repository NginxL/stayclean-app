import Foundation

/// The built-in protections of macOS, plus an outbound firewall. None of them
/// stops a supply-chain attack alone, but each one limits what a payload can do.
public struct ProtectionCheck: Check {
    public let id = "protection"
    public let title = "Protection settings"

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        var findings = [
            setting(
                context, "/usr/bin/fdesetup", ["status"], on: "FileVault is On",
                ok: "FileVault on", warning: "FileVault is off", name: "FileVault"
            ),
            setting(
                context, "/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"],
                on: #"enabled|State = [12]"#,
                ok: "firewall on", warning: "firewall is off", name: "the firewall"
            ),
            setting(
                context, "/usr/bin/csrutil", ["status"], on: "enabled",
                ok: "System Integrity Protection on", warning: "System Integrity Protection is off",
                name: "System Integrity Protection"
            ),
            setting(
                context, "/usr/sbin/spctl", ["--status"], on: "assessments enabled",
                ok: "Gatekeeper on", warning: "Gatekeeper is off", name: "Gatekeeper"
            )
        ]
        findings.append(outboundFirewall(context))
        findings.append(contentsOf: softwareUpdate(context))
        return findings
    }

    private func setting(
        _ context: ScanContext, _ tool: String, _ arguments: [String], on pattern: String,
        ok: String, warning: String, name: String
    ) -> Finding {
        let result = context.runner.run(tool, arguments)
        guard result.ran else { return .info("could not check \(name)") }
        return result.output.matches(pattern) ? .ok(ok) : .warning(warning)
    }

    private func outboundFirewall(_ context: ScanContext) -> Finding {
        let known: [(name: String, arguments: [String])] = [
            ("LuLu", ["-x", "LuLu"]),
            ("LuLu", ["-f", "com.objective-see.lulu"]),
            ("Little Snitch", ["-f", "Little Snitch"])
        ]
        for firewall in known where context.runner.run("/usr/bin/pgrep", firewall.arguments).status == 0 {
            return .ok("\(firewall.name) outbound firewall running")
        }
        return .warning("no outbound firewall detected (LuLu recommended: objective-see.org)")
    }

    /// Only an explicit "off" is reported; a missing key means the macOS default, which is on.
    private func softwareUpdate(_ context: ScanContext) -> [Finding] {
        let file = context.system("/Library/Preferences/com.apple.SoftwareUpdate.plist")
        guard let data = try? Data(contentsOf: file),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let settings = plist as? [String: Any] else { return [] }

        func isOff(_ key: String) -> Bool {
            if let flag = settings[key] as? Bool { return !flag }
            if let number = settings[key] as? Int { return number == 0 }
            return false
        }
        if isOff("AutomaticCheckEnabled") {
            return [.warning("macOS does not check for updates automatically")]
        }
        if isOff("CriticalUpdateInstall") {
            return [.warning("macOS security responses and system files are not installed automatically")]
        }
        return [.ok("automatic security updates on")]
    }
}
