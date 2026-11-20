import Foundation

public enum RepoScanError: Error, Equatable, CustomStringConvertible {
    case notARepository(String)

    public var description: String {
        switch self {
        case .notARepository(let path): return "\(path) is not a git repository"
        }
    }
}

/// Scans a git repository before anything in it is installed, built or opened in
/// an editor. Nothing from the repository runs: history is read through git
/// plumbing commands and the working tree is read as plain files.
public struct RepoScanner: Sendable {
    /// Source files larger than this are bundles and are not searched for hiding tricks.
    public static let sizeLimit = 5 * 1024 * 1024
    /// Findings per section before the scanner stops listing more of the same.
    public static let findingLimit = 20
    /// A build config with a line this long is worth opening.
    public static let longLine = 1000

    static let buildConfig = #"(^|/)((babel|postcss|next|jest|rollup|vite|webpack|metro|tailwind|eslint|prettier|vitest|nuxt|svelte|astro)\.config\.(c|m)?(j|t)s|\.babelrc(\.js)?)$"#
    static let sourceExtensions: Set<String> = ["js", "cjs", "mjs", "ts", "tsx", "jsx", "vue", "svelte"]

    public let directory: URL
    public let indicators: IndicatorSet
    private let scanner: ContentScanner
    private let git: Git

    public init(directory: URL, indicators: IndicatorSet = .builtIn) {
        self.directory = directory
        self.indicators = indicators
        scanner = ContentScanner(markers: indicators.markers)
        git = Git(directory: directory)
    }

    public func run() throws -> ScanReport {
        let start = Date()
        guard let gitFolder = git.text("rev-parse", "--absolute-git-dir") else {
            throw RepoScanError.notARepository(directory.path)
        }
        let refs = references()
        var sections = [history(refs)]
        if git.text("rev-parse", "--is-inside-work-tree") == "true" {
            let tree = WorkingTree(root: directory, indicators: indicators, scanner: scanner)
            sections.append(tree.payloads())
            sections.append(tree.dependencies())
            sections.append(tree.review())
        }
        sections.append(gitSettings(URL(fileURLWithPath: gitFolder)))
        return ScanReport(
            kind: .repository,
            target: directory.path,
            toolVersion: StayClean.version,
            startedAt: start,
            finishedAt: Date(),
            sections: sections
        )
    }

    /// Which hiding tricks to look for in a file, by its name.
    static func checks(forPath path: String) -> ContentScanner.Checks {
        let name = (path as NSString).lastPathComponent
        let type = (name as NSString).pathExtension.lowercased()
        if sourceExtensions.contains(type) { return .all }
        if type == "json" || name.hasSuffix("rc") { return [.markers, .padding] }
        return .markers
    }

    // MARK: History

    /// Every commit worth checking: branches, remote branches, tags, and the stash
    /// with its index and untracked-files commits.
    func references() -> [String] {
        var refs = (git.text("for-each-ref", "--format=%(refname)", "refs/heads", "refs/remotes", "refs/tags") ?? "")
            .split(separator: "\n").map(String.init)
            .filter { !$0.hasSuffix("/HEAD") }
        if git.text("rev-parse", "-q", "--verify", "refs/stash^{commit}") != nil {
            refs.append("refs/stash")
            for parent in ["refs/stash^2", "refs/stash^3"]
            where git.text("rev-parse", "-q", "--verify", parent + "^{commit}") != nil {
                refs.append(parent)
            }
        }
        return refs
    }

    private struct Blob {
        let location: String
        let path: String
    }

