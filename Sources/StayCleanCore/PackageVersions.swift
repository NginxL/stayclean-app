import Foundation

/// Reads package names and versions out of lock files and installed packages, as
/// `name@version`. Nothing is resolved or downloaded: the files are read as text.
enum PackageVersions {
    static let lockFileNames: Set<String> = [
        "package-lock.json", "npm-shrinkwrap.json", "yarn.lock", "pnpm-lock.yaml", "bun.lock"
    ]
    /// A lock file or manifest larger than this is not one.
    static let sizeLimit = 64 * 1024 * 1024

    private static let version = #"\d+\.\d+\.\d+[0-9A-Za-z.+-]*"#
    private static let name = #"(?:@[A-Za-z0-9~._-]+/)?[A-Za-z0-9~._-]+"#

    /// Every package version a lock file pins.
    static func locked(fileName: String, data: Data) -> Set<String> {
        switch fileName {
        case "package-lock.json", "npm-shrinkwrap.json":
            return npm(data)
        case "yarn.lock":
            return yarn(String(decoding: data, as: UTF8.self))
        case "pnpm-lock.yaml":
            // "/name@1.2.3:", "name@1.2.3(peer@2.0.0):" and the older "/name/1.2.3:".
            return captures(#"(?m)^\s+'?/?("# + name + ")[@/](" + version + #")(?:\([^\n]*\))?'?:\s*$"#,
                            in: String(decoding: data, as: UTF8.self))
        case "bun.lock":
            return captures("\"(" + name + ")@(" + version + ")\"", in: String(decoding: data, as: UTF8.self))
        default:
            return []
        }
    }

    /// The name and version of an installed package, from its `package.json`.
    static func installed(_ data: Data) -> String? {
        guard let package = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = package["name"] as? String,
              let version = package["version"] as? String else { return nil }
        return "\(name)@\(version)"
    }

    private static func npm(_ data: Data) -> Set<String> {
        guard let lock = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        var found = Set<String>()

        // Lock file versions 2 and 3: one entry per installed folder.
        for (path, value) in lock["packages"] as? [String: Any] ?? [:] {
            guard let entry = value as? [String: Any], let version = entry["version"] as? String else { continue }
            let folder = path.components(separatedBy: "node_modules/").last ?? ""
            let name = entry["name"] as? String ?? folder
            if !name.isEmpty { found.insert("\(name)@\(version)") }
        }

        // Version 1: packages nested inside the packages that need them.
        func walk(_ dependencies: [String: Any]) {
            for (name, value) in dependencies {
                guard let entry = value as? [String: Any] else { continue }
                if let version = entry["version"] as? String { found.insert("\(name)@\(version)") }
                if let nested = entry["dependencies"] as? [String: Any] { walk(nested) }
            }
        }
        walk(lock["dependencies"] as? [String: Any] ?? [:])
        return found
    }

    /// Both yarn formats: a line naming one or more requests, then the version they resolve to.
    private static func yarn(_ text: String) -> Set<String> {
        var found = Set<String>()
        var names: [String] = []
        for line in text.split(separator: "\n") {
            if !line.hasPrefix(" "), !line.hasPrefix("#"), line.hasSuffix(":") {
                names = line.dropLast().components(separatedBy: ", ").compactMap { request in
                    let request = request.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                    guard let at = request.dropFirst().firstIndex(of: "@") else { return nil }
                    return String(request[..<at])
                }
            } else if !names.isEmpty {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("version") else { continue }
                let version = trimmed.dropFirst("version".count)
                    .trimmingCharacters(in: CharacterSet(charactersIn: " :\"'"))
                for name in names { found.insert("\(name)@\(version)") }
                names = []
            }
        }
        return found
    }

    /// `name@version` for every match of a pattern whose two groups are the name and the version.
    private static func captures(_ pattern: String, in text: String) -> Set<String> {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        var found = Set<String>()
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let name = Range(match.range(at: 1), in: text),
                  let version = Range(match.range(at: 2), in: text) else { continue }
            found.insert("\(text[name])@\(text[version])")
        }
        return found
    }
}
