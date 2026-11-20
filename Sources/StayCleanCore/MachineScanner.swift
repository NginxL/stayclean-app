import Foundation

/// Runs every machine check in order and collects the report.
public struct MachineScanner: Sendable {
    public static let standardChecks: [Check] = [
        NodeInstallsCheck(),
        PackageCachesCheck(),
        PythonStartupCheck(),
        ElectronAppsCheck(),
        StagingFoldersCheck(),
        ProcessesCheck(),
        StartupItemsCheck(),
        RemoteAccessCheck(),
        NetworkTrustCheck(),
        DeveloperSettingsCheck(),
        AgentSettingsCheck(),
        ProtectionCheck()
    ]

    public let context: ScanContext
    public let checks: [Check]

    public init(context: ScanContext, checks: [Check] = MachineScanner.standardChecks) {
        self.context = context
        self.checks = checks
    }

    /// - Parameters:
    ///   - started: called before each check runs.
    ///   - finished: called with each section as soon as its check is done.
    public func run(
        started: ((Check) -> Void)? = nil,
        finished: ((SectionResult) -> Void)? = nil
    ) -> ScanReport {
        let start = Date()
        var sections: [SectionResult] = []
        for check in checks {
            started?(check)
            let section = SectionResult(id: check.id, title: check.title, findings: check.run(context))
            sections.append(section)
            finished?(section)
        }
        return ScanReport(
            kind: .machine,
            target: context.hostName,
            toolVersion: StayClean.version,
            startedAt: start,
            finishedAt: Date(),
            sections: sections
        )
    }
}
