import Foundation

/// The game data of one patch, immutable: heroes, items, abilities, hero kits
/// and patch notes, plus the game modes, lobby types and patch list every
/// patch shares.
///
/// The data is trimmed OpenDota constants JSON bundled in this package
/// (`Resources/GameData`), one folder per patch, added by hand each patch with
/// `scripts/update-game-data.sh`. Nothing here fetches. Use `GameData.current`
/// for the newest patch and `GameData.snapshot(for:)` for a match's own patch
/// (`GameDataLibrary`). Unknown ids return `nil`, and callers show a
/// placeholder such as "Item #123". Images for heroes and items are bundled
/// too, shared by all patches (`GameAssets`).
public struct GameData: Sendable {
    public let manifest: Manifest
    public let heroes: [Int: Hero]
    public let items: [Int: Item]
    public let itemsByKey: [String: Item]
    /// By key, talents included.
    public let abilities: [String: Ability]
    /// Matches list skill builds as ability ids.
    public let abilityKeysByID: [Int: String]
    /// By hero id.
    public let heroKits: [Int: HeroKit]
    /// The main patch's notes and its letters' so far, oldest first.
    public let patchNotes: [PatchNotes]
    public let gameModes: [Int: GameModeInfo]
    public let lobbyTypes: [Int: LobbyTypeInfo]
    /// Sorted by release date, oldest first.
    public let patches: [Patch]

