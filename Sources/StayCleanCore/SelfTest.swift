import Foundation

/// Proves that the scanner recognises what it says it recognises.
///
/// The self-test plants a harmless sample of every indicator and every hiding
/// trick in a throwaway folder, scans that folder with the real checks and
/// reports any sample that was missed. It also scans clean samples, which must
/// raise no alarm. Nothing is planted outside the temporary folder, nothing is
/// run, and the folder is deleted afterwards.
public struct SelfTest: Sendable {
    public struct Outcome: Sendable, Equatable {
        public let group: String
        public let name: String
        /// Samples planted for this line.
        public let planted: Int
        /// Samples the scanner recognised.
        public let recognised: Int

        public var passed: Bool { planted == recognised }
    }

    public struct Report: Sendable, Equatable {
        public let outcomes: [Outcome]

        public var planted: Int { outcomes.reduce(0) { $0 + $1.planted } }
        public var recognised: Int { outcomes.reduce(0) { $0 + $1.recognised } }
        public var passed: Bool { !outcomes.isEmpty && outcomes.allSatisfy(\.passed) }
        public var groups: [String] {
            outcomes.reduce(into: [String]()) { names, outcome in
                if !names.contains(outcome.group) { names.append(outcome.group) }
            }
        }

        public var summary: String {
            passed
                ? "SELF-TEST passed  (\(recognised) of \(planted) samples recognised)"
                : "SELF-TEST FAILED  (\(recognised) of \(planted) samples recognised)"
        }

        /// The report in the same shape as a scan report.
        public func text(color: Bool = false) -> String {
            func paint(_ text: String, _ code: String) -> String {
                color ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text
            }
            var lines: [String] = []
            for group in groups {
                lines.append("== \(group)")
                for outcome in outcomes where outcome.group == group {
                    let count = outcome.planted == 1 ? "" : "  (\(outcome.recognised) of \(outcome.planted))"
                    lines.append(outcome.passed
                        ? "\(paint("ok", "32"))    \(outcome.name)\(count)"
                        : "\(paint("MISS", "1;31"))  \(outcome.name)\(count)")
                }
            }
            lines.append("")
            lines.append(paint(summary, passed ? "1;32" : "1;31"))
            return lines.joined(separator: "\n") + "\n"
        }
    }

    public static let campaignsGroup = "Known campaigns"
    public static let machineGroup = "Hiding tricks and risky settings on a Mac"
    public static let repositoryGroup = "A repository before it is installed"
    public static let cleanGroup = "Clean samples raise no alarm"

    public let indicators: IndicatorSet

    public init(indicators: IndicatorSet = .builtIn) {
        self.indicators = indicators
    }

