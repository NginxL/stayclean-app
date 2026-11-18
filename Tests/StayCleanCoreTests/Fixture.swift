import XCTest
@testable import StayCleanCore

/// Answers system commands from a table instead of running them.
struct FakeRunner: CommandRunning {
    var answers: [String: CommandResult] = [:]

    func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        answers[([executable] + arguments).joined(separator: " ")] ?? .notRun
    }
}

/// A throwaway machine: an empty home folder and system root under the temporary folder.
final class Fixture {
    let base: URL
    let home: URL
    let root: URL
    var runner = FakeRunner()
    var indicators = IndicatorSet.builtIn

    init() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("stayclean-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Folder listings return the real path, so start from it (/var is a link on macOS).
        guard let real = realpath(folder.path, nil) else { throw CocoaError(.fileNoSuchFile) }
        defer { free(real) }
        base = URL(fileURLWithPath: String(cString: real))
        home = base.appendingPathComponent("home")
        root = base.appendingPathComponent("root")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    var context: ScanContext {
        ScanContext(home: home, root: root, hostName: "test-mac", indicators: indicators, runner: runner)
    }

    /// Writes a file under the home folder, creating its folders.
    @discardableResult
    func home(_ path: String, _ content: String = "") throws -> URL {
        try write(home.appendingPathComponent(path), Data(content.utf8))
    }

    /// Writes a file under the fake system root, creating its folders.
    @discardableResult
    func system(_ path: String, _ content: String = "") throws -> URL {
        try write(root.appendingPathComponent(path), Data(content.utf8))
    }

    @discardableResult
    func homePlist(_ path: String, _ value: [String: Any]) throws -> URL {
        let data = try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
        return try write(home.appendingPathComponent(path), data)
    }

    @discardableResult
    func systemPlist(_ path: String, _ value: [String: Any]) throws -> URL {
        let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
        return try write(root.appendingPathComponent(path), data)
    }

    func homeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(at: home.appendingPathComponent(path), withIntermediateDirectories: true)
    }

    func answer(_ command: String, _ output: String, status: Int32 = 0) {
        runner.answers[command] = CommandResult(status: status, output: output)
    }

    private func write(_ url: URL, _ data: Data) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }
}

/// Test payloads, assembled at run time so the test sources stay clean themselves.
enum Payload {
    static let marker = "C2605" + "21A"
    static let padded = "module.exports = {};" + String(repeating: " ", count: 400) + "run()\n"
    static let clean = "module.exports = { presets: [] };\n"
}

extension Array where Element == Finding {
    func severities() -> [Severity] { map(\.severity) }
    func count(_ severity: Severity) -> Int { filter { $0.severity == severity }.count }
    func messages(_ severity: Severity) -> [String] { filter { $0.severity == severity }.map(\.message) }
}
