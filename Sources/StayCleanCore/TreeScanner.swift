import Foundation

/// Walks a folder of installed JavaScript (global packages, caches, editor
/// extensions, an unpacked app) and reports files that carry a payload.
public struct TreeScanner: Sendable {
    public static let codeExtensions: Set<String> = ["js", "cjs", "mjs"]
    public static let markerOnlyExtensions: Set<String> = ["json", "asar"]
    /// Source files larger than this are bundles; markers are still searched in archives.
    public static let sourceSizeLimit = 5 * 1024 * 1024

    public let context: ScanContext
    /// Stop after this many findings; one is enough to call the folder infected.
    public let limit: Int

    public init(context: ScanContext, limit: Int = 5) {
        self.context = context
        self.limit = limit
    }

    public func scan(_ directory: URL) -> [Finding] {
        var findings: [Finding] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(
            at: directory, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }
        ) else { return [] }

        let payloadNames = context.indicators.fileNames
        let compromised = context.indicators.packages
        for case let file as URL in walker {
            if findings.count >= limit { break }
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { continue }

            if let campaign = payloadNames[file.lastPathComponent] {
                findings.append(.bad("payload file of \(name(of: campaign))", path: file.path, campaign: campaign))
                continue
            }
            if file.lastPathComponent == "package.json", !compromised.isEmpty,
               (values.fileSize ?? 0) <= TreeScanner.sourceSizeLimit,
               let data = try? Data(contentsOf: file),
               let package = PackageVersions.installed(data),
               let campaign = compromised[package] {
                findings.append(.bad(
                    "\(package) is a release published by attackers (\(name(of: campaign)))",
                    path: file.path, campaign: campaign
                ))
            }
            findings.append(contentsOf: scan(file: file, size: values.fileSize ?? 0))
        }
        return Array(findings.prefix(limit))
    }

    /// Checks one file. Returns nothing for file types the scanner does not read.
    public func scan(file: URL, size: Int) -> [Finding] {
        let type = file.pathExtension.lowercased()
        let checks: ContentScanner.Checks
        if TreeScanner.codeExtensions.contains(type) {
            guard size <= TreeScanner.sourceSizeLimit else { return [] }
            checks = .all
        } else if TreeScanner.markerOnlyExtensions.contains(type) {
            guard type == "asar" || size <= TreeScanner.sourceSizeLimit else { return [] }
            checks = .markers
        } else {
            return []
        }
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return [] }
        return TreeScanner.findings(for: context.scanner.scan(data, checks: checks), path: file.path, context: context)
    }

    /// Turns content hits into findings. Bidirectional controls are not reported here:
    /// installed packages ship plenty of right-to-left text.
    static func findings(for hits: Set<ContentHit>, path: String, context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        var campaigns = Set<String>()
        for hit in hits {
            if case .marker(let campaign, _) = hit { campaigns.insert(campaign) }
        }
        for campaign in campaigns.sorted() {
            let label = context.indicators.campaign(campaign)?.name ?? campaign
            findings.append(.bad("marker of \(label)", path: path, campaign: campaign))
        }
        if hits.contains(.padding) {
            findings.append(.bad("code hidden behind \(ContentScanner.paddingThreshold)+ spaces", path: path))
        }
        if hits.contains(.invisibleText) {
            findings.append(.warning("long run of invisible characters (hidden code or instructions?)", path: path))
        }
        if hits.contains(.decodeAndRun) {
            findings.append(.warning("decodes hidden text and runs it as code in one step", path: path))
        }
        if hits.contains(.obfuscatedNames) {
            findings.append(.warning("machine-obfuscated code (\(ContentScanner.obfuscatedNameThreshold)+ scrambled names)", path: path))
        }
        return findings
    }

    private func name(of campaign: String) -> String {
        context.indicators.campaign(campaign)?.name ?? campaign
    }
}
