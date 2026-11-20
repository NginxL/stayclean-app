import Foundation

/// Ways back into the machine that survive a password change: SSH keys allowed to
/// log in, SSH settings that run a command on every connection, and a build runner
/// that takes its commands from a repository.
public struct RemoteAccessCheck: Check {
    public let id = "remote-access"
    public let title = "SSH and remote access"

    static let commandOptions = #"(?i)^\s*(ProxyCommand|LocalCommand|KnownHostsCommand)\s+(.+)$"#
    static let downloadedCode = #"curl|wget|base64|python3? -c|node |/tmp/|bash -c|sh -c"#

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        let folder = context.inHome(".ssh")

        let keysFile = folder.appendingPathComponent("authorized_keys")
        if let text = context.text(of: keysFile) {
            let keys = lines(of: text)
            if !keys.isEmpty {
                let noun = keys.count == 1 ? "key is" : "keys are"
                findings.append(.info(
                    "\(keys.count) SSH \(noun) allowed to log in to this Mac; make sure you know each one",
                    path: keysFile.path
                ))
            }
        }

        let rc = folder.appendingPathComponent("rc")
        if context.exists(rc) {
            findings.append(.warning("script runs on every incoming SSH login", path: rc.path))
        }

        let config = folder.appendingPathComponent("config")
        if let text = context.text(of: config) {
            for line in lines(of: text) where line.matches(RemoteAccessCheck.commandOptions) {
                let message = "SSH config runs a command when connecting: \(line.truncated(160))"
                findings.append(line.matches(RemoteAccessCheck.downloadedCode)
                    ? .warning(message, path: config.path)
                    : .info(message, path: config.path))
            }
        }

        findings.append(contentsOf: buildRunners(context))
        return findings.isEmpty ? [.ok("no SSH keys allowed in, no commands in SSH config, no build runner")] : findings
    }

    /// A GitHub Actions runner keeps its registration in a `.runner` file. Whoever can
    /// change the workflows of the repository it serves can run commands on this Mac.
    private func buildRunners(_ context: ScanContext) -> [Finding] {
        let top = context.children(of: context.home).filter(context.isDirectory)
            .filter { $0.lastPathComponent != "Library" }
        let folders = top + top.flatMap { context.children(of: $0).filter(context.isDirectory) }
        var findings: [Finding] = []
        for folder in folders {
            let registration = folder.appendingPathComponent(".runner")
            guard let text = context.text(of: registration, limit: 1_000_000) else { continue }
            let campaigns = context.scanner.scan(Data(text.utf8), checks: .markers).compactMap { hit -> String? in
                if case .marker(let campaign, _) = hit { return campaign }
                return nil
            }
            if let campaign = campaigns.sorted().first {
                let label = context.indicators.campaign(campaign)?.name ?? campaign
                findings.append(.bad("this Mac is registered as a build runner of \(label)", path: folder.path, campaign: campaign))
            } else {
                findings.append(.info(
                    "this Mac is registered as a GitHub Actions runner; workflows of that repository run commands here",
                    path: folder.path
                ))
            }
        }
        return findings
    }

    private func lines(of text: String) -> [String] {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }
}