    public func run() -> Report {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("stayclean-selftest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let sandboxes = SandboxFactory(base: folder, indicators: indicators)
        return Report(
            outcomes: campaignOutcomes(sandboxes) + machineOutcomes(sandboxes)
                + repositoryOutcomes(sandboxes) + cleanOutcomes(sandboxes)
        )
    }

    // MARK: Known campaigns

    /// One sample per indicator of every loaded campaign, built-in or added by the user.
    private func campaignOutcomes(_ sandboxes: SandboxFactory) -> [Outcome] {
        let modules = "opt/homebrew/lib/node_modules"
        return indicators.campaigns.compactMap { campaign in
            var parts: [String] = []
            var planted = 0
            var recognised = 0

            func count(_ noun: String, _ samples: [Bool]) {
                guard !samples.isEmpty else { return }
                planted += samples.count
                recognised += samples.filter { $0 }.count
                parts.append("\(samples.count) \(noun)\(samples.count == 1 ? "" : "s")")
            }
            func found(_ check: Check, _ plant: (Sandbox) -> Void) -> Bool {
                let sandbox = sandboxes.make()
                plant(sandbox)
                return check.run(sandbox.context).contains { $0.severity == .bad && $0.campaign == campaign.id }
            }

            count("text marker", campaign.strings.map { text in
                found(NodeInstallsCheck()) { $0.system("\(modules)/sample/index.js", "var sample = '\(text)';\n") }
            })
            count("file name", campaign.fileNames.map { name in
                found(PackageCachesCheck()) { $0.home(".npm/_npx/sample/node_modules/sample/\(name)", "\n") }
            })
            count("staging folder", campaign.homePaths.map { path in
                found(StagingFoldersCheck()) { $0.home("\(path)/sample.txt", "\n") }
            })
            count("compromised release", campaign.packages.map { package in
                let name = String(package[..<(package.lastIndex(of: "@") ?? package.endIndex)])
                let version = String(package[package.index(after: package.lastIndex(of: "@") ?? package.startIndex)...])
                return found(NodeInstallsCheck()) {
                    $0.system("\(modules)/\(name)/package.json", #"{"name": "\#(name)", "version": "\#(version)"}"#)
                }
            })
            guard planted > 0 else { return nil }
            return Outcome(
                group: SelfTest.campaignsGroup,
                name: "\(campaign.name): \(parts.joined(separator: ", "))",
                planted: planted, recognised: recognised
            )
        }
    }

    // MARK: Hiding tricks and settings

    private func machineOutcomes(_ sandboxes: SandboxFactory) -> [Outcome] {
        MachineSample.all(indicators: indicators).map { sample in
            let sandbox = sandboxes.make()
            sample.plant(sandbox)
            let hit = sample.check.run(sandbox.context).contains {
                $0.severity == sample.severity && $0.message.contains(sample.fragment)
            }
            return Outcome(group: SelfTest.machineGroup, name: sample.name, planted: 1, recognised: hit ? 1 : 0)
        }
    }

    // MARK: Repository

    private func repositoryOutcomes(_ sandboxes: SandboxFactory) -> [Outcome] {
        let sandbox = sandboxes.make()
        let samples = RepositorySample.all(indicators: indicators)
        guard let repository = sandbox.repository(history: samples.filter(\.inHistory), workingTree: samples.filter { !$0.inHistory }),
              let report = try? RepoScanner(directory: repository, indicators: indicators).run() else {
            return [Outcome(group: SelfTest.repositoryGroup, name: "a sample repository could not be created", planted: samples.count, recognised: 0)]
        }
        return samples.map { sample in
            let findings = report.sections.first { $0.id == sample.section }?.findings ?? []
            let hit = findings.contains { $0.severity == sample.severity && $0.message.contains(sample.fragment) }
            return Outcome(group: SelfTest.repositoryGroup, name: sample.name, planted: 1, recognised: hit ? 1 : 0)
        }
    }

    // MARK: Clean samples

    private func cleanOutcomes(_ sandboxes: SandboxFactory) -> [Outcome] {
        let machine = sandboxes.make()
        CleanSample.plant(machine)
        let report = MachineScanner(context: machine.context).run()
        var outcomes = [Outcome(
            group: SelfTest.cleanGroup,
            name: "a clean Mac with ordinary developer settings",
            planted: 1, recognised: report.verdict == .clean ? 1 : 0
        )]

        let other = sandboxes.make()
        let clean = other.repository(history: [], workingTree: [])
            .flatMap { try? RepoScanner(directory: $0, indicators: indicators).run() }
        outcomes.append(Outcome(
            group: SelfTest.cleanGroup,
            name: "a clean repository with a lock file and a build config",
            planted: 1, recognised: clean?.verdict == .clean ? 1 : 0
        ))
        return outcomes
    }
}

// MARK: - Throwaway machine

/// Answers system commands from a table, so a sample can say what `ps` or `scutil` prints.
struct ScriptedRunner: CommandRunning {
    var answers: [String: CommandResult] = [:]

    func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        answers[([executable] + arguments).joined(separator: " ")] ?? .notRun
    }
}

struct SandboxFactory {
    let base: URL
    let indicators: IndicatorSet

