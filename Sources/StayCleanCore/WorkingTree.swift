import Foundation

/// The checked-out files of a repository, including `node_modules` when it is installed.
struct WorkingTree {
    /// Files and folders that run code, or tell a tool to, when the repository is
    /// installed, opened in an editor or handed to an AI agent.
    static let configurationNames: Set<String> = [
        ".claude", ".mcp.json", "CLAUDE.md", "AGENTS.md", ".cursor", ".cursorrules", ".windsurf",
        ".npmrc", ".yarnrc", ".yarnrc.yml", ".pnpmfile.cjs", ".devcontainer", ".husky", ".githooks", ".envrc"
    ]
    static let editorFiles: Set<String> = [".vscode/tasks.json", ".vscode/settings.json", ".vscode/launch.json"]
    static let lifecycleScripts = ["preinstall", "install", "postinstall", "prepare", "prepublish", "preprepare", "postprepare"]
    static let lockFiles: Set<String> = ["package-lock.json", "yarn.lock", "pnpm-lock.yaml"]
    static let downloadsCode = #"curl |wget |node -e|base64|\| *(ba|z)?sh|bun (run )?[\w./-]+\.js|setup_bun"#

    let root: URL
    let indicators: IndicatorSet
    let scanner: ContentScanner

    private struct Entry {
        let url: URL
        let path: String
        let isDirectory: Bool
        let size: Int
        var name: String { url.lastPathComponent }
        var insideDependencies: Bool { path.contains("node_modules/") }
    }

