import Foundation

/// Reads a repository through `git` without letting the repository run anything:
/// hooks, the file-system monitor and system-wide settings are switched off for
/// every call, and only commands that read are used.
struct Git: Sendable {
    static let executable = "/usr/bin/git"
    static let safety = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "core.pager=cat"]

    let directory: URL

    private func process(_ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Git.executable)
        process.arguments = Git.safety + arguments
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        environment["GIT_ATTR_NOSYSTEM"] = "1"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        process.environment = environment
        process.standardError = FileHandle.nullDevice
        return process
    }

    /// Runs a command and returns everything it printed.
    func run(_ arguments: String...) -> (status: Int32, output: Data) {
        run(arguments)
    }

    private func run(_ arguments: [String]) -> (status: Int32, output: Data) {
        let process = process(arguments)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return (CommandResult.notRunStatus, Data()) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }

    /// Trimmed output of a command, or nil when it fails.
    func text(_ arguments: String...) -> String? {
        let result = run(arguments)
        guard result.status == 0 else { return nil }
        return String(decoding: result.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Streams the contents of many objects through one `git cat-file --batch`.
    /// `body` is called once per object that exists, in the order given.
    func contents(of objects: [String], body: (_ object: String, _ data: Data) -> Void) {
        guard !objects.isEmpty else { return }
        let process = process(["cat-file", "--batch"])
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        do { try process.run() } catch { return }

        // Feed the object names from another thread; git answers while it reads.
        let request = Data((objects.joined(separator: "\n") + "\n").utf8)
        DispatchQueue.global().async {
            try? input.fileHandleForWriting.write(contentsOf: request)
            try? input.fileHandleForWriting.close()
        }

        let reader = PipeReader(output.fileHandleForReading)
        while let header = reader.line() {
            let fields = header.split(separator: " ")
            guard fields.count == 3, let size = Int(fields[2]) else { continue }
            guard let data = reader.bytes(size) else { break }
            _ = reader.bytes(1)
            body(String(fields[0]), data)
        }
        process.waitUntilExit()
    }
}

/// Reads lines and fixed-size blocks from a pipe without loading it whole.
final class PipeReader {
    private let handle: FileHandle
    private var buffer = Data()
    private var ended = false

    init(_ handle: FileHandle) {
        self.handle = handle
    }

    private func fill() -> Bool {
        guard !ended else { return false }
        guard let chunk = try? handle.read(upToCount: 1 << 16), !chunk.isEmpty else {
            ended = true
            return false
        }
        buffer.append(chunk)
        return true
    }

    func line() -> String? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                let text = String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self)
                buffer = Data(buffer[buffer.index(after: newline)...])
                return text
            }
            if !fill() { return nil }
        }
    }

    func bytes(_ count: Int) -> Data? {
        while buffer.count < count {
            if !fill() { return nil }
        }
        let block = Data(buffer.prefix(count))
        buffer = Data(buffer.dropFirst(count))
        return block
    }
}
