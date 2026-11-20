import Foundation

/// Settings that decide which server a name leads to and whose certificates are
/// believed. Changing one lets an attacker stand between this Mac and the package
/// registry or GitHub without touching any project.
public struct NetworkTrustCheck: Check {
    public let id = "network-trust"
    public let title = "Network redirection and trusted certificates"

    /// Servers that packages, source code and updates come from.
    static let watchedNames = #"(^|\.)(npmjs\.org|npmjs\.com|yarnpkg\.com|github\.com|githubusercontent\.com|pypi\.org|pythonhosted\.org|apple\.com)$"#
    static let ordinaryNames: Set<String> = [
        "localhost", "broadcasthost", "ip6-localhost", "ip6-loopback", "local", "kubernetes.docker.internal",
        "host.docker.internal", "gateway.docker.internal"
    ]

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        let findings = hosts(context) + proxy(context) + certificates(context) + profiles(context)
        return findings.isEmpty
            ? [.ok("no redirected names, no proxy, no added trusted certificates or profiles")]
            : findings
    }

    // MARK: Hosts file

    private func hosts(_ context: ScanContext) -> [Finding] {
        let file = context.system("/etc/hosts")
        guard let text = context.text(of: file, limit: 64_000_000) else { return [] }
        var findings: [Finding] = []
        var others = 0
        for line in text.split(separator: "\n") {
            let fields = line.prefix { $0 != "#" }.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard fields.count >= 2 else { continue }
            for name in fields.dropFirst().map({ $0.lowercased() }) {
                if name.matches(NetworkTrustCheck.watchedNames) {
                    if findings.count < 10 {
                        findings.append(.warning(
                            "the hosts file sends \(name.truncated(80)) to \(String(fields[0]).truncated(45)) instead of the real server",
                            path: file.path
                        ))
                    }
                } else if !NetworkTrustCheck.ordinaryNames.contains(name) {
                    others += 1
                }
            }
        }
        if others > 0 {
            let noun = others == 1 ? "name is" : "names are"
            findings.append(.info("\(others) other \(noun) redirected in the hosts file", path: file.path))
        }
        return findings
    }

    // MARK: Proxy

    private func proxy(_ context: ScanContext) -> [Finding] {
        let result = context.runner.run("/usr/sbin/scutil", ["--proxy"])
        guard result.ran else { return [] }
        var settings: [String: String] = [:]
        for line in result.output.split(separator: "\n") {
            guard let colon = line.range(of: " : ") else { continue }
            settings[line[..<colon.lowerBound].trimmingCharacters(in: .whitespaces)] = String(line[colon.upperBound...])
        }

        var findings: [Finding] = []
        if settings["ProxyAutoConfigEnable"] == "1" {
            let script = settings["ProxyAutoConfigURLString"] ?? "an unnamed script"
            findings.append(.warning("a proxy script decides where web traffic goes: \(script.truncated(160))"))
        }
        let proxies = ["HTTPS", "HTTP", "SOCKS"].compactMap { kind -> String? in
            guard settings[kind + "Enable"] == "1" else { return nil }
            let server = settings[kind + "Proxy"] ?? "unknown server"
            let port = settings[kind + "Port"].map { ":" + $0 } ?? ""
            return "\(kind) through \((server + port).truncated(80))"
        }
        if !proxies.isEmpty {
            findings.append(.warning(
                "web traffic is sent through a proxy (\(proxies.joined(separator: ", "))); fine only if you set it up"
            ))
        }
        return findings
    }

    // MARK: Certificates and profiles

    private func certificates(_ context: ScanContext) -> [Finding] {
        var names: [String] = []
        for arguments in [["dump-trust-settings", "-d"], ["dump-trust-settings"]] {
            let result = context.runner.run("/usr/bin/security", arguments)
            guard result.ran else { continue }
            for line in result.output.split(separator: "\n") {
                let text = String(line)
                guard text.matches(#"^Cert \d+: "#), let colon = text.range(of: ": ") else { continue }
                let name = String(text[colon.upperBound...])
                if !names.contains(name) { names.append(name) }
            }
        }
        guard !names.isEmpty else { return [] }
        let noun = names.count == 1 ? "certificate has" : "certificates have"
        let shown = names.prefix(5).map { $0.truncated(60) }.joined(separator: ", ")
        return [.info(
            "\(names.count) \(noun) trust settings changed on this Mac (\(shown)); a trusted root can read HTTPS traffic"
        )]
    }

    private func profiles(_ context: ScanContext) -> [Finding] {
        let result = context.runner.run("/usr/bin/profiles", ["list"])
        guard result.ran else { return [] }
        let identifiers = result.output.split(separator: "\n").compactMap { line -> String? in
            guard let marker = line.range(of: "profileIdentifier: ") else { return nil }
            return String(line[marker.upperBound...])
        }
        guard !identifiers.isEmpty else { return [] }
        let noun = identifiers.count == 1 ? "configuration profile is" : "configuration profiles are"
        let shown = identifiers.prefix(5).map { $0.truncated(60) }.joined(separator: ", ")
        return [.info(
            "\(identifiers.count) \(noun) installed (\(shown)); a profile can add a proxy or a trusted certificate"
        )]
    }
}