    private func history(_ refs: [String]) -> SectionResult {
        var findings: [Finding] = []
        var blobs: [String: Blob] = [:]
        var order: [String] = []
        var payloadFiles = Set<String>()
        let payloadNames = indicators.fileNames

        for ref in refs {
            let listing = git.run("ls-tree", "-r", "-l", "-z", ref).output
            for entry in listing.split(separator: 0) {
                // "<mode> <type> <object> <size>\t<path>"
                guard let tab = entry.firstIndex(of: 0x09) else { continue }
                let fields = String(decoding: entry[entry.startIndex..<tab], as: UTF8.self).split(separator: " ")
                let path = String(decoding: entry[entry.index(after: tab)...], as: UTF8.self)
                guard fields.count == 4, fields[1] == "blob" else { continue }
                let location = "\(ref):\(path)"

                if let campaign = payloadNames[(path as NSString).lastPathComponent], payloadFiles.insert(path).inserted {
                    findings.append(.bad("payload file of \(name(of: campaign))", path: location, campaign: campaign))
                }
                let object = String(fields[2])
                guard blobs[object] == nil, let size = Int(fields[3]), size <= RepoScanner.sizeLimit else { continue }
                blobs[object] = Blob(location: location, path: path)
                order.append(object)
            }
        }

        // Each distinct file version is read once, however many refs contain it.
        git.contents(of: order) { object, data in
            guard findings.count < RepoScanner.findingLimit, let blob = blobs[object] else { return }
            let hits = scanner.scan(data, checks: RepoScanner.checks(forPath: blob.path))
            findings.append(contentsOf: RepoScanner.findings(for: hits, location: blob.location, indicators: indicators))
            if blob.path.matches(RepoScanner.buildConfig), !hits.contains(.padding) {
                let longest = RepoScanner.longestLine(data)
                if longest >= RepoScanner.longLine {
                    findings.append(.info("build config has a \(longest)-character line: open it and read to the end of that line", path: blob.location))
                }
            }
        }

        let noun = refs.count == 1 ? "ref" : "refs"
        if !findings.contains(where: { $0.severity >= .warning }) {
            findings.insert(.ok("no payload in \(order.count) file versions across \(refs.count) \(noun)"), at: 0)
        }
        return SectionResult(id: "history", title: "History (\(refs.count) \(noun))", findings: findings)
    }

    static func findings(for hits: Set<ContentHit>, location: String, indicators: IndicatorSet) -> [Finding] {
        var findings: [Finding] = []
        var campaigns = Set<String>()
        for hit in hits {
            if case .marker(let campaign, _) = hit { campaigns.insert(campaign) }
        }
        for campaign in campaigns.sorted() {
            let label = indicators.campaign(campaign)?.name ?? campaign
            findings.append(.bad("marker of \(label)", path: location, campaign: campaign))
        }
        if hits.contains(.padding) {
            findings.append(.bad("code hidden behind \(ContentScanner.paddingThreshold)+ spaces", path: location))
        }
        if hits.contains(.invisibleText) {
            findings.append(.warning("long run of invisible characters (hidden code or instructions?)", path: location))
        }
        if hits.contains(.decodeAndRun) {
            findings.append(.warning("decodes hidden text and runs it as code in one step", path: location))
        }
        if hits.contains(.obfuscatedNames) {
            findings.append(.warning("machine-obfuscated code (\(ContentScanner.obfuscatedNameThreshold)+ scrambled names)", path: location))
        }
        if hits.contains(.bidiControl) {
            findings.append(.info("text-direction control characters: check the code reads the way it runs", path: location))
        }
        return findings
    }

    static func longestLine(_ data: Data) -> Int {
        var longest = 0
        var current = 0
        for byte in data {
            if byte == 0x0A {
                longest = max(longest, current)
                current = 0
            } else {
                current += 1
            }
        }
        return max(longest, current)
    }

    // MARK: Git hooks and settings

    /// Hooks and settings inside the repository's own `.git` folder. They are not
    /// part of any commit, so a copied or unpacked repository can carry them unnoticed.
    private func gitSettings(_ folder: URL) -> SectionResult {
        var findings: [Finding] = []
        let hooks = (try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("hooks").path)) ?? []
        for hook in hooks.sorted() where !hook.hasSuffix(".sample") && !hook.hasPrefix(".") {
            findings.append(.warning(
                "git hook '\(hook)' runs on your machine when you use git in this repository",
                path: folder.appendingPathComponent("hooks/\(hook)").path
            ))
        }
        let config = folder.appendingPathComponent("config")
        if let data = try? Data(contentsOf: config) {
            findings.append(contentsOf: DeveloperSettingsCheck.gitFindings(
                String(decoding: data, as: UTF8.self), path: config.path
            ))
        }
        if findings.isEmpty { findings.append(.ok("no active hooks, no settings that run programs")) }
        return SectionResult(id: "git-settings", title: "Git hooks and settings", findings: findings)
    }

    private func name(of campaign: String) -> String {
        indicators.campaign(campaign)?.name ?? campaign
    }
}
