import StayCleanCore
import SwiftUI

/// Result of the detection test: every sample that was planted and whether the
/// scanner recognised it.
struct SelfTestView: View {
    /// Nil while the test is running.
    let report: SelfTest.Report?
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let report {
                List {
                    ForEach(report.groups, id: \.self) { group in
                        Section(group) {
                            ForEach(report.outcomes.filter { $0.group == group }, id: \.name) { outcome in
                                row(outcome)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            } else {
                ProgressView("Planting samples and scanning them…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text("Samples are harmless text in a temporary folder, deleted when the test ends.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: close)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 560, height: 620)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 34))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(20)
    }

    private func row(_ outcome: SelfTest.Outcome) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: outcome.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .foregroundStyle(outcome.passed ? Color.green : Color.red)
            Text(outcome.name)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if outcome.planted > 1 {
                Text("\(outcome.recognised) of \(outcome.planted)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(outcome.name), \(outcome.passed ? "recognised" : "missed")")
    }

    private var symbol: String {
        guard let report else { return "shield.lefthalf.filled" }
        return report.passed ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
    }

    private var tint: Color {
        guard let report else { return .secondary }
        return report.passed ? .green : .red
    }

    private var title: String {
        guard let report else { return "Testing detection…" }
        return report.passed
            ? "All \(report.planted) samples recognised"
            : "\(report.planted - report.recognised) of \(report.planted) samples were missed"
    }

    private var subtitle: String {
        guard let report else { return "This takes a few seconds." }
        return report.passed
            ? "Every method found its sample, and the clean samples raised no alarm."
            : "The lines marked in red are not detected by this copy of StayClean."
    }
}