    public init(
        manifest: Manifest,
        heroes: [Hero] = [],
        items: [Item],
        abilities: [Ability] = [],
        abilityKeysByID: [Int: String] = [:],
        heroKits: [HeroKit] = [],
        patchNotes: [PatchNotes] = [],
        gameModes: [GameModeInfo],
        lobbyTypes: [LobbyTypeInfo],
        patches: [Patch]
    ) {
        self.manifest = manifest
        self.heroes = Dictionary(heroes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.items = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.itemsByKey = Dictionary(items.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        self.abilities = Dictionary(abilities.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        self.abilityKeysByID = abilityKeysByID
        self.heroKits = Dictionary(heroKits.map { ($0.heroID, $0) }, uniquingKeysWith: { first, _ in first })
        self.patchNotes = patchNotes.sorted { $0.version < $1.version }
        self.gameModes = Dictionary(gameModes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.lobbyTypes = Dictionary(lobbyTypes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.patches = patches.sorted { $0.releasedAt < $1.releasedAt }
    }

    /// Which patch and constants release the bundled files were taken from.
    public struct Manifest: Sendable, Hashable, Codable {
        /// With the letter, e.g. "7.42a".
        public let version: PatchVersion
        /// The main patch, e.g. "7.42".
        public let patch: String
        public let patchID: Int
        public let constantsVersion: String
        public let updatedAt: Date
        /// Bumped by the update script when trimming or file layout changes.
        public let formatVersion: Int
        /// How many of this patch's images are bundled.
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

    public func ability(key: String) -> Ability? { abilities[key] }

    public func ability(id: Int) -> Ability? { abilityKeysByID[id].flatMap { abilities[$0] } }

    public func heroKit(heroID: Int) -> HeroKit? { heroKits[heroID] }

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
    /// `patches.json` lists nothing.
    case noPatches
}

extension GameData {
    /// Reads one patch's folder, plus the files all patches share.
    init(shared: GameDataFiles, patch: GameDataFiles) throws {
        try self.init(
            manifest: patch.data("manifest.json"),
            heroes: patch.data("heroes.json"),
            items: patch.data("items.json"),
            abilities: patch.data("abilities.json"),
            abilityIDs: patch.data("ability_ids.json"),
            heroAbilities: patch.data("hero_abilities.json"),
            aghanims: patch.data("aghs_desc.json"),
            patchNotes: patch.data("patchnotes.json"),
            gameModes: shared.data("game_mode.json"),
            lobbyTypes: shared.data("lobby_type.json"),
            patches: shared.data("patch.json"),
            names: shared.data("gameModeNames.json")
        )
    }

    /// Decodes OpenDota constants JSON, full or trimmed by the update script.
    /// `names` is Highground's own key → display name table (`gameModeNames.json`).
    public init(
        manifest: Data,
        heroes: Data? = nil,
        items: Data,
        abilities: Data? = nil,
        abilityIDs: Data? = nil,
        heroAbilities: Data? = nil,
        aghanims: Data? = nil,
        patchNotes: Data? = nil,
        gameModes: Data,
        lobbyTypes: Data,
        patches: Data,
        names: Data? = nil
    ) throws {
        let decoder = Self.decoder()
        let names = try names.map { try decoder.decode([String: String].self, from: $0) } ?? [:]
        let heroes = try heroes.map { try decoder.decode([String: HeroDTO].self, from: $0).values.map(\.hero) } ?? []
        let items = try decoder.decode([String: ItemDTO].self, from: items)
            .compactMap { key, dto in dto.item(key: key) }
        let abilities = try abilities.map { try decoder.decode([String: AbilityDTO].self, from: $0) }?
            .map { key, dto in dto.ability(key: key) } ?? []
        let abilityIDs = try abilityIDs.map { try decoder.decode([String: String].self, from: $0) } ?? [:]
        let kits = try heroAbilities.map { try decoder.decode([String: HeroAbilitiesDTO].self, from: $0) } ?? [:]
        let aghanims = try aghanims.map { try decoder.decode([AghanimDTO].self, from: $0) } ?? []
        let notes = try patchNotes.map { try decoder.decode([String: PatchNotesDTO].self, from: $0) } ?? [:]
        let gameModes = try decoder.decode([String: ModeDTO].self, from: gameModes).values
            .map { GameModeInfo(id: $0.id, key: $0.name, name: names[$0.name], isBalanced: $0.balanced ?? true) }
        let lobbyTypes = try decoder.decode([String: ModeDTO].self, from: lobbyTypes).values
            .map { LobbyTypeInfo(id: $0.id, key: $0.name, name: names[$0.name], isBalanced: $0.balanced ?? true) }
        self.init(
            manifest: try decoder.decode(Manifest.self, from: manifest),
            heroes: heroes,
            items: items,
            abilities: abilities,
            abilityKeysByID: Self.abilityKeysByID(abilityIDs),
            heroKits: Self.heroKits(kits, aghanims: aghanims, heroes: heroes, abilities: abilities),
            patchNotes: notes.compactMap { key, dto in
                PatchVersion(key).map { PatchNotes(version: $0, general: dto.general, items: dto.items, heroes: dto.heroes) }
            },
            gameModes: gameModes,
            lobbyTypes: lobbyTypes,
            patches: try Self.decodePatches(patches, with: decoder)
        )
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            if let date = Self.parseDate(string) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(string)"))
        }
        return decoder
    }

    static func decodePatches(_ data: Data, with decoder: JSONDecoder) throws -> [Patch] {
        try decoder.decode([Patch.DTO].self, from: data)
            .map { Patch(id: $0.id, name: $0.name, releasedAt: $0.date) }
    }

    /// `{"5003": "antimage_mana_break"}`. One entry lists two ids ("3060,1617").
    private static func abilityKeysByID(_ names: [String: String]) -> [Int: String] {
        var keys: [Int: String] = [:]
        for (ids, name) in names {
            for id in ids.split(separator: ",").compactMap({ Int($0) }) { keys[id] = name }
        }
        return keys
    }

    private static func heroKits(
        _ kits: [String: HeroAbilitiesDTO], aghanims: [AghanimDTO], heroes: [Hero], abilities: [Ability]
    ) -> [HeroKit] {
        let abilityNames = Dictionary(abilities.map { ($0.key, $0.name) }, uniquingKeysWith: { first, _ in first })
        let aghanims = Dictionary(aghanims.map { ($0.hero_id, $0) }, uniquingKeysWith: { first, _ in first })
        return heroes.compactMap { hero in
            guard let kit = kits[hero.name] else { return nil }
            return HeroKit(
                heroID: hero.id,
                abilityKeys: kit.abilities,
                talents: kit.talents.map { HeroKit.Talent(key: $0.name, name: abilityNames[$0.name] ?? nil, tier: $0.tier) },
                scepter: aghanims[hero.id]?.scepter,
                shard: aghanims[hero.id]?.shard
            )
        }
    }

    /// OpenDota dates come with and without fractional seconds.
    static func parseDate(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: .iso8601) { return date }
        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try? fractional.parse(string)
    }
}
