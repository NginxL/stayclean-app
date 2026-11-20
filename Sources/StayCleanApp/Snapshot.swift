#if DEBUG
import AppKit
import StayCleanCore

/// Development aid: `StayClean --scan --snapshot=out.png` saves a picture of the
/// window once the scan is done and quits. Used for the screenshots in the README.
/// Compiled into debug builds only.
@MainActor
enum Snapshot {
    static var path: String? { LaunchArguments.value("--snapshot") }

    /// Saves every visible window: the first to `path`, the others with a number added.
    static func saveAndQuit(to path: String) {
        // An open sheet makes the app refuse a polite request to quit.
        defer { exit(0) }
        let file = URL(fileURLWithPath: path)
        for (index, window) in NSApp.windows.filter(\.isVisible).enumerated() {
            // The frame view around the content draws the title bar and the window background.
            guard let view = window.contentView?.superview ?? window.contentView,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let name = index == 0
                ? file
                : file.deletingPathExtension().appendingPathExtension("\(index + 1).png")
            try? bitmap.representation(using: .png, properties: [:])?.write(to: name)
        }
    }
}
#endif
