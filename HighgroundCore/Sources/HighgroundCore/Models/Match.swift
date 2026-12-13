import Foundation

/// A single Dota 2 match from the player's point of view.
public struct Match: Sendable, Hashable, Codable, Identifiable {
    public let id: Int64
    public let heroID: Int
    public let didWin: Bool
    public let gameMode: GameMode
    public let startTime: Date
    /// Match length in seconds.
    public let duration: Int
    public let kills: Int
    public let deaths: Int
    public let assists: Int
    public let goldPerMinute: Int?
    public let xpPerMinute: Int?
    public let lastHits: Int?

    public init(
        id: Int64,
        heroID: Int,
        didWin: Bool,
        gameMode: GameMode,
        startTime: Date = .distantPast,
        duration: Int = 0,
        kills: Int = 0,
        deaths: Int = 0,
        assists: Int = 0,
        goldPerMinute: Int? = nil,
        xpPerMinute: Int? = nil,
        lastHits: Int? = nil
    ) {
        self.id = id
        self.heroID = heroID
        self.didWin = didWin
        self.gameMode = gameMode
        self.startTime = startTime
        self.duration = duration
        self.kills = kills
        self.deaths = deaths
        self.assists = assists
        self.goldPerMinute = goldPerMinute
        self.xpPerMinute = xpPerMinute
        self.lastHits = lastHits
    }
}

/// Ranked and Turbo are tracked separately (PLAN.md weeks 4–5).
public enum GameMode: String, Sendable, Hashable, Codable, CaseIterable {
    case ranked
    case turbo
    case other

    /// Maps OpenDota's `game_mode` and `lobby_type` ids.
    /// Turbo is game mode 23; ranked is lobby type 7.
    public init(openDotaGameMode gameMode: Int, lobbyType: Int) {
        if gameMode == 23 {
            self = .turbo
        } else if lobbyType == 7 {
            self = .ranked
        } else {
            self = .other
        }
    }
}
