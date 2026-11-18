import Foundation

/// Turns a report into text for the terminal, Markdown for a file, or JSON for other tools.
public struct ReportFormatter: Sendable {
    public enum Format: String, Sendable, CaseIterable {
        case text
        case markdown
        case json
    }

    /// Hide `ok` and `info` lines and section titles; show only what needs attention.
    public var quiet = false
    /// Use ANSI colours. Only for a real terminal.
    public var color = false

    public init(quiet: Bool = false, color: Bool = false) {
        self.quiet = quiet
        self.color = color
    }

    public func string(_ report: ScanReport, as format: Format) -> String {
        switch format {
        case .text: return text(report)
        case .markdown: return markdown(report)
        case .json: return json(report)
        }
    }

    // MARK: Text

    static func label(_ severity: Severity) -> String {
        switch severity {
        case .ok: return "ok"
        case .info: return "info"
        case .warning: return "WARN"
        case .bad: return "BAD"
        }
    }

    static func line(_ finding: Finding) -> String {
        let label = ReportFormatter.label(finding.severity).padding(toLength: 6, withPad: " ", startingAt: 0)
        guard let path = finding.path else { return label + finding.message }
        return "\(label)\(finding.message): \(path)"
    }

    /// The last line of every scan, the same wording the shell scanners print.
    public static func resultLine(_ report: ScanReport) -> String {
        "RESULT \(report.verdict.rawValue)  (\(report.badCount) bad, \(report.warningCount) warnings)"
    }

    public func text(_ report: ScanReport) -> String {
        var lines: [String] = []
        for section in report.sections {
            let shown = section.findings.filter { !quiet || $0.severity >= .warning }
            if !quiet { lines.append(paint("== \(section.title)", "1")) }
            for finding in shown {
                lines.append(paint(ReportFormatter.line(finding), colorCode(finding.severity), prefixOnly: true))
            }
        }
        lines.append("")
        lines.append(paint(ReportFormatter.resultLine(report), colorCode(report.verdict)))
        if report.verdict == .infected {
            lines.append(report.kind == .machine
                ? "Stop: don't run npm, node or builds on this machine until it is cleaned."
                : "Stop: do not install, build or open this repository.")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func colorCode(_ severity: Severity) -> String? {
        switch severity {
        case .ok: return "32"
        case .info: return "2"
        case .warning: return "1;33"
        case .bad: return "1;31"
        }
    }

    private func colorCode(_ verdict: Verdict) -> String? {
        switch verdict {
        case .clean: return "1;32"
        case .warnings: return "1;33"
        case .infected: return "1;31"
        }
    }

    /// Colours the whole line, or only its severity label so paths stay easy to read.
    private func paint(_ line: String, _ code: String?, prefixOnly: Bool = false) -> String {
        guard color, let code else { return line }
        if prefixOnly, let space = line.firstIndex(of: " ") {
            return "\u{1B}[\(code)m\(line[..<space])\u{1B}[0m\(line[space...])"
        }
        return "\u{1B}[\(code)m\(line)\u{1B}[0m"
    }

    // MARK: Markdown

    public func markdown(_ report: ScanReport) -> String {
        let subject = report.kind == .machine ? "this Mac" : "repository"
        var lines = [
            "# stayclean report: \(report.target)",
            "",
            "**Result: \(report.verdict.rawValue)** (\(report.badCount) bad, \(report.warningCount) warnings). "
                + "Scan of \(subject) on \(ReportFormatter.timestamp(report.finishedAt)), stayclean \(report.toolVersion).",
            ""
        ]
        for section in report.sections {
            lines.append("## \(section.title)")
            lines.append("")
            lines.append("```")
            lines.append(contentsOf: section.findings.map(ReportFormatter.line))
            lines.append("```")
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    static func timestamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// File name for a saved report, for example `stayclean-2026-11-18-0900.md`.
    public static func fileName(for report: ScanReport, timeZone: TimeZone = .current) -> String {
        let stamp = timestamp(report.finishedAt, timeZone: timeZone)
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: ":", with: "")
        return "stayclean-\(stamp).md"
    }

    // MARK: JSON

    private struct Envelope: Encodable {
        let verdict: Verdict
        let bad: Int
        let warnings: Int
        let report: ScanReport
    }

    public func json(_ report: ScanReport) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let envelope = Envelope(
            verdict: report.verdict, bad: report.badCount, warnings: report.warningCount, report: report
        )
        guard let data = try? encoder.encode(envelope) else { return "{}\n" }
        return String(decoding: data, as: UTF8.self) + "\n"
    }
}
