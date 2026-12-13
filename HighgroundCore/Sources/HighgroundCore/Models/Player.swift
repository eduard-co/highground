/// A Dota 2 player, identified by their OpenDota (Steam32) account ID.
public struct Player: Sendable, Hashable, Codable, Identifiable {
    public let id: Int64
    public var personaName: String?

    public init(id: Int64, personaName: String? = nil) {
        self.id = id
        self.personaName = personaName
    }
}
