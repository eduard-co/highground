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
    /// Gold cost; 0 for neutral items and some consumables.
    public let cost: Int
    public let quality: Quality?
    /// Item keys this item is built from; empty for basic items.
    public let components: [String]
    /// Icon path relative to `OpenDotaClient.assetBaseURL`.
    public let imagePath: String?

    public init(
        id: Int,
        key: String,
        name: String,
        cost: Int = 0,
        quality: Quality? = nil,
        components: [String] = [],
        imagePath: String? = nil
    ) {
        self.id = id
        self.key = key
        self.name = name
        self.cost = cost
        self.quality = quality
        self.components = components
        self.imagePath = imagePath
    }

    /// OpenDota's `qual`. Unknown values decode as `nil`.
    public enum Quality: String, Sendable, Hashable, Codable {
        case component, common, rare, epic, artifact, consumable
        case secretShop = "secret_shop"
    }

    /// Recipes are listed as items of their own (`recipe_black_king_bar`).
    public var isRecipe: Bool { key.hasPrefix("recipe_") }

    /// Full icon URL.
    public var imageURL: URL? { imagePath.flatMap { OpenDotaClient.assetURL(for: $0) } }
}