    func make() -> Sandbox {
        Sandbox(base: base.appendingPathComponent(UUID().uuidString), indicators: indicators)
    }
}

/// An empty home folder and system root, with every protection reported as switched on.
final class Sandbox {
    let home: URL
    let root: URL
    let indicators: IndicatorSet
    private(set) var runner = ScriptedRunner()

    init(base: URL, indicators: IndicatorSet) {
        // Folder listings return real paths, so start from one (/var is a link on macOS).
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        var path = base.path
        if let real = realpath(base.path, nil) {
            path = String(cString: real)
            free(real)
        }
        home = URL(fileURLWithPath: path).appendingPathComponent("home")
        root = URL(fileURLWithPath: path).appendingPathComponent("root")
        self.indicators = indicators
        for folder in [home, root] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        answer("/usr/bin/fdesetup status", "FileVault is On.")
        answer("/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate", "Firewall is enabled. (State = 1)")
        answer("/usr/bin/csrutil status", "System Integrity Protection status: enabled.")
        answer("/usr/sbin/spctl --status", "assessments enabled")
        answer("/usr/bin/pgrep -x LuLu", "501")
        answer("/bin/ps -axo pid=,command=", "    1 /sbin/launchd\n")
    }

    var context: ScanContext {
        ScanContext(home: home, root: root, hostName: "self-test", indicators: indicators, runner: runner)
    }

    func answer(_ command: String, _ output: String, status: Int32 = 0) {
        runner.answers[command] = CommandResult(status: status, output: output)
    }

    func home(_ path: String, _ text: String) {
        write(home.appendingPathComponent(path), Data(text.utf8))
    }

    func system(_ path: String, _ text: String) {
        write(root.appendingPathComponent(path), Data(text.utf8))
    }

    func launchAgent(_ name: String, _ item: [String: Any]) {
        guard let data = try? PropertyListSerialization.data(fromPropertyList: item, format: .xml, options: 0) else { return }
        write(home.appendingPathComponent("Library/LaunchAgents/\(name).plist"), data)
    }

    private func write(_ url: URL, _ data: Data) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
    }

    // MARK: Sample repository

    /// A repository with clean files on `main`, the `history` samples committed on a
    /// second branch and the other samples left in the working tree.
    func repository(history: [RepositorySample], workingTree: [RepositorySample]) -> URL? {
        let folder = home.appendingPathComponent("sample-repository")
        func file(_ path: String, _ text: String) { write(folder.appendingPathComponent(path), Data(text.utf8)) }

        file("package.json", #"{"name": "sample", "version": "1.0.0", "scripts": {"test": "node test.js"}}"#)
        file("package-lock.json", #"{"lockfileVersion": 3, "packages": {"node_modules/ms": {"version": "2.1.3"}}}"#)
        file("babel.config.js", "module.exports = { presets: [] };\n")
        file("src/index.js", "export const answer = 42;\n")
        guard git(["init", "-q", "-b", "main"], in: folder), commit("first version", in: folder) else { return nil }

        if !history.isEmpty {
            guard git(["checkout", "-q", "-b", "old"], in: folder) else { return nil }
            for sample in history { file(sample.path, sample.content) }
            guard commit("older work", in: folder), git(["checkout", "-q", "main"], in: folder) else { return nil }
        }
        for sample in workingTree { file(sample.path, sample.content) }
        return folder
    }

    private func commit(_ message: String, in folder: URL) -> Bool {
        git(["add", "-A"], in: folder) && git(["commit", "-q", "-m", message], in: folder)
    }

    /// Runs git for building the sample only, without the user's or the system's settings.
    private func git(_ arguments: [String], in folder: URL) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Git.executable)
        process.arguments = [
            "-c", "user.name=stayclean", "-c", "user.email=selftest@example.invalid",
            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"
        ] + arguments
        process.currentDirectoryURL = folder
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
