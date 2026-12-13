/// A hero, loaded from OpenDota constants at runtime (never hard-coded).
public struct Hero: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let localizedName: String
    public let primaryAttribute: Attribute

    public init(id: Int, localizedName: String, primaryAttribute: Attribute) {
        self.id = id
        self.localizedName = localizedName
        self.primaryAttribute = primaryAttribute
    }

    public enum Attribute: String, Sendable, Hashable, Codable, CaseIterable {
        case strength = "str"
        case agility = "agi"
        case intelligence = "int"
        case universal = "all"
    }
}
