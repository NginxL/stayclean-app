import Foundation

/// Global `node_modules` folders: is the npm CLI itself modified, and does any
/// globally installed package carry a payload?
public struct NodeInstallsCheck: Check {
    public let id = "node-installs"
    public let title = "Node.js installs (npm CLI integrity)"

    /// A clean `npm/lib/cli.js` is a ~400 byte launcher. The backdoor appends its loader there.
    public static let cleanCliSizeLimit = 2000

    static let systemFolders = ["/opt/homebrew/lib/node_modules", "/usr/local/lib/node_modules"]
    static let homePatterns = [
        ".nvm/versions/node/*/lib/node_modules",
        ".volta/tools/image/node/*/lib/node_modules",
        ".local/share/fnm/node-versions/*/installation/lib/node_modules",
        ".asdf/installs/nodejs/*/lib/node_modules",
        ".nodenv/versions/*/lib/node_modules"
    ]

    public init() {}

    /// Every global `node_modules` folder on this machine.
    public static func folders(_ context: ScanContext) -> [URL] {
        let system = systemFolders.map(context.system).filter(context.isDirectory)
        let perUser = homePatterns.flatMap { context.expand($0, in: context.home) }.filter(context.isDirectory)
        return system + perUser
    }

    public func run(_ context: ScanContext) -> [Finding] {
        let folders = NodeInstallsCheck.folders(context)
        guard !folders.isEmpty else { return [.ok("no global node_modules found")] }

        var findings: [Finding] = []
        let tree = TreeScanner(context: context)
        for folder in folders {
            let cli = folder.appendingPathComponent("npm/lib/cli.js")
            if let size = (try? FileManager.default.attributesOfItem(atPath: cli.path))?[.size] as? Int {
                if size > NodeInstallsCheck.cleanCliSizeLimit {
                    findings.append(.bad(
                        "npm CLI is \(size) bytes (a clean one is about 400): the npm command itself is modified",
                        path: cli.path
                    ))
                } else {
                    findings.append(.ok("npm CLI unmodified (\(size) bytes): \(cli.path)"))
                }
            }

            let hits = tree.scan(folder)
            if hits.isEmpty {
                let packages = context.children(of: folder).map(\.lastPathComponent).filter { !$0.hasPrefix(".") }
                let noun = packages.count == 1 ? "package" : "packages"
                findings.append(.ok("global packages clean: \(folder.path) (\(packages.count) \(noun): \(packages.joined(separator: " ")))"))
            } else {
                findings.append(contentsOf: hits)
            }
        }
        return findings
    }
}
