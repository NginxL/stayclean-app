import Foundation

/// Places where downloaded JavaScript sits outside any project: the npx cache,
/// global Bun packages and editor extensions.
public struct PackageCachesCheck: Check {
    public let id = "package-caches"
    public let title = "npx cache and editor extensions"

    static let folders = [
        ".npm/_npx",
        ".bun/install/global",
        ".vscode/extensions",
        ".vscode-insiders/extensions",
        ".vscode-oss/extensions",
        ".cursor/extensions",
        ".windsurf/extensions"
    ]

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        let present = PackageCachesCheck.folders.map(context.inHome).filter(context.isDirectory)
        guard !present.isEmpty else {
            return [.ok("nothing to check (no npx cache or editor extensions yet)")]
        }
        let tree = TreeScanner(context: context)
        return present.flatMap { folder -> [Finding] in
            let hits = tree.scan(folder)
            return hits.isEmpty ? [.ok("clean: \(folder.path)")] : hits
        }
    }
}
