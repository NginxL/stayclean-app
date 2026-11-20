import Foundation

/// Things that start by themselves: launch agents and daemons, cron jobs and the
/// shell startup files. This is where a payload makes itself survive a restart.
public struct StartupItemsCheck: Check {
    public let id = "startup-items"
    public let title = "Things that start automatically"

    /// Label of stayclean's own daily scan, which is expected to be there.
    public static let ownLabel = "com.github.soroushosivand.stayclean"

    /// A startup command that launches a script runtime or downloads and runs code.
    static let runtimePattern = #"(^|[/ ])(node|npm|npx|bun|bunx|deno)( |$)|node_module|curl .*\| *(ba|z)?sh|wget .*\| *(ba|z)?sh|base64 -(d|D)|python3? -c|osascript -e"#

    /// A shell startup line that runs downloaded or inline code, or powers the machine off.
    static let profilePattern = #"node -e|curl [^#]*\| *(ba|z)?sh|wget [^#]*\| *(ba|z)?sh|base64 -(d|D)|eval "\$\(curl|shutdown -[hr]"#

    /// A shell startup line that makes every later program load extra code, skip
    /// certificate checks, or replaces the command that asks for a password.
    static let environmentPattern = #"^(export\s+)?(NODE_OPTIONS=.*(--require|--import|-r\s)|DYLD_INSERT_LIBRARIES=|LD_PRELOAD=|NODE_TLS_REJECT_UNAUTHORIZED=["']?0|GIT_SSL_NO_VERIFY=|PYTHONSTARTUP=|BASH_ENV=)|^alias\s+(sudo|su|ssh|security)="#

    /// Variables that, set for the whole login session, reach every app started from the Dock.
    static let sessionVariables = ["NODE_OPTIONS", "DYLD_INSERT_LIBRARIES"]

    static let profiles = [".zshrc", ".zprofile", ".zshenv", ".zlogin", ".bashrc", ".bash_profile", ".profile"]

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        var findings = launchItems(context)
        findings.append(.ok("LaunchAgents and LaunchDaemons reviewed"))
        findings.append(contentsOf: cronJobs(context))
        findings.append(contentsOf: shellProfiles(context))
        findings.append(contentsOf: sessionEnvironment(context))
        findings.append(.ok("shell startup files reviewed"))
        return findings
    }

    private func launchItems(_ context: ScanContext) -> [Finding] {
        let folders = [
            context.inHome("Library/LaunchAgents"),
            context.system("/Library/LaunchAgents"),
            context.system("/Library/LaunchDaemons")
        ]
        var findings: [Finding] = []
        for file in folders.flatMap({ context.children(of: $0) }) where file.pathExtension == "plist" {
            guard let data = try? Data(contentsOf: file),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
                  let item = plist as? [String: Any] else { continue }
            if item["Label"] as? String == StartupItemsCheck.ownLabel { continue }

            var words = item["ProgramArguments"] as? [String] ?? []
            if let program = item["Program"] as? String { words.insert(program, at: 0) }
            let command = words.joined(separator: " ")
            if command.matches(StartupItemsCheck.runtimePattern) {
                findings.append(.warning("startup item runs a script runtime: \(command.truncated(160))", path: file.path))
            }

            let environment = item["EnvironmentVariables"] as? [String: Any] ?? [:]
            if environment.keys.contains(where: { $0.hasPrefix("DYLD_INSERT") }) {
                findings.append(.warning("startup item injects a library into the program it starts", path: file.path))
            }
        }
        return findings
    }

    private func cronJobs(_ context: ScanContext) -> [Finding] {
        let result = context.runner.run("/usr/bin/crontab", ["-l"])
        guard result.ran, result.status == 0 else { return [] }
        let jobs = result.output.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        return jobs.map { job in
            job.matches(StartupItemsCheck.runtimePattern)
                ? .warning("cron job runs a script runtime: \(job.truncated(160))")
                : .info("cron job: \(job.truncated(160))")
        }
    }

    private func sessionEnvironment(_ context: ScanContext) -> [Finding] {
        StartupItemsCheck.sessionVariables.compactMap { name in
            let result = context.runner.run("/bin/launchctl", ["getenv", name])
            let value = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard result.ran, result.status == 0, !value.isEmpty else { return nil }
            return .warning("every app in this login session starts with \(name)=\(value.truncated(120))")
        }
    }

    private func shellProfiles(_ context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        for name in StartupItemsCheck.profiles {
            let file = context.inHome(name)
            guard let text = context.text(of: file) else { continue }
            for (number, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("#") else { continue }
                if trimmed.matches(StartupItemsCheck.profilePattern) {
                    findings.append(.warning(
                        "shell startup file runs downloaded or inline code, line \(number + 1): \(trimmed.truncated(160))",
                        path: file.path
                    ))
                } else if trimmed.matches(StartupItemsCheck.environmentPattern) {
                    findings.append(.warning(
                        "shell startup file changes how programs load code or check certificates, line \(number + 1): \(trimmed.truncated(160))",
                        path: file.path
                    ))
                }
            }
        }
        return findings
    }
}
