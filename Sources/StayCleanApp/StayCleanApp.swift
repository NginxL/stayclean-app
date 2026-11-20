import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when the binary is started directly instead of from its app bundle.
        NSApp.setActivationPolicy(.regular)
    }

    /// StayClean is one window; closing it ends the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Start with a fresh window every time instead of whatever was open at the last quit.
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        false
    }
}

@main
struct StayCleanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = ScanModel()

    var body: some Scene {
        // A window group always opens its window at launch. "New Window" is replaced
        // below, so there is still only ever one.
        WindowGroup("StayClean") {
            ContentView()
                .environmentObject(model)
        }
        .defaultSize(width: 720, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Scan This Mac") { model.scanMachine() }
                    .keyboardShortcut("r")
                    .disabled(model.isScanning)
                Button("Scan Repository…") { model.chooseRepository() }
                    .keyboardShortcut("o")
                    .disabled(model.isScanning)
                Button("Test Detection") { model.testDetection() }
                    .keyboardShortcut("t")
                Divider()
                Button("Save Report…") { model.saveReport() }
                    .keyboardShortcut("s")
                    .disabled(model.report == nil)
            }
        }
    }
}
