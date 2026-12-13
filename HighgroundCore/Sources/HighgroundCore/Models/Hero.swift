import Foundation

/// A hero, loaded from OpenDota constants at runtime (never hard-coded),
/// so new heroes and balance patches arrive without an app update.
public struct Hero: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    /// Internal name, e.g. `npc_dota_hero_antimage`.
    public let name: String
    public let localizedName: String
    public let primaryAttribute: Attribute
    public let attackType: AttackType?
    public let roles: [String]
    /// Community short names, e.g. "am" for Anti-Mage. Useful for search.
    public let aliases: [String]
    /// Portrait path relative to `OpenDotaClient.assetBaseURL`.
    public let imagePath: String?
    /// Minimap icon path relative to `OpenDotaClient.assetBaseURL`.
    public let iconPath: String?
    public let stats: Stats

    public init(
        id: Int,
        name: String = "",
        localizedName: String,
        primaryAttribute: Attribute,
        attackType: AttackType? = nil,
        roles: [String] = [],
        aliases: [String] = [],
        imagePath: String? = nil,
        iconPath: String? = nil,
        stats: Stats = Stats()
    ) {
        self.id = id
        self.name = name
        self.localizedName = localizedName
        self.primaryAttribute = primaryAttribute
        self.attackType = attackType
        self.roles = roles
        self.aliases = aliases
        self.imagePath = imagePath
        self.iconPath = iconPath
        self.stats = stats
    }

    /// Primary attribute. Raw values match OpenDota's `primary_attr`.
    /// Case order is the display order: strength, agility, intelligence, universal.
    public enum Attribute: String, Sendable, Hashable, Codable, CaseIterable {
        case strength = "str"
        case agility = "agi"
        case intelligence = "int"
        case universal = "all"
    }

    public enum AttackType: String, Sendable, Hashable, Codable {
        case melee = "Melee"
        case ranged = "Ranged"
    }

    /// Base stats at level 1, as OpenDota reports them. Any value can be
    /// missing for a brand-new hero, so all are optional.
    public struct Stats: Sendable, Hashable, Codable {
        public var health: Double?
        public var healthRegen: Double?
        public var mana: Double?
        public var manaRegen: Double?
        public var armor: Double?
        public var magicResist: Double?
        public var attackDamageMin: Double?
        public var attackDamageMax: Double?
        public var strength: Double?
        public var agility: Double?
        public var intelligence: Double?
        public var strengthGain: Double?
        public var agilityGain: Double?
        public var intelligenceGain: Double?
        public var attackRange: Double?
        public var projectileSpeed: Double?
        public var attackRate: Double?
        public var baseAttackTime: Double?
        public var attackPoint: Double?
        public var moveSpeed: Double?
        public var turnRate: Double?
        public var dayVision: Double?
        public var nightVision: Double?
        public var legs: Int?

        public init(
            health: Double? = nil, healthRegen: Double? = nil,
            mana: Double? = nil, manaRegen: Double? = nil,
            armor: Double? = nil, magicResist: Double? = nil,
            attackDamageMin: Double? = nil, attackDamageMax: Double? = nil,
            strength: Double? = nil, agility: Double? = nil, intelligence: Double? = nil,
            strengthGain: Double? = nil, agilityGain: Double? = nil, intelligenceGain: Double? = nil,
            attackRange: Double? = nil, projectileSpeed: Double? = nil,
            attackRate: Double? = nil, baseAttackTime: Double? = nil, attackPoint: Double? = nil,
            moveSpeed: Double? = nil, turnRate: Double? = nil,
            dayVision: Double? = nil, nightVision: Double? = nil,
            legs: Int? = nil
        ) {
            self.health = health
            self.healthRegen = healthRegen
            self.mana = mana
            self.manaRegen = manaRegen
            self.armor = armor
            self.magicResist = magicResist
            self.attackDamageMin = attackDamageMin
            self.attackDamageMax = attackDamageMax
            self.strength = strength
            self.agility = agility
            self.intelligence = intelligence
            self.strengthGain = strengthGain
            self.agilityGain = agilityGain
            self.intelligenceGain = intelligenceGain
            self.attackRange = attackRange
            self.projectileSpeed = projectileSpeed
            self.attackRate = attackRate
            self.baseAttackTime = baseAttackTime
            self.attackPoint = attackPoint
            self.moveSpeed = moveSpeed
            self.turnRate = turnRate
            self.dayVision = dayVision
            self.nightVision = nightVision
            self.legs = legs
        }
    }
}

extension Hero {
    /// Groups heroes by primary attribute, each group sorted by name.
    /// Every attribute is present in the result, even when its group is empty.
    public static func groupedByAttribute(_ heroes: some Sequence<Hero>) -> [Attribute: [Hero]] {
        var groups = Dictionary(uniqueKeysWithValues: Attribute.allCases.map { ($0, [Hero]()) })
        for hero in heroes {
            groups[hero.primaryAttribute, default: []].append(hero)
        }
        for attribute in Attribute.allCases {
            groups[attribute]?.sort {
                $0.localizedName.localizedStandardCompare($1.localizedName) == .orderedAscending
            }
        }
        return groups
    }

    /// Full portrait URL.
    public var imageURL: URL? { imagePath.flatMap { OpenDotaClient.assetURL(for: $0) } }

    /// Full minimap icon URL.
    public var iconURL: URL? { iconPath.flatMap { OpenDotaClient.assetURL(for: $0) } }
}
