import Foundation

/// The known traces of one attack campaign. A campaign is plain data, so a new one
/// can be added in a JSON file without changing the scanner.
public struct Campaign: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    /// Year and month the campaign was first reported, for example "2025-11".
    public let firstSeen: String
    public let summary: String
    /// Where the indicators come from.
    public let references: [String]
    /// Fixed strings found inside payload files.
    public let strings: [String]
    /// File names that only the payload uses.
    public let fileNames: [String]
    /// Folders the payload creates, relative to the home folder.
    public let homePaths: [String]
    /// Regular expressions matched against running command lines.
    public let processPatterns: [String]
    /// Releases published by the attackers, each as `name@version`.
    public let packages: [String]

    public init(
        id: String,
        name: String,
        firstSeen: String,
        summary: String,
        references: [String] = [],
        strings: [String] = [],
        fileNames: [String] = [],
        homePaths: [String] = [],
        processPatterns: [String] = [],
        packages: [String] = []
    ) {
        self.id = id
        self.name = name
        self.firstSeen = firstSeen
        self.summary = summary
        self.references = references
        self.strings = strings
        self.fileNames = fileNames
        self.homePaths = homePaths
        self.processPatterns = processPatterns
        self.packages = packages
    }

    /// How many separate things the scanner looks for because of this campaign.
    public var indicatorCount: Int {
        strings.count + fileNames.count + homePaths.count + processPatterns.count + packages.count
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        firstSeen = try values.decodeIfPresent(String.self, forKey: .firstSeen) ?? ""
        summary = try values.decodeIfPresent(String.self, forKey: .summary) ?? ""
        references = try values.decodeIfPresent([String].self, forKey: .references) ?? []
        strings = try values.decodeIfPresent([String].self, forKey: .strings) ?? []
        fileNames = try values.decodeIfPresent([String].self, forKey: .fileNames) ?? []
        homePaths = try values.decodeIfPresent([String].self, forKey: .homePaths) ?? []
        processPatterns = try values.decodeIfPresent([String].self, forKey: .processPatterns) ?? []
        packages = try values.decodeIfPresent([String].self, forKey: .packages) ?? []
    }
}

public enum IndicatorError: Error, Equatable, CustomStringConvertible {
    case emptyIdentifier
    case duplicateIdentifier(String)
    case stringTooShort(campaign: String, value: String)
    case invalidFileName(campaign: String, value: String)
    case invalidHomePath(campaign: String, value: String)
    case invalidPattern(campaign: String, value: String)
    case invalidPackage(campaign: String, value: String)
    case unreadable(path: String, reason: String)

    public var description: String {
        switch self {
        case .emptyIdentifier:
            return "a campaign has no id"
        case .duplicateIdentifier(let id):
            return "campaign id '\(id)' is used twice"
        case .stringTooShort(let campaign, let value):
            return "\(campaign): string '\(value)' is shorter than \(IndicatorSet.minimumStringLength) characters and would match clean files"
        case .invalidFileName(let campaign, let value):
            return "\(campaign): file name '\(value)' must be a plain name without folders"
        case .invalidHomePath(let campaign, let value):
            return "\(campaign): home path '\(value)' must be relative and stay inside the home folder"
        case .invalidPattern(let campaign, let value):
            return "\(campaign): '\(value)' is not a valid regular expression"
        case .invalidPackage(let campaign, let value):
            return "\(campaign): package '\(value)' must be a name and an exact version, such as left-pad@1.3.0"
        case .unreadable(let path, let reason):
            return "\(path): \(reason)"
        }
    }
}

/// Every campaign the scanner looks for.
public struct IndicatorSet: Codable, Sendable, Equatable {
    public static let minimumStringLength = 6
    /// `name@1.2.3` or `@scope/name@1.2.3`, with nothing left open about the version.
    static let exactPackage = #"^(@[a-z0-9~._-]+/)?[a-z0-9~._-]+@\d+\.\d+\.\d+[0-9A-Za-z.+-]*$"#

    public private(set) var campaigns: [Campaign]

    public init(campaigns: [Campaign] = []) {
        self.campaigns = campaigns
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        campaigns = try values.decodeIfPresent([Campaign].self, forKey: .campaigns) ?? []
    }

    // MARK: Lookups used by the checks

    public var markers: [ContentScanner.Marker] {
        campaigns.flatMap { campaign in
            campaign.strings.map { ContentScanner.Marker(campaign: campaign.id, text: $0) }
        }
    }

