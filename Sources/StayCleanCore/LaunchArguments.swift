import Foundation

/// Options given when the app is started from a script or a shortcut, for example
/// `open -a StayClean --args --scan` or `--repo=/path/to/folder`.
///
/// Values are written as `--name=value`. A separate value that is a path would make
/// macOS treat the launch as "open this file", and the window would not appear.
public enum LaunchArguments {
    public static func has(_ flag: String, in arguments: [String] = CommandLine.arguments) -> Bool {
        arguments.dropFirst().contains(flag)
    }

    public static func value(_ name: String, in arguments: [String] = CommandLine.arguments) -> String? {
        let prefix = name + "="
        guard let argument = arguments.dropFirst().first(where: { $0.hasPrefix(prefix) }) else { return nil }
        let value = String(argument.dropFirst(prefix.count))
        return value.isEmpty ? nil : value
    }
}
