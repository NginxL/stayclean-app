import StayCleanCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var model: ScanModel
    @State private var isDropTarget = false
    @State private var showsCampaigns = false

    var body: some View {
        VStack(spacing: 0) {
            StatusHeader()
            Divider()
            if model.sections.isEmpty && !model.isScanning {
                WelcomeView()
            } else {
                ResultsList()
            }
            Divider()
            footer
        }
        .frame(minWidth: 560, minHeight: 520)
        .overlay {
            if isDropTarget { dropHint }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget, perform: scanDropped)
        .task {
            if LaunchArguments.has("--scan") {
                model.scanMachine()
            } else if let folder = LaunchArguments.value("--repo") {
                model.scanRepository(URL(fileURLWithPath: (folder as NSString).expandingTildeInPath))
            } else if LaunchArguments.has("--selftest") {
                model.testDetection()
            }
        }
        #if DEBUG
        .onChange(of: model.report) { _, report in
            guard report != nil, let path = Snapshot.path else { return }
            Task {
                try? await Task.sleep(for: .seconds(1))
                Snapshot.saveAndQuit(to: path)
            }
        }
        .onChange(of: model.selfTest) { _, result in
            guard result != nil, let path = Snapshot.path else { return }
            Task {
                try? await Task.sleep(for: .seconds(1))
                Snapshot.saveAndQuit(to: path)
            }
        }
        #endif
        .toolbar {
            ToolbarItemGroup {
                Button {
                    showsCampaigns.toggle()
                } label: {
                    Label("Campaigns", systemImage: "list.bullet.rectangle")
                }
                .help("Show the attack campaigns StayClean looks for")
                .popover(isPresented: $showsCampaigns, arrowEdge: .bottom) {
                    CampaignsView(campaigns: model.indicators.campaigns)
                }

                Button {
                    model.testDetection()
                } label: {
                    Label("Test Detection", systemImage: "checkmark.shield")
                }
                .help("Plant a harmless sample of everything StayClean looks for and check each one is found")

                Button {
                    model.saveReport()
                } label: {
                    Label("Save Report", systemImage: "square.and.arrow.down")
                }
                .help("Save this result as a Markdown file")
                .disabled(model.report == nil)
            }
        }
        .sheet(isPresented: $model.showsSelfTest) {
            SelfTestView(report: model.selfTest) { model.showsSelfTest = false }
        }
        .alert(
            "StayClean",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock")
            Text("Read-only. StayClean never runs, changes or uploads what it scans.")
            Spacer()
            if !model.indicatorProblems.isEmpty {
                Label("\(model.indicatorProblems.count) indicator file skipped", systemImage: "exclamationmark.triangle")
                    .help(model.indicatorProblems.joined(separator: "\n"))
            }
            Text("\(model.indicators.campaigns.count) campaigns")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var dropHint: some View {
        RoundedRectangle(cornerRadius: 14)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                Label("Drop a repository folder to scan it", systemImage: "folder.badge.questionmark")
                    .font(.title2.weight(.semibold))
            }
            .padding(16)
    }

    private func scanDropped(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first, !model.isScanning else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in model.scanRepository(url) }
        }
        return true
    }
}

/// Shown before the first scan: what a scan covers, in plain words.
private struct WelcomeView: View {
    private let points: [(symbol: String, title: String, text: String)] = [
        ("shippingbox", "Installed JavaScript",
         "The npm command, global packages, the npx cache, editor extensions and Electron apps."),
        ("arrow.triangle.2.circlepath", "What starts by itself",
         "Launch agents, cron jobs, shell and Python startup files, running processes and hidden staging folders."),
        ("gearshape.2", "Settings that redirect installs",
         "npm, pip and git settings, the hosts file, proxies and trusted certificates, SSH access and AI agent helpers."),
        ("folder", "A repository, before you open it",
         "Every branch, tag and stash, plus everything that would run on install. Drop a folder here.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(points, id: \.title) { point in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: point.symbol)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.title).font(.headline)
                        Text(point.text).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(32)
        .frame(maxWidth: 520, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
    }
}
