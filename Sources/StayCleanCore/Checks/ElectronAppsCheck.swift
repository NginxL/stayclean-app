import Foundation

/// Desktop apps built on Electron carry their JavaScript in `app.asar` or an `app`
/// folder. A poisoned build or a patched install leaves the markers there.
public struct ElectronAppsCheck: Check {
    public let id = "electron-apps"
    public let title = "Electron apps in /Applications"

    public init() {}

    public func run(_ context: ScanContext) -> [Finding] {
        let folders = [context.system("/Applications"), context.inHome("Applications")]
        let apps = folders.flatMap { context.children(of: $0) }.filter { $0.pathExtension == "app" }

        var findings: [Finding] = []
        var checked = 0
        let tree = TreeScanner(context: context, limit: 2)
        for app in apps {
            let resources = app.appendingPathComponent("Contents/Resources")
            let archive = resources.appendingPathComponent("app.asar")
            let folder = resources.appendingPathComponent("app")
            let hasArchive = context.exists(archive)
            let hasFolder = context.isDirectory(folder)
            guard hasArchive || hasFolder else { continue }
            checked += 1

            if hasArchive {
                let size = (try? FileManager.default.attributesOfItem(atPath: archive.path))?[.size] as? Int ?? 0
                findings.append(contentsOf: tree.scan(file: archive, size: size))
            }
            if hasFolder {
                findings.append(contentsOf: tree.scan(folder))
            }
        }
        findings.append(.ok("Electron apps checked: \(checked)"))
        return findings
    }
}
