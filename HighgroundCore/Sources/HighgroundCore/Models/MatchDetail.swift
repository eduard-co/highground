import Foundation

/// A full match from `GET /matches/{id}`: both teams and every player.
/// Holds raw ids (hero, items, game mode, patch). Names are looked up through
/// `GameData` and the hero catalog when shown.
public struct MatchDetail: Sendable, Hashable, Codable, Identifiable {
    public let id: Int64
    /// `nil` while OpenDota doesn't know the result yet.
    public let radiantWin: Bool?
    public let radiantScore: Int
    public let direScore: Int
    /// Match length in seconds.
    public let duration: Int
    public let startTime: Date
    public let gameModeID: Int
    public let lobbyTypeID: Int
    public let patchID: Int?
    public let regionID: Int?
    /// Whether OpenDota has parsed the replay. Unparsed matches have only the
    /// basic scoreboard; parsing adds timelines, purchase and skill logs.
    public let isParsed: Bool
    /// Ten players, Radiant first, each team in slot order.
    public let players: [MatchPlayer]

    public init(
        id: Int64,
        radiantWin: Bool?,
        radiantScore: Int = 0,
        direScore: Int = 0,
        duration: Int = 0,
        startTime: Date = .distantPast,
        gameModeID: Int = 0,
        lobbyTypeID: Int = 0,
        patchID: Int? = nil,
        regionID: Int? = nil,
        isParsed: Bool = false,
        players: [MatchPlayer] = []
    ) {
        self.id = id
        self.radiantWin = radiantWin
        self.radiantScore = radiantScore
        self.direScore = direScore
        self.duration = duration
        self.startTime = startTime
        self.gameModeID = gameModeID
        self.lobbyTypeID = lobbyTypeID
        self.patchID = patchID
        self.regionID = regionID
        self.isParsed = isParsed
        self.players = players.sorted { $0.slot < $1.slot }
    }

    public enum Team: String, Sendable, Hashable, Codable, CaseIterable {
        case radiant, dire
    }

    public var gameMode: GameMode { GameMode(openDotaGameMode: gameModeID, lobbyType: lobbyTypeID) }

    public var winner: Team? { radiantWin.map { $0 ? .radiant : .dire } }

    public func players(on team: Team) -> [MatchPlayer] {
        players.filter { $0.team == team }
    }

    public func score(of team: Team) -> Int {
        team == .radiant ? radiantScore : direScore
    }

    /// Sum of the team's net worth, when every player has one.
    public func netWorth(of team: Team) -> Int? {
        let values = players(on: team).map(\.netWorth)
        guard !values.isEmpty, !values.contains(nil) else { return nil }
        return values.compactMap { $0 }.reduce(0, +)
    }

    /// The given account's player, if they played and didn't hide their profile.
    public func player(accountID: Int64?) -> MatchPlayer? {
        guard let accountID else { return nil }
        return players.first { $0.accountID == accountID }
    }

    /// Whether the given team won; `nil` if the result is unknown.
    public func didWin(_ team: Team) -> Bool? {
        winner.map { $0 == team }
    }
}

/// One player in a `MatchDetail`.
public struct MatchPlayer: Sendable, Hashable, Codable, Identifiable {
    /// OpenDota `player_slot`: 0–4 Radiant, 128–132 Dire.
    public let slot: Int
    /// `nil` for players who hide their match data.
    public let accountID: Int64?
    public let personaName: String?
    public let rankTier: Int?
    public let heroID: Int
    public let level: Int?
    public let kills: Int
    public let deaths: Int
    public let assists: Int
    public let lastHits: Int?
    public let denies: Int?
    public let netWorth: Int?
    public let goldPerMinute: Int?
    public let xpPerMinute: Int?
    public let heroDamage: Int?
    public let towerDamage: Int?
    public let heroHealing: Int?
    /// Six inventory slots in order; 0 is an empty slot.
    public let items: [Int]
    /// Three backpack slots in order; 0 is an empty slot.
    public let backpack: [Int]
    /// Neutral item slot; 0 if empty.
    public let neutralItem: Int
    /// Neutral enchantment slot (`item_neutral2`); 0 if empty.
    public let neutralEnchantment: Int
    public let hasScepter: Bool
    public let hasShard: Bool
    /// OpenDota `leaver_status`: 0 stayed; anything else left or disconnected.
    public let leaverStatus: Int?
    public let partySize: Int?
    /// Parsed matches only. A lane (1–4), not a position.
    public let laneRole: Int?
    public let isRoaming: Bool?

    public var id: Int { slot }

    public init(
        slot: Int,
        accountID: Int64? = nil,
        personaName: String? = nil,
        rankTier: Int? = nil,
        heroID: Int,
        level: Int? = nil,
        kills: Int = 0,
        deaths: Int = 0,
        assists: Int = 0,
        lastHits: Int? = nil,
        denies: Int? = nil,
        netWorth: Int? = nil,
        goldPerMinute: Int? = nil,
        xpPerMinute: Int? = nil,
        heroDamage: Int? = nil,
        towerDamage: Int? = nil,
        heroHealing: Int? = nil,
        items: [Int] = [],
        backpack: [Int] = [],
        neutralItem: Int = 0,
        neutralEnchantment: Int = 0,
        hasScepter: Bool = false,
        hasShard: Bool = false,
        leaverStatus: Int? = nil,
        partySize: Int? = nil,
        laneRole: Int? = nil,
        isRoaming: Bool? = nil
    ) {
        self.slot = slot
        self.accountID = accountID
        self.personaName = personaName
        self.rankTier = rankTier
        self.heroID = heroID
        self.level = level
        self.kills = kills
        self.deaths = deaths
        self.assists = assists
        self.lastHits = lastHits
        self.denies = denies
        self.netWorth = netWorth
        self.goldPerMinute = goldPerMinute
        self.xpPerMinute = xpPerMinute
        self.heroDamage = heroDamage
        self.towerDamage = towerDamage
        self.heroHealing = heroHealing
        self.items = items
        self.backpack = backpack
        self.neutralItem = neutralItem
        self.neutralEnchantment = neutralEnchantment
        self.hasScepter = hasScepter
        self.hasShard = hasShard
        self.leaverStatus = leaverStatus
        self.partySize = partySize
        self.laneRole = laneRole
        self.isRoaming = isRoaming
    }

    public var team: MatchDetail.Team { slot < 128 ? .radiant : .dire }

    /// Hidden profiles have no account id.
    public var isAnonymous: Bool { accountID == nil }
}
