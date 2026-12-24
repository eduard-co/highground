import Foundation

/// An item, from the game data bundled with the app (never hard-coded in Swift).
/// Matches store raw item ids; names, costs and icons are looked up here at
/// display time through `GameData`.
public struct Item: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    /// Internal name, e.g. `black_king_bar`. Purchase logs use this.
    public let key: String
    /// Display name, e.g. "Black King Bar".
    public let name: String
    /// Gold cost. OpenDota gives 0 for neutral items and `nil` for a few others.
    public let cost: Int?
    public let quality: Quality?
    /// Item keys this item is built from; empty for basic items.
    public let components: [String]
    /// Only a retired item or two has one; see `abilities` for what an item does.
    public let description: String?
    /// What it does: actives, passives and uses, with their text.
    public let abilities: [Ability]
    public let attributes: [Attribute]
    /// Extra tooltip lines, separated by line breaks.
    public let notes: String?
    /// Seconds.
    public let cooldown: Double?
    public let manaCost: Double?
    public let healthCost: Double?
    public let charges: Int?
    /// Icon path relative to `OpenDotaClient.assetBaseURL`.
    public let imagePath: String?

    public init(
        id: Int,
        key: String,
        name: String,
        cost: Int? = nil,
        quality: Quality? = nil,
        components: [String] = [],
        description: String? = nil,
        abilities: [Ability] = [],
        attributes: [Attribute] = [],
        notes: String? = nil,
        cooldown: Double? = nil,
        manaCost: Double? = nil,
        healthCost: Double? = nil,
        charges: Int? = nil,
        imagePath: String? = nil
    ) {
        self.id = id
        self.key = key
        self.name = name
        self.cost = cost
        self.quality = quality
        self.components = components
        self.description = description
        self.abilities = abilities
        self.attributes = attributes
        self.notes = notes
        self.cooldown = cooldown
        self.manaCost = manaCost
        self.healthCost = healthCost
        self.charges = charges
        self.imagePath = imagePath
    }

    /// OpenDota's `qual`. Unknown values decode as `nil`.
    public enum Quality: String, Sendable, Hashable, Codable {
        case component, common, rare, epic, artifact, consumable
        case secretShop = "secret_shop"
    }

    /// One thing the item does, e.g. BKB's "Avatar".
    public struct Ability: Sendable, Hashable, Codable {
        /// "active", "passive", "use"…
        public let kind: String?
        public let name: String?
        public let description: String?

        public init(kind: String? = nil, name: String? = nil, description: String? = nil) {
            self.kind = kind
            self.name = name
            self.description = description
        }
    }

    /// One number from the item's tooltip.
    public struct Attribute: Sendable, Hashable, Codable {
        /// e.g. `bonus_strength`.
        public let key: String
        /// e.g. "+ {value} Strength"; `nil` for numbers the tooltip doesn't list.
        public let display: String?
        /// As text: some hold one number per level ("9 / 8 / 7").
        public let values: [String]

        public init(key: String, display: String? = nil, values: [String] = []) {
            self.key = key
            self.display = display
            self.values = values
        }
    }

    /// Recipes are listed as items of their own (`recipe_black_king_bar`).
    public var isRecipe: Bool { key.hasPrefix("recipe_") }

    /// Full icon URL.
    public var imageURL: URL? { imagePath.flatMap { OpenDotaClient.assetURL(for: $0) } }
}
