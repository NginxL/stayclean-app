import Foundation

/// Ways back into the machine that survive a password change: SSH keys allowed to
/// log in, and SSH settings that run a command on every connection.
public struct RemoteAccessCheck: Check {
    public let id = "remote-access"
    public let title = "SSH access"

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

        return findings.isEmpty ? [.ok("no SSH keys allowed in, no commands in SSH config")] : findings
    }

    private func lines(of text: String) -> [String] {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }
}
