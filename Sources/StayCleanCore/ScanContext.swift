import Foundation

public struct CommandResult: Sendable, Equatable {
    /// Exit status, or `CommandResult.notRun` when the tool could not be started.
    public let status: Int32
    /// Standard output and standard error together.
    public let output: String

    public static let notRunStatus: Int32 = -1
    public static let notRun = CommandResult(status: notRunStatus, output: "")

    public init(status: Int32, output: String) {
        self.status = status
        self.output = output
    }

    public var ran: Bool { status != CommandResult.notRunStatus }
}

/// Runs the few fixed system tools the scanner needs. Checks never build a command
/// line from scanned content, and never go through a shell.
public protocol CommandRunning: Sendable {
    func run(_ executable: String, _ arguments: [String]) -> CommandResult
}

public struct SystemCommandRunner: CommandRunning {
    public init() {}

    public func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else { return .notRun }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return .notRun
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandResult(
            status: process.terminationStatus,
            output: String(decoding: data, as: UTF8.self)
        )
    }
}

/// Everything a check needs to look at the machine. Tests point `home` and `root`
/// at a temporary folder and replace `runner`.
public struct ScanContext: Sendable {
    public let home: URL
    /// Prefix for absolute system paths; "/" on a real machine.
    public let root: URL
    public let hostName: String
    public let indicators: IndicatorSet
    public let scanner: ContentScanner
    public let runner: CommandRunning

    public init(
        home: URL,
        root: URL = URL(fileURLWithPath: "/"),
        hostName: String = "",
        indicators: IndicatorSet = .builtIn,
        runner: CommandRunning = SystemCommandRunner()
    ) {
        self.home = home
        self.root = root
        self.hostName = hostName
        self.indicators = indicators
        self.scanner = ContentScanner(markers: indicators.markers)
        self.runner = runner
    }

    public static func live(indicators: IndicatorSet = .builtIn) -> ScanContext {
        ScanContext(
            home: FileManager.default.homeDirectoryForCurrentUser,
            hostName: Host.current().localizedName ?? ProcessInfo.processInfo.hostName,
            indicators: indicators
        )
    }

    /// A path inside the home folder.
    public func inHome(_ path: String) -> URL {
        home.appendingPathComponent(path)
    }

    /// An absolute system path such as "/Applications".
    public func system(_ path: String) -> URL {
        root.appendingPathComponent(String(path.drop { $0 == "/" }))
    }

    // MARK: Small file helpers shared by the checks

    public func isDirectory(_ url: URL) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
    }

    public func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Direct children of a folder, sorted by name. Empty when it cannot be read.
    public func children(of url: URL) -> [URL] {
        let found = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        return found.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Text of a small settings file, or nil when it is missing or too large to be one.
    public func text(of url: URL, limit: Int = 4_000_000) -> String? {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int,
              size <= limit,
              let data = try? Data(contentsOf: url) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// Expands a path with `*` folder wildcards, relative to `base`.
    public func expand(_ pattern: String, in base: URL) -> [URL] {
        var matches = [base]
        for part in pattern.split(separator: "/") {
            if part == "*" {
                matches = matches.flatMap { children(of: $0).filter(isDirectory) }
            } else {
                matches = matches.map { $0.appendingPathComponent(String(part)) }
            }
        }
        return matches.filter(exists)
    }
}

/// One group of related checks, shown as one section of the report.
public protocol Check: Sendable {
    var id: String { get }
    var title: String { get }
    func run(_ context: ScanContext) -> [Finding]
}

extension String {
    /// First `limit` characters, for showing untrusted text in a report.
    func truncated(_ limit: Int) -> String {
        count > limit ? String(prefix(limit)) + "…" : self
    }

    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}
