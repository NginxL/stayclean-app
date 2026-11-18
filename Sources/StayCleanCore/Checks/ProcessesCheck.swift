import Foundation

/// A payload that is running right now shows its inline code in its command line.
public struct ProcessesCheck: Check {
    public let id = "processes"
    public let title = "Running processes"

    /// Node started with more than this much inline text is almost always `node -e <payload>`.
    public static let longCommandLine = 1500

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        let result = context.runner.run("/bin/ps", ["-axo", "pid=,command="])
        guard result.ran, result.status == 0 else {
            return [.info("could not list running processes")]
        }

        var findings: [Finding] = []
        let patterns = context.indicators.processPatterns
        for line in result.output.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard let space = text.firstIndex(of: " ") else { continue }
            let pid = String(text[..<space])
            let command = String(text[text.index(after: space)...])
            let range = NSRange(command.startIndex..., in: command)

            if let match = patterns.first(where: { $0.pattern.firstMatch(in: command, range: range) != nil }) {
                let label = context.indicators.campaign(match.campaign)?.name ?? match.campaign
                findings.append(.bad(
                    "payload process \(pid) (\(label)): \(command.truncated(200))",
                    campaign: match.campaign
                ))
                continue
            }

            let executable = command.split(separator: " ").first.map(String.init) ?? ""
            let isNode = executable == "node" || executable.hasSuffix("/node")
            if isNode && command.count > ProcessesCheck.longCommandLine {
                findings.append(.warning(
                    "node process \(pid) has a very long command line (inline code?). Inspect: ps -o command= -p \(pid)"
                ))
            }
        }

        if !findings.contains(where: { $0.severity == .bad }) {
            findings.insert(.ok("no payload processes"), at: 0)
        }
        return findings
    }
}
