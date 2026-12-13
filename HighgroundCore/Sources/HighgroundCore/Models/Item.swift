/// An item, loaded from OpenDota constants at runtime (never hard-coded).
public struct Item: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}
