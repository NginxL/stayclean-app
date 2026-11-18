import Foundation

/// Payloads unpack themselves into hidden folders in the home folder, where a
/// plain `ls` does not show them.
public struct StagingFoldersCheck: Check {
    public let id = "staging-folders"
    public let title = "Hidden malware staging folders in your home folder"

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        var findings: [Finding] = []
        var reported = Set<String>()

        for (path, campaign) in context.indicators.homePaths {
            let url = context.inHome(path)
            guard context.exists(url), reported.insert(url.path).inserted else { continue }
            let label = context.indicators.campaign(campaign)?.name ?? campaign
            findings.append(.bad("staging folder of \(label)", path: url.path, campaign: campaign))
        }

        // A node_modules folder inside a hidden folder is unusual but not proof.
        let hidden = context.children(of: context.home)
            .filter { $0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != ".Trash" }
            .filter(context.isDirectory)
        for folder in hidden {
            let candidates = [folder] + context.children(of: folder).filter(context.isDirectory)
            for candidate in candidates where candidate.lastPathComponent.contains("node_module") {
                guard reported.insert(candidate.path).inserted else { continue }
                findings.append(.warning(
                    "node_modules inside a hidden folder (fine if you know what put it there)",
                    path: candidate.path
                ))
            }
        }

        return findings.isEmpty ? [.ok("none")] : findings
    }
}