    /// Payload file name → campaign id.
    public var fileNames: [String: String] {
        var result: [String: String] = [:]
        for campaign in campaigns {
            for name in campaign.fileNames where result[name] == nil {
                result[name] = campaign.id
            }
        }
        return result
    }

    public var homePaths: [(path: String, campaign: String)] {
        campaigns.flatMap { campaign in campaign.homePaths.map { ($0, campaign.id) } }
    }

    public var processPatterns: [(pattern: NSRegularExpression, campaign: String)] {
        campaigns.flatMap { campaign in
            campaign.processPatterns.compactMap { pattern in
                (try? NSRegularExpression(pattern: pattern)).map { ($0, campaign.id) }
            }
        }
    }

    /// Compromised release (`name@version`) → campaign id.
    public var packages: [String: String] {
        var result: [String: String] = [:]
        for campaign in campaigns {
            for package in campaign.packages where result[package] == nil {
                result[package] = campaign.id
            }
        }
        return result
    }

    public func campaign(_ id: String) -> Campaign? {
        campaigns.first { $0.id == id }
    }

    // MARK: Building

    /// Adds the campaigns of `other`. A campaign with an id that already exists replaces it,
    /// so a local file can correct a built-in entry.
    public func merging(_ other: IndicatorSet) -> IndicatorSet {
        var merged = campaigns
        for campaign in other.campaigns {
            if let index = merged.firstIndex(where: { $0.id == campaign.id }) {
                merged[index] = campaign
            } else {
                merged.append(campaign)
            }
        }
        return IndicatorSet(campaigns: merged)
    }

    public func validate() throws {
        var seen = Set<String>()
        for campaign in campaigns {
            guard !campaign.id.isEmpty else { throw IndicatorError.emptyIdentifier }
            guard seen.insert(campaign.id).inserted else {
                throw IndicatorError.duplicateIdentifier(campaign.id)
            }
            for value in campaign.strings where value.utf8.count < IndicatorSet.minimumStringLength {
                throw IndicatorError.stringTooShort(campaign: campaign.id, value: value)
            }
            for value in campaign.fileNames where value.isEmpty || value.contains("/") {
                throw IndicatorError.invalidFileName(campaign: campaign.id, value: value)
            }
            for value in campaign.homePaths {
                let parts = value.split(separator: "/", omittingEmptySubsequences: false)
                if value.isEmpty || value.hasPrefix("/") || value.hasPrefix("~") || parts.contains("..") {
                    throw IndicatorError.invalidHomePath(campaign: campaign.id, value: value)
                }
            }
            for value in campaign.processPatterns where (try? NSRegularExpression(pattern: value)) == nil {
                throw IndicatorError.invalidPattern(campaign: campaign.id, value: value)
            }
            for value in campaign.packages where !value.matches(IndicatorSet.exactPackage) {
                throw IndicatorError.invalidPackage(campaign: campaign.id, value: value)
            }
        }
    }

    // MARK: Loading

    public static func load(contentsOf url: URL) throws -> IndicatorSet {
        do {
            let data = try Data(contentsOf: url)
            let set = try JSONDecoder().decode(IndicatorSet.self, from: data)
            try set.validate()
            return set
        } catch let error as IndicatorError {
            throw IndicatorError.unreadable(path: url.path, reason: error.description)
        } catch {
            throw IndicatorError.unreadable(path: url.path, reason: error.localizedDescription)
        }
    }

    /// Folder for extra indicator files, relative to the home folder.
    public static let userDirectory = ".stayclean/indicators.d"

    /// Built-in campaigns plus every `*.json` file in `directory`, in name order.
    /// A file that cannot be read is reported and skipped; it never stops a scan.
    public static func standard(
        userDirectory directory: URL,
        extraFiles: [URL] = []
    ) -> (indicators: IndicatorSet, problems: [IndicatorError]) {
        var set = IndicatorSet.builtIn
        var problems: [IndicatorError] = []
        let found = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )) ?? []
        let files = found
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in files + extraFiles {
            do {
                set = set.merging(try load(contentsOf: file))
            } catch let error as IndicatorError {
                problems.append(error)
            } catch {
                problems.append(.unreadable(path: file.path, reason: error.localizedDescription))
            }
        }
        return (set, problems)
    }
}
