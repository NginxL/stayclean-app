import Foundation

/// Python runs every `import` line of every `.pth` file in `site-packages` each time
/// it starts, before any script. A poisoned package uses this to run on every
/// `python` and `pip` command without being imported.
public struct PythonStartupCheck: Check {
    public let id = "python-startup"
    public let title = "Code that runs when Python starts"

    static let systemPatterns = [
        "/opt/homebrew/lib/*/site-packages",
        "/usr/local/lib/*/site-packages",
        "/Library/Python/*/site-packages",
        "/Library/Frameworks/Python.framework/Versions/*/lib/*/site-packages"
    ]
    static let homePatterns = [
        "Library/Python/*/lib/python/site-packages",
        ".local/lib/*/site-packages",
        ".pyenv/versions/*/lib/*/site-packages",
        ".local/pipx/venvs/*/lib/*/site-packages",
        "miniconda3/lib/*/site-packages",
        "anaconda3/lib/*/site-packages",
        "miniforge3/lib/*/site-packages"
    ]

    /// What an ordinary `.pth` line never needs: decoding, running text as code,
    /// starting programs or opening connections.
    static let suspicious = #"base64|\bexec\(|\beval\(|\bcompile\(|subprocess|os\.system|os\.popen|urllib|urlopen|requests\.|socket|codecs\.decode|marshal|zlib"#
    /// Files Python imports by itself at startup when they exist.
    static let customisation = ["sitecustomize.py", "usercustomize.py"]

    public init() {}

    /// Every `site-packages` folder in the usual places on this machine.
    static func folders(_ context: ScanContext) -> [URL] {
        let system = systemPatterns.flatMap { context.expand($0, in: context.root) }
        let perUser = homePatterns.flatMap { context.expand($0, in: context.home) }
        return (system + perUser).filter(context.isDirectory)
    }

    public func run(_ context: ScanContext) -> [Finding] {
        let folders = PythonStartupCheck.folders(context)
        guard !folders.isEmpty else { return [.ok("no Python packages installed in the usual places")] }

        var findings: [Finding] = []
        for folder in folders {
            for file in context.children(of: folder) {
                if file.pathExtension == "pth" {
                    findings.append(contentsOf: startupLines(file, context))
                } else if PythonStartupCheck.customisation.contains(file.lastPathComponent) {
                    findings.append(.info("Python imports this file every time it starts", path: file.path))
                }
            }
        }
        let noun = folders.count == 1 ? "folder" : "folders"
        findings.append(.ok("\(folders.count) site-packages \(noun) reviewed"))
        return findings
    }

    private func startupLines(_ file: URL, _ context: ScanContext) -> [Finding] {
        guard let text = context.text(of: file) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            // Only lines that start with "import" are run; the others are folder names.
            guard line.hasPrefix("import ") || line.hasPrefix("import\t"),
                  String(line).matches(PythonStartupCheck.suspicious) else { return nil }
            return .warning(
                "runs hidden or downloaded code every time Python starts: \(String(line).truncated(160))",
                path: file.path
            )
        }
    }
}
