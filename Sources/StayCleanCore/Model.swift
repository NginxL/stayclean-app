import Foundation

/// How serious a single finding is. Only `warning` and `bad` change the verdict.
public enum Severity: String, Codable, Sendable, CaseIterable, Comparable {
    case ok
    case info
    case warning
    case bad

    private var rank: Int {
        switch self {
        case .ok: return 0
        case .info: return 1
        case .warning: return 2
        case .bad: return 3
        }
    }

    public static func < (lhs: Severity, rhs: Severity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// One line of a scan result.
public struct Finding: Codable, Sendable, Equatable {
    public let severity: Severity
    public let message: String
    /// File or folder the finding is about, when there is one.
    public let path: String?
    /// Identifier of the campaign whose indicator matched, when there is one.
    public let campaign: String?

    public init(_ severity: Severity, _ message: String, path: String? = nil, campaign: String? = nil) {
        self.severity = severity
        self.message = message
        self.path = path
        self.campaign = campaign
    }

    public static func ok(_ message: String) -> Finding { Finding(.ok, message) }
    public static func info(_ message: String, path: String? = nil) -> Finding {
        Finding(.info, message, path: path)
    }
    public static func warning(_ message: String, path: String? = nil) -> Finding {
        Finding(.warning, message, path: path)
    }
    public static func bad(_ message: String, path: String? = nil, campaign: String? = nil) -> Finding {
        Finding(.bad, message, path: path, campaign: campaign)
    }
}

/// The findings of one check, shown as one group.
public struct SectionResult: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let findings: [Finding]

    public init(id: String, title: String, findings: [Finding]) {
        self.id = id
        self.title = title
        self.findings = findings
    }

    public var worst: Severity {
        findings.map(\.severity).max() ?? .ok
    }
}

/// Overall result of a scan. The raw values match the RESULT line of the shell scanners.
public enum Verdict: String, Codable, Sendable {
    case clean
    case warnings
    case infected = "INFECTED"

    /// Process exit code used by the command-line tool.
    public var exitCode: Int32 {
        switch self {
        case .clean: return 0
        case .infected: return 1
        case .warnings: return 2
        }
    }
}

public struct ScanReport: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case machine
        case repository
    }

    public let kind: Kind
    /// Host name for a machine scan, folder path for a repository scan.
    public let target: String
    public let toolVersion: String
    public let startedAt: Date
    public let finishedAt: Date
    public let sections: [SectionResult]

    public init(
        kind: Kind,
        target: String,
        toolVersion: String,
        startedAt: Date,
        finishedAt: Date,
        sections: [SectionResult]
    ) {
        self.kind = kind
        self.target = target
        self.toolVersion = toolVersion
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.sections = sections
    }

    public var findings: [Finding] { sections.flatMap(\.findings) }
    public var badCount: Int { findings.filter { $0.severity == .bad }.count }
    public var warningCount: Int { findings.filter { $0.severity == .warning }.count }

    public var verdict: Verdict {
        if badCount > 0 { return .infected }
        if warningCount > 0 { return .warnings }
        return .clean
    }
}

public enum StayClean {
    public static let version = "0.2.0"
}
