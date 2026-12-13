import Foundation

/// An immutable snapshot of the game data screens and calculations look
/// things up in: heroes, items, game modes, lobby types and patches.
///
/// The data is trimmed OpenDota constants JSON bundled in this package
/// (`Resources/GameData`), refreshed by hand each patch with
/// `scripts/update-game-data.sh`. It is loaded into memory once; nothing here
/// fetches. Unknown ids return `nil`, and callers show a placeholder such as
/// "Item #123". Images for heroes and items are bundled too (`GameAssets`).
public struct GameData: Sendable {
    public let manifest: Manifest
    public let heroes: [Int: Hero]
    public let items: [Int: Item]
    public let itemsByKey: [String: Item]
    public let gameModes: [Int: GameModeInfo]
    public let lobbyTypes: [Int: LobbyTypeInfo]
    /// Sorted by release date, oldest first.
    public let patches: [Patch]

    public init(
        manifest: Manifest,
        heroes: [Hero] = [],
        items: [Item],
        gameModes: [GameModeInfo],
        lobbyTypes: [LobbyTypeInfo],
        patches: [Patch]
    ) {
        self.manifest = manifest
        self.heroes = Dictionary(heroes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.items = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.itemsByKey = Dictionary(items.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        self.gameModes = Dictionary(gameModes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.lobbyTypes = Dictionary(lobbyTypes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.patches = patches.sorted { $0.releasedAt < $1.releasedAt }
    }

    /// Which patch and constants release the bundled files were taken from.
    public struct Manifest: Sendable, Hashable, Codable {
        public let patch: String
        public let patchID: Int
        public let constantsVersion: String
        public let updatedAt: Date
        /// Bumped by the update script when trimming or file layout changes.
        public let formatVersion: Int
        /// Images bundled with this data (missing in format 1).
        public let imageCount: Int?
        public let files: [String]
    }

    // MARK: Lookups

    public func hero(id: Int) -> Hero? { heroes[id] }

    /// The item in a match slot. OpenDota uses 0 for an empty slot.
    public func item(id: Int) -> Item? {
        id == 0 ? nil : items[id]
    }

    public func item(key: String) -> Item? { itemsByKey[key] }

    public func gameMode(id: Int) -> GameModeInfo? { gameModes[id] }

    public func lobbyType(id: Int) -> LobbyTypeInfo? { lobbyTypes[id] }

    public func patch(id: Int) -> Patch? { patches.first { $0.id == id } }

    /// The patch that was live at `date`, for matches without a patch field.
    public func patch(at date: Date) -> Patch? {
        patches.last { $0.releasedAt <= date }
    }
}

// MARK: - Lookup tables

public struct GameModeInfo: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    /// e.g. `game_mode_turbo`.
    public let key: String
    /// e.g. "Turbo", derived from the key.
    public let name: String
    public let isBalanced: Bool

    /// `name` overrides the name tidied from the key.
    public init(id: Int, key: String, name: String? = nil, isBalanced: Bool = true) {
        self.id = id
        self.key = key
        self.name = name ?? displayName(fromKey: key, prefix: "game_mode_")
        self.isBalanced = isBalanced
    }
}

public struct LobbyTypeInfo: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    /// e.g. `lobby_type_ranked`.
    public let key: String
    /// e.g. "Ranked", derived from the key.
    public let name: String
    public let isBalanced: Bool

    /// `name` overrides the name tidied from the key.
    public init(id: Int, key: String, name: String? = nil, isBalanced: Bool = true) {
        self.id = id
        self.key = key
        self.name = name ?? displayName(fromKey: key, prefix: "lobby_type_")
        self.isBalanced = isBalanced
    }
}

public struct Patch: Sendable, Hashable, Codable, Identifiable {
    /// OpenDota patch id, e.g. 61.
    public let id: Int
    /// e.g. "7.42". Letter patches (7.42a) aren't listed by OpenDota.
    public let name: String
    public let releasedAt: Date

    public init(id: Int, name: String, releasedAt: Date) {
        self.id = id
        self.name = name
        self.releasedAt = releasedAt
    }
}

/// Turns `game_mode_captains_mode` into "Captains Mode". OpenDota constants
/// have only keys; `gameModeNames.json` covers the few that don't tidy well.
func displayName(fromKey key: String, prefix: String) -> String {
    let base = key.hasPrefix(prefix) ? String(key.dropFirst(prefix.count)) : key
    return base
        .split(separator: "_")
        .map { $0.prefix(1).uppercased() + $0.dropFirst() }
        .joined(separator: " ")
}

// MARK: - Loading

public enum GameDataError: Error, Equatable {
    case missingFile(String)
}

extension GameData {
    /// The game data bundled with this package, decoded once on first use.
    public static let bundled: GameData = {
        do {
            return try GameData(bundle: .module, subdirectory: "GameData")
        } catch {
            // The files ship with the package and are covered by tests, so a
            // failure here is a packaging bug, not a runtime condition.
            fatalError("Bundled game data could not be loaded: \(error)")
        }
    }()

    /// Loads the files listed in `manifest.json` from a bundle folder.
    public init(bundle: Bundle, subdirectory: String) throws {
        func file(_ name: String) throws -> Data {
            let base = (name as NSString).deletingPathExtension
            guard let url = bundle.url(forResource: base, withExtension: "json", subdirectory: subdirectory) else {
                throw GameDataError.missingFile(name)
            }
            return try Data(contentsOf: url)
        }
        try self.init(
            manifest: file("manifest.json"),
            heroes: file("heroes.json"),
            items: file("items.json"),
            gameModes: file("game_mode.json"),
            lobbyTypes: file("lobby_type.json"),
            patches: file("patch.json"),
            names: file("gameModeNames.json")
        )
    }

    /// Decodes OpenDota constants JSON, full or trimmed by the update script.
    /// `names` is Highground's own key → display name table (`gameModeNames.json`).
    public init(
        manifest: Data,
        heroes: Data? = nil,
        items: Data,
        gameModes: Data,
        lobbyTypes: Data,
        patches: Data,
        names: Data? = nil
    ) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            if let date = Self.parseDate(string) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(string)"))
        }
        let names = try names.map { try JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        let heroes = try heroes.map { try decoder.decode([String: HeroDTO].self, from: $0).values.map(\.hero) } ?? []
        let items = try decoder.decode([String: ItemDTO].self, from: items)
            .compactMap { key, dto in dto.item(key: key) }
        let gameModes = try decoder.decode([String: ModeDTO].self, from: gameModes).values
            .map { GameModeInfo(id: $0.id, key: $0.name, name: names[$0.name], isBalanced: $0.balanced ?? true) }
        let lobbyTypes = try decoder.decode([String: ModeDTO].self, from: lobbyTypes).values
            .map { LobbyTypeInfo(id: $0.id, key: $0.name, name: names[$0.name], isBalanced: $0.balanced ?? true) }
        let patches = try decoder.decode([Patch.DTO].self, from: patches)
            .map { Patch(id: $0.id, name: $0.name, releasedAt: $0.date) }
        self.init(
            manifest: try decoder.decode(Manifest.self, from: manifest),
            heroes: heroes,
            items: items,
            gameModes: gameModes,
            lobbyTypes: lobbyTypes,
            patches: patches
        )
    }

    /// OpenDota dates come with and without fractional seconds.
    static func parseDate(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: .iso8601) { return date }
        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try? fractional.parse(string)
    }
}

// MARK: - Wire format (dotaconstants)

struct ItemDTO: Decodable {
    let id: Int?
    let dname: String?
    let cost: Int?
    let qual: String?
    let img: String?
    let components: [String]?

    func item(key: String) -> Item? {
        guard let id else { return nil }
        return Item(
            id: id,
            key: key,
            name: dname ?? displayName(fromKey: key, prefix: "item_"),
            cost: cost ?? 0,
            quality: qual.flatMap(Item.Quality.init(rawValue:)),
            components: components ?? [],
            imagePath: img
        )
    }
}

struct ModeDTO: Decodable {
    let id: Int
    let name: String
    let balanced: Bool?
}

extension Patch {
    struct DTO: Decodable {
        let id: Int
        let name: String
        let date: Date
    }
}
