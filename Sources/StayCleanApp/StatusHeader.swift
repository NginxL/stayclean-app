import StayCleanCore
import SwiftUI

extension Verdict {
    var tint: Color {
        switch self {
        case .clean: return .green
        case .warnings: return .orange
        case .infected: return .red
        }
    }
}

extension Severity {
    var tint: Color {
        switch self {
        case .ok: return .green
        case .info: return .secondary
        case .warning: return .orange
        case .bad: return .red
        }
    }

    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .bad: return "xmark.octagon.fill"
        }
    }

    /// Read out by VoiceOver in place of the symbol.
    var spokenName: String {
        switch self {
        case .ok: return "Passed"
        case .info: return "Note"
        case .warning: return "Warning"
        case .bad: return "Found"
        }
    }
}

/// The answer at a glance, and the two things the app can do.
struct StatusHeader: View {
    @EnvironmentObject private var model: ScanModel

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 56))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(headline)
                    .font(.title.weight(.semibold))
                if let folder = scannedFolder {
                    Text(folder)
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(folder)
                }
                Text(detail)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            if let progress = model.progress {
                Group {
                    if progress.total > 0 {
                        ProgressView(value: Double(progress.done), total: Double(progress.total))
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(maxWidth: 320)
                .frame(height: 28)
            } else {
                HStack(spacing: 12) {
                    Button("Scan This Mac") { model.scanMachine() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    Button("Scan a Repository…") { model.chooseRepository() }
                }
                .controlSize(.large)
                .frame(height: 28)
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
    }

    private var symbol: String {
        if model.isScanning { return "shield.lefthalf.filled" }
        return model.summary?.symbol ?? "shield"
    }

    private var tint: Color {
        if model.isScanning { return .accentColor }
        return model.report?.verdict.tint ?? .accentColor
    }

    private var headline: String {
        if model.isScanning { return "Scanning…" }
        return model.summary?.headline ?? "Is this Mac clean?"
    }

    /// The repository that was scanned, with the home folder shortened to "~".
    private var scannedFolder: String? {
        guard !model.isScanning, let report = model.report, report.kind == .repository else { return nil }
        return (report.target as NSString).abbreviatingWithTildeInPath
    }

    private var detail: String {
        if let progress = model.progress { return progress.title }
        if let summary = model.summary { return summary.detail }
        return "Check for supply-chain backdoors before you run npm, a build, or a repository someone sent you."
    }
}
