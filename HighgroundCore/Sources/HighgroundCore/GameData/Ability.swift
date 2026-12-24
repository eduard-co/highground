import Foundation

/// An ability or talent as it is in one patch. Talents are abilities too
/// (keys starting with `special_bonus_`). Anything OpenDota doesn't give is
/// `nil` or empty, never filled in.
public struct Ability: Sendable, Hashable, Codable, Identifiable {
    /// Internal name, e.g. `antimage_mana_break`.
    public let key: String
    /// Display name, e.g. "Mana Break". Some retired talents still have an
    /// unfilled `{s:…}` in theirs, as in the source.
    public let name: String?
    public let description: String?
    /// e.g. `["Point Target", "AOE"]`, `["Passive"]`.
    public let behavior: [String]
    /// "Magical", "Physical" or "Pure".
    public let damageType: String?
    /// Whether it works through Black King Bar; `nil` if not stated.
    public let piercesBKB: Bool?
    /// "Yes", "No" or "Strong Dispels Only".
    public let dispellable: String?
    /// Seconds, one value per level, or a single value for every level.
    public let cooldown: [Double]
    public let manaCost: [Double]
    public let damage: [Double]
    public let attributes: [Attribute]
    public let isInnate: Bool

    public var id: String { key }
    public var isTalent: Bool { key.hasPrefix("special_bonus_") }

    public init(
        key: String,
        name: String? = nil,
        description: String? = nil,
        behavior: [String] = [],
        damageType: String? = nil,
        piercesBKB: Bool? = nil,
        dispellable: String? = nil,
        cooldown: [Double] = [],
        manaCost: [Double] = [],
        damage: [Double] = [],
        attributes: [Attribute] = [],
        isInnate: Bool = false
    ) {
        self.key = key
        self.name = name
        self.description = description
        self.behavior = behavior
        self.damageType = damageType
        self.piercesBKB = piercesBKB
        self.dispellable = dispellable
        self.cooldown = cooldown
        self.manaCost = manaCost
        self.damage = damage
        self.attributes = attributes
        self.isInnate = isInnate
    }

    /// One number from the ability's tooltip.
    public struct Attribute: Sendable, Hashable, Codable {
        /// e.g. `mana_per_hit`.
        public let key: String
        /// e.g. "MANA BURNED PER HIT:".
        public let header: String?
        /// One per level, or a single one for every level. Kept as text: some
        /// carry a unit ("5%").
        public let values: [String]
        /// The header was made up from the key; the game's tooltip doesn't show it.
        public let isGenerated: Bool

        public init(key: String, header: String? = nil, values: [String] = [], isGenerated: Bool = false) {
            self.key = key
            self.header = header
            self.values = values
            self.isGenerated = isGenerated
        }
    }
}

/// What a hero can learn in one patch: abilities, talents and Aghanim's upgrades.
public struct HeroKit: Sendable, Hashable, Codable {
    public let heroID: Int
    /// Ability keys in slot order, including hidden and placeholder slots
    /// (`generic_hidden`). Look them up with `GameData.ability(key:)`.
    public let abilityKeys: [String]
    public let talents: [Talent]
    /// `nil` when the hero has no Scepter upgrade.
    public let scepter: AghanimUpgrade?
    /// `nil` when the hero has no Shard upgrade.
    public let shard: AghanimUpgrade?

    public init(
        heroID: Int,
        abilityKeys: [String] = [],
        talents: [Talent] = [],
        scepter: AghanimUpgrade? = nil,
        shard: AghanimUpgrade? = nil
    ) {
        self.heroID = heroID
        self.abilityKeys = abilityKeys
        self.talents = talents
        self.scepter = scepter
        self.shard = shard
    }

    public func talents(tier: Int) -> [Talent] { talents.filter { $0.tier == tier } }

    public struct Talent: Sendable, Hashable, Codable {
        public let key: String
        public let name: String?
        /// Hero level it unlocks at: 10, 15, 20 or 25. `nil` for the few
        /// entries OpenDota lists as talents that aren't on the talent tree
        /// (Rubick's hidden slots, Ringmaster's souvenirs).
        public let tier: Int?

        public init(key: String, name: String? = nil, tier: Int? = nil) {
            self.key = key
            self.name = name
            self.tier = tier
        }
    }

    public struct AghanimUpgrade: Sendable, Hashable, Codable {
        public let description: String?
        /// Display name of the ability it upgrades or adds, e.g. "Blink".
        public let abilityName: String?
        /// It adds a new ability rather than upgrading one.
        public let isNewAbility: Bool

        public init(description: String? = nil, abilityName: String? = nil, isNewAbility: Bool = false) {
            self.description = description
            self.abilityName = abilityName
            self.isNewAbility = isNewAbility
        }
    }
}
