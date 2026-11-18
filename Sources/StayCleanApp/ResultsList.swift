import AppKit
import StayCleanCore
import SwiftUI

/// Every check with its findings. Checks that need attention start open.
struct ResultsList: View {
    @EnvironmentObject private var model: ScanModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(model.sections, id: \.id) { section in
                    SectionCard(section: section)
                }
            }
            .padding(20)
        }
        .id(model.scanID)
    }
}

private struct SectionCard: View {
    let section: SectionResult
    @State private var isExpanded: Bool

    init(section: SectionResult) {
        self.section = section
        _isExpanded = State(initialValue: section.worst >= .warning)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(section.findings.enumerated()), id: \.offset) { _, finding in
                    FindingRow(finding: finding)
                }
            }
            .padding(.top, 10)
            .padding(.leading, 4)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: section.worst.symbol)
                    .foregroundStyle(section.worst.tint)
                Text(section.title)
                    .font(.headline)
                Spacer()
                Text(badge)
                    .font(.callout)
                    .foregroundStyle(section.worst >= .warning ? section.worst.tint : .secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy(duration: 0.2)) { isExpanded.toggle() } }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(section.worst >= .warning ? section.worst.tint.opacity(0.5) : .clear)
        }
    }

    private var badge: String {
        let bad = section.findings.filter { $0.severity == .bad }.count
        let warnings = section.findings.filter { $0.severity == .warning }.count
        let notes = section.findings.filter { $0.severity == .info }.count
        if bad > 0 { return "\(bad) found" }
        if warnings > 0 { return warnings == 1 ? "1 warning" : "\(warnings) warnings" }
        if notes > 0 { return notes == 1 ? "1 note" : "\(notes) notes" }
        return "Passed"
    }
}

private struct FindingRow: View {
    @EnvironmentObject private var model: ScanModel
    let finding: Finding

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: finding.severity.symbol)
                .foregroundStyle(finding.severity.tint)
                .font(.callout)
                .accessibilityLabel(finding.severity.spokenName)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.message)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if let path = finding.path {
                    Text(path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(path)
                }
            }
            Spacer(minLength: 0)
        }
        .contextMenu {
            if let file = model.fileURL(for: finding) {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([file])
                }
            }
            Button("Copy") {
                let text = [finding.message, finding.path].compactMap { $0 }.joined(separator: "\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
        }
    }
}
