import Foundation

public struct UsageError: Error, Equatable, CustomStringConvertible {
    public let description: String

    public init(_ description: String) {
        self.description = description
    }
}

/// What the command-line tool was asked to do. Parsing is separate from running
/// so it can be tested without touching the machine.
public struct CommandLineOptions: Equatable, Sendable {
    public enum Command: Equatable, Sendable {
        case machine
        case repository(String)
        case indicators
        case selfTest
        case version
        case help
    }

    public var command: Command = .machine
    public var format: ReportFormatter.Format = .text
    public var quiet = false
    /// Folder for a saved Markdown report; nil when no report was asked for.
    public var reportDirectory: String?
    /// Extra indicator files, added to the built-in ones and the user folder.
    public var indicatorFiles: [String] = []

    public static let defaultReportDirectory = "~/.stayclean/reports"

    public static let usage = """
    stayclean \(StayClean.version): check a Mac or a git repository for supply-chain backdoors.
    Read-only. Nothing from the scanned files is ever run.

    Usage:
      stayclean [scan] [options]        scan this Mac
      stayclean repo <folder> [options] scan a git repository before installing or opening it
      stayclean indicators              list the campaigns the scanner knows
      stayclean selftest                plant a harmless sample of everything the scanner
                                        looks for in a temporary folder and check each is found

    Options:
      --json                 print the report as JSON
      --markdown             print the report as Markdown
      --quiet                print only warnings, bad findings and the result
      --report               also save a Markdown report in \(defaultReportDirectory)
      --report-dir <folder>  also save a Markdown report in <folder>
      --indicators <file>    add campaigns from a JSON file (can be repeated)
      --version, --help

    Exit codes: 0 clean, 1 infected or payload found, 2 warnings only, 64 usage error.
    selftest exits with 0 when every sample was recognised and 1 when one was missed.
    """

    public init() {}

    public static func parse(_ arguments: [String]) throws -> CommandLineOptions {
        var options = CommandLineOptions()
        var positional: [String] = []
        var index = 0

        func value(after flag: String) throws -> String {
            index += 1
            guard index < arguments.count, !arguments[index].hasPrefix("--") else {
                throw UsageError("\(flag) needs a value")
            }
            return arguments[index]
        }

        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--json": options.format = .json
            case "--markdown": options.format = .markdown
            case "--quiet": options.quiet = true
            case "--report": options.reportDirectory = options.reportDirectory ?? defaultReportDirectory
            case "--report-dir": options.reportDirectory = try value(after: argument)
            case "--indicators": options.indicatorFiles.append(try value(after: argument))
            case "--version": options.command = .version
            case "-h", "--help": options.command = .help
            default:
                guard !argument.hasPrefix("-") else { throw UsageError("unknown option \(argument)") }
                positional.append(argument)
            }
            index += 1
        }

        if options.command == .version || options.command == .help { return options }
        switch positional.first {
        case nil, "scan":
            guard positional.count <= 1 else { throw UsageError("unexpected argument \(positional[1])") }
        case "repo":
            guard positional.count == 2 else { throw UsageError("repo needs exactly one folder") }
            options.command = .repository(positional[1])
        case "indicators":
            guard positional.count == 1 else { throw UsageError("unexpected argument \(positional[1])") }
            options.command = .indicators
        case "selftest":
            guard positional.count == 1 else { throw UsageError("unexpected argument \(positional[1])") }
            options.command = .selfTest
        case let other?:
            throw UsageError("unknown command \(other)")
        }
        return options
    }
}
