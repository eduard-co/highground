/// A single Dota 2 match from the player's point of view.
/// Placeholder: fields are filled in during the data phase (PLAN.md weeks 2–3).
public struct Match: Sendable, Hashable, Codable, Identifiable {
    public let id: Int64
    public let heroID: Int
    public let didWin: Bool
    public let gameMode: GameMode

    public init(id: Int64, heroID: Int, didWin: Bool, gameMode: GameMode) {
        self.id = id
        self.heroID = heroID
        self.didWin = didWin
        self.gameMode = gameMode
    }
}

/// Ranked and Turbo are tracked separately (PLAN.md weeks 4–5).
public enum GameMode: String, Sendable, Hashable, Codable, CaseIterable {
    case ranked
    case turbo
    case other
}
