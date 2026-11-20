import Foundation

/// Something suspicious found inside a file's bytes.
public enum ContentHit: Equatable, Hashable, Sendable {
    /// A fixed string that belongs to a known campaign.
    case marker(campaign: String, text: String)
    /// Code pushed off-screen by a long run of spaces on one line.
    case padding
    /// A long run of invisible Unicode characters, used to hide code or instructions.
    case invisibleText
    /// Bidirectional control characters, which can make code read differently than it runs.
    case bidiControl
    /// Text that is decoded and run in one step, such as `eval` of a base64 string.
    case decodeAndRun
    /// Many machine-scrambled names (`_0x3fa2…`), the output of a JavaScript obfuscator.
    case obfuscatedNames
}

/// Looks for known markers and hiding tricks in file contents. It never runs,
/// parses or imports the content; it only reads bytes.
public struct ContentScanner: Sendable {
    public struct Checks: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let markers = Checks(rawValue: 1 << 0)
        public static let padding = Checks(rawValue: 1 << 1)
        public static let unicode = Checks(rawValue: 1 << 2)
        public static let obfuscation = Checks(rawValue: 1 << 3)
        public static let all: Checks = [.markers, .padding, .unicode, .obfuscation]
    }

    public struct Marker: Equatable, Sendable {
        public let campaign: String
        public let text: String

        public init(campaign: String, text: String) {
            self.campaign = campaign
            self.text = text
        }
    }

    /// Spaces in a row, followed by more code, that count as the padding trick.
    public static let paddingThreshold = 300
    /// Invisible characters in a row that count as hidden text. Emoji flag sequences
    /// use up to seven, so the threshold stays well above that.
    public static let invisibleRunThreshold = 16

    /// Scrambled names in one file that count as obfuscated code. Hand-written code has none.
    public static let obfuscatedNameThreshold = 50

    /// Calls that turn encoded text straight into running code. Ordinary code decodes
    /// data or runs code, but has no reason to do both in one expression.
    static let decodeAndRunCalls: [String] = {
        let runners = ["eval(", "Function("]
        let decoders = ["atob(", "Buffer.from(", "String.fromCharCode(", "unescape(", "decodeURIComponent("]
        return runners.flatMap { run in decoders.map { run + $0 } }
    }()

    public let markers: [Marker]
    /// Finds the markers first, then the decode-and-run calls.
    private let matcher: ByteMatcher

    public init(markers: [Marker]) {
        self.markers = markers
        matcher = ByteMatcher(strings: markers.map(\.text) + ContentScanner.decodeAndRunCalls)
    }

    public func scan(_ data: Data, checks: Checks = .all) -> Set<ContentHit> {
        data.withUnsafeBytes { scan($0, checks: checks) }
    }

    public func scan(_ bytes: UnsafeRawBufferPointer, checks: Checks = .all) -> Set<ContentHit> {
        var hits = Set<ContentHit>()
        let wantMarkers = checks.contains(.markers) && !markers.isEmpty
        let wantPadding = checks.contains(.padding)
        let wantUnicode = checks.contains(.unicode)
        let wantObfuscation = checks.contains(.obfuscation)

        var state = ByteMatcher.start
        var spaces = 0
        var invisibleRun = 0
        var continuation = 0
        // Progress through "_0x" plus hex digits: 1 "_", 2 "_0", 3 "_0x", then one per digit.
        var nameProgress = 0
        var scrambledNames = 0
        let count = bytes.count
        var index = 0

        while index < count {
            let byte = bytes[index]

            if wantMarkers || wantObfuscation, let ended = matcher.advance(&state, byte) {
                for pattern in ended {
                    if pattern >= markers.count {
                        if wantObfuscation { hits.insert(.decodeAndRun) }
                    } else if wantMarkers {
                        hits.insert(.marker(campaign: markers[pattern].campaign, text: markers[pattern].text))
                    }
                }
            }

            if wantObfuscation {
                if nameProgress >= 3, ContentScanner.isHexDigit(byte) {
                    nameProgress += 1
                    if nameProgress == 7 {
                        scrambledNames += 1
                        if scrambledNames == ContentScanner.obfuscatedNameThreshold {
                            hits.insert(.obfuscatedNames)
                        }
                    }
                } else if nameProgress == 2, byte == 0x78 {
                    nameProgress = 3
                } else if nameProgress == 1, byte == 0x30 {
                    nameProgress = 2
                } else {
                    nameProgress = byte == 0x5F ? 1 : 0
                }
            }

            if wantPadding {
                if byte == 0x20 {
                    spaces += 1
                } else {
                    let endsLine = byte == 0x0A || byte == 0x0D || byte == 0x09
                    if spaces >= ContentScanner.paddingThreshold && !endsLine {
                        hits.insert(.padding)
                    }
                    spaces = 0
                }
            }

            if wantUnicode {
                if continuation > 0 {
                    // Rest of an invisible character already counted.
                    continuation -= 1
                } else if byte == 0xF3, index + 3 < count, bytes[index + 1] == 0xA0,
                          (0x80...0x87).contains(bytes[index + 2]) {
                    // U+E0000...U+E01EF: tag characters and variation selectors, all invisible.
                    invisibleRun += 1
                    continuation = 3
                    if invisibleRun >= ContentScanner.invisibleRunThreshold {
                        hits.insert(.invisibleText)
                    }
                } else {
                    invisibleRun = 0
                    // U+202A...U+202E and U+2066...U+2069: bidirectional controls.
                    if byte == 0xE2, index + 2 < count {
                        let second = bytes[index + 1]
                        let third = bytes[index + 2]
                        if (second == 0x80 && (0xAA...0xAE).contains(third))
                            || (second == 0x81 && (0xA6...0xA9).contains(third)) {
                            hits.insert(.bidiControl)
                        }
                    }
                }
            }
            index += 1
        }
        return hits
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        (0x30...0x39).contains(byte) || (0x61...0x66).contains(byte) || (0x41...0x46).contains(byte)
    }
}