    /// Every file and folder below the root, except the `.git` folder.
    private func entries() -> [Entry] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey]
        // Listings return real paths, so resolve links in the root first (/tmp, /var on macOS).
        // Otherwise the root would not be a prefix of what it contains.
        var base = root.path
        if let real = realpath(root.path, nil) {
            base = String(cString: real)
            free(real)
        }
        guard let walker = FileManager.default.enumerator(
            at: URL(fileURLWithPath: base), includingPropertiesForKeys: keys, options: [],
            errorHandler: { _, _ in true }
        ) else { return [] }
        let prefix = base.hasSuffix("/") ? base : base + "/"
        var result: [Entry] = []
        for case let url as URL in walker {
            if url.lastPathComponent == ".git" {
                walker.skipDescendants()
                continue
            }
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let isDirectory = values.isDirectory == true
            guard isDirectory || values.isRegularFile == true else { continue }
            let path = url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : url.path
            result.append(Entry(url: url, path: path, isDirectory: isDirectory, size: values.fileSize ?? 0))
        }
        return result.sorted { $0.path < $1.path }
    }

    // MARK: Payloads

    func payloads() -> SectionResult {
        var findings: [Finding] = []
        var files = 0
        let payloadNames = indicators.fileNames
        for entry in entries() where !entry.isDirectory {
            if findings.count >= RepoScanner.findingLimit { break }
            files += 1
            if let campaign = payloadNames[entry.name] {
                let label = indicators.campaign(campaign)?.name ?? campaign
                findings.append(.bad("payload file of \(label)", path: entry.path, campaign: campaign))
                continue
            }
            guard entry.size <= RepoScanner.sizeLimit,
                  let data = try? Data(contentsOf: entry.url, options: .mappedIfSafe) else { continue }
            let hits = scanner.scan(data, checks: RepoScanner.checks(forPath: entry.path))
            findings.append(contentsOf: RepoScanner.findings(for: hits, location: entry.path, indicators: indicators))
        }
        if !findings.contains(where: { $0.severity >= .warning }) {
            findings.insert(.ok("no payload in \(files) files"), at: 0)
        }
        return SectionResult(id: "working-tree", title: "Working tree", findings: findings)
    }

    // MARK: Compromised releases

    /// Compares every locked and installed package version with the releases that
    /// are known to have been published by attackers.
    func dependencies() -> SectionResult {
        let compromised = indicators.packages
        var findings: [Finding] = []
        var versions = Set<String>()
        var sources = 0
        for entry in entries() where !entry.isDirectory && entry.size <= PackageVersions.sizeLimit {
            var found = Set<String>()
            if entry.insideDependencies {
                guard entry.name == "package.json", let data = try? Data(contentsOf: entry.url),
                      let package = PackageVersions.installed(data) else { continue }
                found = [package]
            } else if PackageVersions.lockFileNames.contains(entry.name) {
                guard let data = try? Data(contentsOf: entry.url) else { continue }
                found = PackageVersions.locked(fileName: entry.name, data: data)
                sources += 1
            } else {
                continue
            }
            versions.formUnion(found)
            for package in found.sorted() where findings.count < RepoScanner.findingLimit {
                guard let campaign = compromised[package] else { continue }
                let label = indicators.campaign(campaign)?.name ?? campaign
                findings.append(.bad("\(package) is a release published by attackers (\(label))", path: entry.path, campaign: campaign))
            }
        }
        if findings.isEmpty {
            findings.append(versions.isEmpty
                ? .ok("no lock file and no installed packages to check")
                : .ok("\(versions.count) package versions checked, none is a known compromised release"))
        }
        return SectionResult(id: "dependencies", title: "Known compromised packages", findings: findings)
    }

    // MARK: Things that run code

    func review() -> SectionResult {
        var findings: [Finding] = []
        for entry in entries() where !entry.insideDependencies {
            if entry.name == "package.json" {
                findings.append(contentsOf: lifecycle(entry))
            } else if WorkingTree.lockFiles.contains(entry.name) {
                findings.append(contentsOf: foreignSources(entry))
            } else if entry.name == ".gitattributes" {
                if text(entry)?.matches(#"(?m)^[^#\n]*\bfilter="#) == true {
                    findings.append(.info("names a git filter, which runs a program on checkout if one is configured", path: entry.path))
                }
            } else if WorkingTree.editorFiles.contains(where: { entry.path == $0 || entry.path.hasSuffix("/" + $0) }) {
                findings.append(contentsOf: editor(entry))
            } else if entry.path.contains(".github/workflows/"), entry.name.matches(#"\.ya?ml$"#) {
                findings.append(contentsOf: workflow(entry))
            } else if WorkingTree.configurationNames.contains(entry.name) {
                findings.append(contentsOf: configuration(entry))
            } else if entry.name.matches(#"^settings.*\.json$"#), entry.path.contains(".claude/") {
                if text(entry)?.matches(#""allow"[^\]]*Bash\((node|npm|npx|curl|python3?|bash|sh)\b"#) == true {
                    findings.append(.warning("AI agent settings pre-approve shell commands (node, npm, curl, python or a shell)", path: entry.path))
                }
            }
        }
        if findings.isEmpty { findings.append(.ok("nothing here runs code on install or open")) }
        // Warnings first; within one severity the order stays by path.
        findings = findings.enumerated()
            .sorted { ($0.element.severity, $1.offset) > ($1.element.severity, $0.offset) }
            .map(\.element)
        return SectionResult(id: "runs-code", title: "Code that runs on install or open", findings: findings)
    }

    private func text(_ entry: Entry) -> String? {
        guard entry.size <= RepoScanner.sizeLimit, let data = try? Data(contentsOf: entry.url) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private func lifecycle(_ entry: Entry) -> [Finding] {
        guard let data = try? Data(contentsOf: entry.url),
              let package = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scripts = package["scripts"] as? [String: Any] else { return [] }
        return WorkingTree.lifecycleScripts.compactMap { name in
            guard let command = scripts[name] as? String else { return nil }
            let message = "\(name) script runs on install: \(command.truncated(160))"
            return command.matches(WorkingTree.downloadsCode)
                ? .warning(message, path: entry.path)
                : .info(message, path: entry.path)
        }
    }

    private func foreignSources(_ entry: Entry) -> [Finding] {
        guard let text = text(entry) else { return [] }
        let pattern = #"(resolved|tarball)"?:? ?"?((https?|git[^:"]*)://[^"\s]+)"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        var sources: [String] = []
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range(at: 2), in: text) else { continue }
            let source = String(text[range])
            if source.contains("registry.npmjs.org") || source.contains("registry.yarnpkg.com") { continue }
            if !sources.contains(source) { sources.append(source) }
        }
        return sources.prefix(5).map {
            .info("dependency does not come from the npm registry: \($0.truncated(160))", path: entry.path)
        }
    }

    private func workflow(_ entry: Entry) -> [Finding] {
        guard let text = text(entry) else { return [] }
        var findings: [Finding] = []
        if text.matches(#"toJSON\(\s*secrets\s*\)"#) {
            findings.append(.warning("workflow reads every repository secret at once (toJSON(secrets))", path: entry.path))
        }
        if text.matches(#"pull_request_target"#) {
            findings.append(.info("workflow runs with repository secrets on pull requests from forks", path: entry.path))
        }
        if text.matches(#"(curl|wget) [^\n|]*\| *(sudo )?(ba|z)?sh"#) {
            findings.append(.info("workflow downloads a script and runs it without checking it", path: entry.path))
        }
        if text.matches(#"runs-on:[^\n]*self-hosted"#) {
            findings.append(.info("workflow runs on a self-hosted runner: a machine someone owns, not one of GitHub's", path: entry.path))
        }
        return findings
    }

    private func editor(_ entry: Entry) -> [Finding] {
        if entry.name == "tasks.json", text(entry)?.matches(#""runOn"\s*:\s*"folderOpen""#) == true {
            return [.warning("editor task runs by itself as soon as the folder is opened", path: entry.path)]
        }
        return [.info("editor settings that can run or configure code", path: entry.path)]
    }

    private func configuration(_ entry: Entry) -> [Finding] {
        if entry.name == ".yarnrc.yml", text(entry)?.matches(#"(?m)^\s*yarnPath\s*:"#) == true {
            return [.warning("yarnPath runs a checked-in yarn binary on every yarn command", path: entry.path)]
        }
        return [.info("runs or configures code", path: entry.path)]
    }
}
