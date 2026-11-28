import Foundation

/// Per-user settings that decide where packages come from and what git runs.
/// Changing one of them is a quiet way to hijack every later install or commit.
public struct DeveloperSettingsCheck: Check {
    public let id = "developer-settings"
    public let title = "Package manager and git settings"

    static let officialRegistries = ["registry.npmjs.org", "registry.yarnpkg.com"]
    static let pipFiles = [".pip/pip.conf", ".config/pip/pip.conf", "Library/Application Support/pip/pip.conf"]
    static let gitFiles = [".gitconfig", ".config/git/config"]

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        let findings = npm(context) + yarn(context) + pip(context) + git(context)
        return findings.isEmpty ? [.ok("package managers and git use their default sources")] : findings
    }

    // MARK: npm and yarn

    private func npm(_ context: ScanContext) -> [Finding] {
        let file = context.inHome(".npmrc")
        let settings = keyValues(context.text(of: file) ?? "")
        var findings: [Finding] = []

        for (key, value) in settings where key == "registry" || key.hasSuffix(":registry") {
            guard !DeveloperSettingsCheck.officialRegistries.contains(where: value.contains) else { continue }
            let message = key == "registry"
                ? "npm installs every package from \(value.truncated(120)) instead of the npm registry"
                : "npm installs \(key.dropLast(":registry".count)) packages from \(value.truncated(120))"
            findings.append(key == "registry" ? .warning(message, path: file.path) : .info(message, path: file.path))
        }

        for (key, value) in settings {
            switch key {
            case "strict-ssl" where value == "false":
                findings.append(.warning("npm does not check the registry's certificate (strict-ssl=false)", path: file.path))
            case "proxy", "https-proxy":
                findings.append(.warning("npm sends installs through the proxy \(value.truncated(120))", path: file.path))
            case "cafile", "ca":
                findings.append(.info("npm trusts an extra certificate authority (\(key))", path: file.path))
            default:
                break
            }
        }

        if settings.contains(where: { $0.key == "ignore-scripts" && $0.value == "true" }) {
            findings.append(.ok("npm ignore-scripts=true"))
        } else if !NodeInstallsCheck.folders(context).isEmpty {
            findings.append(.warning("npm runs install scripts (set: npm config set ignore-scripts true)"))
        }
        return findings
    }

    private func yarn(_ context: ScanContext) -> [Finding] {
        let file = context.inHome(".yarnrc.yml")
        guard let text = context.text(of: file), text.matches(#"(?m)^\s*yarnPath\s*:"#) else { return [] }
        return [.warning("yarnPath makes every yarn command run a yarn binary from a file", path: file.path)]
    }

    // MARK: pip

    private func pip(_ context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        for file in DeveloperSettingsCheck.pipFiles.map(context.inHome) {
            for (key, value) in keyValues(context.text(of: file) ?? "")
            where key == "index-url" || key == "extra-index-url" {
                guard !value.contains("pypi.org") else { continue }
                findings.append(.warning("pip installs packages from \(value.truncated(120))", path: file.path))
            }
        }
        return findings
    }

    // MARK: git

    private func git(_ context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        for file in DeveloperSettingsCheck.gitFiles.map(context.inHome) {
            guard let text = context.text(of: file) else { continue }
            findings.append(contentsOf: DeveloperSettingsCheck.gitFindings(text, path: file.path))
        }
        return findings
    }

    /// Settings in a git config file that make git run a program or rewrite where it
    /// connects. Shared with the repository scanner, which reads `.git/config`.
    static func gitFindings(_ text: String, path: String, severity: Severity = .warning) -> [Finding] {
        var findings: [Finding] = []
        var section = ""
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") {
                section = trimmed.lowercased()
                continue
            }
            guard let equals = trimmed.firstIndex(of: "="), !trimmed.hasPrefix("#"), !trimmed.hasPrefix(";") else { continue }
            let key = trimmed[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
            let value = trimmed[trimmed.index(after: equals)...].trimmingCharacters(in: .whitespaces)

            var message: String?
            if section.hasPrefix("[core") {
                switch key {
                case "hookspath":
                    message = "git runs hooks from \(value.truncated(120)) in every repository"
                case "sshcommand":
                    message = "git connects through a custom command: \(value.truncated(120))"
                case "fsmonitor" where !["true", "false"].contains(value.lowercased()):
                    message = "git runs a program on every status check: \(value.truncated(120))"
                case "pager" where value.matches(RemoteAccessCheck.downloadedCode):
                    message = "git pager runs a command: \(value.truncated(120))"
                default:
                    break
                }
            } else if section.hasPrefix("[http") && key == "sslverify" && value.lowercased() == "false" {
                message = "git does not check server certificates (http.sslVerify=false)"
            } else if section.hasPrefix("[http") && key == "proxy" && !value.isEmpty {
                message = "git connects through the proxy \(value.truncated(120))"
            } else if section.hasPrefix("[url") && key == "insteadof" {
                message = "git rewrites \(value.truncated(80)) to \(section.truncated(120))"
            } else if section.hasPrefix("[credential") && key == "helper" && value.hasPrefix("store") {
                message = "git saves passwords in plain text (credential.helper=store)"
            } else if section.hasPrefix("[filter") && !section.contains("lfs")
                        && ["clean", "smudge", "process"].contains(key) {
                message = "git filter runs a program on checkout: \(value.truncated(120))"
            }
            if let message {
                findings.append(Finding(severity, message, path: path))
            }
        }
        return findings
    }

    /// `key = value` lines of an ini-style file, without sections and comments.
    private func keyValues(_ text: String) -> [(key: String, value: String)] {
        text.split(separator: "\n").compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#"), !trimmed.hasPrefix(";"), !trimmed.hasPrefix("["),
                  let equals = trimmed.firstIndex(of: "=") else { return nil }
            return (
                trimmed[..<equals].trimmingCharacters(in: .whitespaces).lowercased(),
                trimmed[trimmed.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            )
        }
    }
}
