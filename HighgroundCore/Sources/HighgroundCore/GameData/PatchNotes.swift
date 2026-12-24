import Foundation

/// The change list of one patch or letter patch, as short English lines.
public struct PatchNotes: Sendable, Hashable, Codable {
    public let version: PatchVersion
    public let general: [String]
    /// Lines per item key; `misc` holds lines about no item in particular.
    public let items: [String: [String]]
    /// Per hero, by internal name without the prefix (`antimage`), then by
    /// section: an ability key, `talents` or `general`. `misc` holds lines
    /// about no hero in particular.
    public let heroes: [String: [String: [String]]]

    public init(
        version: PatchVersion,
        general: [String] = [],
        items: [String: [String]] = [:],
        heroes: [String: [String: [String]]] = [:]
    ) {
        self.version = version
        self.general = general
        self.items = items
        self.heroes = heroes
    }

    /// A hero's changes by section; `nil` if this patch didn't touch them.
    public func changes(for hero: Hero) -> [String: [String]]? {
        heroes[hero.name.replacingOccurrences(of: "npc_dota_hero_", with: "")]
    }

    public func changes(for item: Item) -> [String]? { items[item.key] }
}

/// A patch version with its letter: 7.9 < 7.10, and 7.42 < 7.42a < 7.42b.
public struct PatchVersion: Sendable, Hashable, Codable, Comparable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    /// "" for a main patch.
    public let letter: String
    /// As written by Valve, e.g. "7.42a" or "7.06d".
    public let description: String

    /// Reads "7.42a", or OpenDota's "7_42a".
    public init?(_ string: String) {
        let parts = string.split(omittingEmptySubsequences: false) { $0 == "." || $0 == "_" }
        guard parts.count == 2 else { return nil }
        let digits = parts[1].prefix { $0.isNumber }
        guard let major = Int(parts[0]), let minor = Int(digits) else { return nil }
        self.major = major
        self.minor = minor
        self.letter = String(parts[1].dropFirst(digits.count))
        self.description = "\(parts[0]).\(parts[1])"
    }

    public static func < (a: Self, b: Self) -> Bool {
        (a.major, a.minor, a.letter) < (b.major, b.minor, b.letter)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let version = Self(string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad patch version \(string)")
        }
        self = version
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
