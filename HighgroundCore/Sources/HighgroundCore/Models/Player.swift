import Foundation

/// A Dota 2 player, identified by their OpenDota (Steam32) account ID.
public struct Player: Sendable, Hashable, Codable, Identifiable {
    public let id: Int64
    public var personaName: String?
    public var avatarURL: URL?
    /// OpenDota rank tier: tens digit is the medal (1 Herald … 8 Immortal),
    /// ones digit is the star count.
    public var rankTier: Int?
    /// Position on the Immortal leaderboard, if any.
    public var leaderboardRank: Int?

    public init(
        id: Int64,
        personaName: String? = nil,
        avatarURL: URL? = nil,
        rankTier: Int? = nil,
        leaderboardRank: Int? = nil
    ) {
        self.id = id
        self.personaName = personaName
        self.avatarURL = avatarURL
        self.rankTier = rankTier
        self.leaderboardRank = leaderboardRank
    }
}
