import Foundation

/// The one-glance answer shown at the top of the app: a headline, one sentence of
/// advice and a symbol. Kept here, away from the views, so the wording is tested.
public struct ScanSummary: Equatable, Sendable {
    public let headline: String
    public let detail: String
    /// SF Symbol name.
    public let symbol: String

    public init(report: ScanReport) {
        let warnings = report.warningCount
        let notes = report.findings.filter { $0.severity == .info }.count
        let passed = report.sections.filter { $0.worst <= .info }.count

        switch (report.kind, report.verdict) {
        case (.machine, .clean):
            headline = "This Mac looks clean"
            detail = "\(passed) of \(report.sections.count) checks passed. No known backdoor is installed or running."
            symbol = "checkmark.shield.fill"
        case (.machine, .warnings):
            headline = ScanSummary.count(warnings, "thing") + " to look at"
            detail = "No backdoor found. The items below are settings or startup entries worth a look."
            symbol = "exclamationmark.shield.fill"
        case (.machine, .infected):
            headline = "Backdoor found"
            detail = "Stop using npm, node and builds on this Mac until it is cleaned. Nothing was changed."
            symbol = "xmark.shield.fill"
        case (.repository, .clean):
            headline = "No payload found"
            detail = notes == 0
                ? "Nothing in this repository runs code on install or open."
                : ScanSummary.count(notes, "item") + " can run code on install or open. Read them before you install."
            symbol = "checkmark.shield.fill"
        case (.repository, .warnings):
            headline = ScanSummary.count(warnings, "thing") + " to look at first"
            detail = "No known payload, but read the warnings before you install, build or open this repository."
            symbol = "exclamationmark.shield.fill"
        case (.repository, .infected):
            headline = "Payload found"
            detail = "Do not install, build or open this repository."
            symbol = "xmark.shield.fill"
        }
    }

    static func count(_ number: Int, _ noun: String) -> String {
        "\(number) \(noun)\(number == 1 ? "" : "s")"
    }
}
