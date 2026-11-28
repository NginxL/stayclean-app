import Foundation
import StayCleanCore

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

func expand(_ path: String) -> URL {
    URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
}

let options: CommandLineOptions
do {
    options = try CommandLineOptions.parse(Array(CommandLine.arguments.dropFirst()))
} catch {
    fail("stayclean: \(error)\n\n\(CommandLineOptions.usage)", code: 64)
}

if options.command == .version {
    print(StayClean.version)
    exit(0)
}
if options.command == .help {
    print(CommandLineOptions.usage)
    exit(0)
}

let home = FileManager.default.homeDirectoryForCurrentUser
let loaded = IndicatorSet.standard(
    userDirectory: home.appendingPathComponent(IndicatorSet.userDirectory),
    extraFiles: options.indicatorFiles.map(expand)
)
for problem in loaded.problems {
    FileHandle.standardError.write(Data("stayclean: skipped indicator file: \(problem)\n".utf8))
}
let indicators = loaded.indicators

if options.command == .indicators {
    for campaign in indicators.campaigns {
        print("\(campaign.id)  \(campaign.firstSeen)  \(campaign.name)  (\(campaign.indicatorCount) indicators)")
    }
    exit(0)
}

let terminal = isatty(STDOUT_FILENO) == 1 && ProcessInfo.processInfo.environment["NO_COLOR"] == nil

if options.command == .selfTest {
    let result = SelfTest(indicators: indicators).run()
    print(result.text(color: terminal), terminator: "")
    exit(result.passed ? 0 : 1)
}

let report: ScanReport
switch options.command {
case .repository(let folder):
    do {
        report = try RepoScanner(directory: expand(folder), indicators: indicators).run()
    } catch {
        fail("stayclean: \(error)", code: 64)
    }
default:
    report = MachineScanner(context: .live(indicators: indicators)).run()
}

let formatter = ReportFormatter(quiet: options.quiet, color: terminal && options.format == .text)
print(formatter.string(report, as: options.format), terminator: "")

if let directory = options.reportDirectory {
    let folder = expand(directory)
    let file = folder.appendingPathComponent(ReportFormatter.fileName(for: report))
    do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(formatter.markdown(report).utf8).write(to: file)
        FileHandle.standardError.write(Data("Report: \(file.path)\n".utf8))
    } catch {
        fail("stayclean: could not save the report: \(error.localizedDescription)", code: 74)
    }
}

exit(report.verdict.exitCode)
