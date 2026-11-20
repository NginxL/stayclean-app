import AppKit
import StayCleanCore
import SwiftUI

/// State of the one window: what is being scanned and what was found.
@MainActor
final class ScanModel: ObservableObject {
    struct Progress: Equatable {
        var title: String
        var done: Int
        var total: Int
    }

    /// Set while a scan is running.
    @Published private(set) var progress: Progress?
    /// Sections of the scan in progress, or of the finished report.
    @Published private(set) var sections: [SectionResult] = []
    @Published private(set) var report: ScanReport?
    /// Changes with every scan, so the list starts fresh.
    @Published private(set) var scanID = UUID()
    @Published var errorMessage: String?
    /// True while the detection test is shown; its result arrives a moment later.
    @Published var showsSelfTest = false
    @Published private(set) var selfTest: SelfTest.Report?

    let indicators: IndicatorSet
    let indicatorProblems: [String]

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let loaded = IndicatorSet.standard(userDirectory: home.appendingPathComponent(IndicatorSet.userDirectory))
        indicators = loaded.indicators
        indicatorProblems = loaded.problems.map(\.description)
    }

    var isScanning: Bool { progress != nil }

    var summary: ScanSummary? { report.map(ScanSummary.init) }

    // MARK: Scans

    func scanMachine() {
        guard !isScanning else { return }
        let scanner = MachineScanner(context: .live(indicators: indicators))
        begin(title: "Starting…", total: scanner.checks.count)
        Task.detached(priority: .userInitiated) { [weak self] in
            let report = scanner.run(
                started: { check in
                    Task { @MainActor in self?.progress?.title = check.title }
                },
                finished: { section in
                    Task { @MainActor in
                        self?.sections.append(section)
                        self?.progress?.done += 1
                    }
                }
            )
            await self?.finish(report)
        }
    }

    func scanRepository(_ folder: URL) {
        guard !isScanning else { return }
        let scanner = RepoScanner(directory: folder, indicators: indicators)
        begin(title: "Reading \(folder.lastPathComponent)…", total: 0)
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let report = try scanner.run()
                await self?.finish(report)
            } catch {
                await self?.fail("\(folder.lastPathComponent) is not a git repository. Choose the folder that contains its .git folder.")
            }
        }
    }

    func chooseRepository() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan"
        panel.message = "Choose a git repository to scan before you install, build or open it."
        if panel.runModal() == .OK, let folder = panel.url {
            scanRepository(folder)
        }
    }

    private func begin(title: String, total: Int) {
        scanID = UUID()
        report = nil
        sections = []
        progress = Progress(title: title, done: 0, total: total)
    }

    private func finish(_ report: ScanReport) {
        self.report = report
        sections = report.sections
        progress = nil
    }

    private func fail(_ message: String) {
        progress = nil
        errorMessage = message
    }

    // MARK: Detection test

    /// Plants a harmless sample of everything the scanner looks for and checks each is found.
    func testDetection() {
        selfTest = nil
        showsSelfTest = true
        let test = SelfTest(indicators: indicators)
        Task.detached(priority: .userInitiated) { [weak self] in
            let report = test.run()
            await self?.finish(report)
        }
    }

    private func finish(_ report: SelfTest.Report) {
        selfTest = report
    }

    // MARK: Report

    func saveReport() {
        guard let report else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = ReportFormatter.fileName(for: report)
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            try Data(ReportFormatter().markdown(report).utf8).write(to: file)
        } catch {
            errorMessage = "The report could not be saved: \(error.localizedDescription)"
        }
    }

    /// The file a finding points at, when it is a file on disk rather than a git object.
    func fileURL(for finding: Finding) -> URL? {
        guard let path = finding.path, let report else { return nil }
        let url = path.hasPrefix("/")
            ? URL(fileURLWithPath: path)
            : URL(fileURLWithPath: report.target).appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
