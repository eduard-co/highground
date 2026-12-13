import Foundation

// Value types for the match store (docs/match-database-design.md §2). The app
// mirrors each one in a SwiftData model of the same name plus "Record"; an
// Android port would mirror them in Room. They link by `matchID` and
// `accountID`, never by reference, because the synced store can't have
// required relationships (docs/caching-plan.md §7).

/// One OpenDota match as downloaded: a few indexed fields plus the whole raw
/// `GET /matches/{id}` JSON, so later screens and changed formulas can work on
/// old matches without fetching them again.
public struct StoredMatch: Sendable, Hashable, Codable, Identifiable {
    public var matchID: Int64
    public var startTime: Date
    /// Seconds.
    public var duration: Int
    /// OpenDota patch id: the match's own `patch`, else the patch live at
    /// `startTime`. Old matches show game data from this patch (design §10).
    public var patchID: Int?
    public var gameModeID: Int
    public var lobbyTypeID: Int
    public var radiantWin: Bool?
    public var radiantScore: Int?
    public var direScore: Int?
    /// Lobby rank, when OpenDota has it (from the player's match list).
    public var averageRank: Int?
    public var isParsed: Bool
    /// When this copy was downloaded.
    public var fetchedAt: Date
    /// When the app last asked OpenDota to parse the match.
    public var parseRequestedAt: Date?
    /// The OpenDota response body, uncompressed. The app compresses it on disk.
    public var rawJSON: Data

    public var id: Int64 { matchID }

    public init(
        matchID: Int64,
        startTime: Date,
        duration: Int,
        patchID: Int?,
        gameModeID: Int,
        lobbyTypeID: Int,
        radiantWin: Bool?,
        radiantScore: Int?,
        direScore: Int?,
        averageRank: Int? = nil,
        isParsed: Bool,
        fetchedAt: Date,
        parseRequestedAt: Date? = nil,
        rawJSON: Data
    ) {
        self.matchID = matchID
        self.startTime = startTime
        self.duration = duration
        self.patchID = patchID
        self.gameModeID = gameModeID
        self.lobbyTypeID = lobbyTypeID
        self.radiantWin = radiantWin
        self.radiantScore = radiantScore
        self.direScore = direScore
        self.averageRank = averageRank
        self.isParsed = isParsed
        self.fetchedAt = fetchedAt
        self.parseRequestedAt = parseRequestedAt
        self.rawJSON = rawJSON
    }

    /// Builds the stored copy of a downloaded match.
    public init(response: MatchResponse, fetchedAt: Date, patchID fallbackPatchID: Int? = nil) {
        let detail = response.detail
        self.init(
            matchID: detail.id,
            startTime: detail.startTime,
            duration: detail.duration,
            patchID: detail.patchID ?? fallbackPatchID,
            gameModeID: detail.gameModeID,
            lobbyTypeID: detail.lobbyTypeID,
            radiantWin: detail.radiantWin,
            radiantScore: detail.radiantScore,
            direScore: detail.direScore,
            isParsed: detail.isParsed,
            fetchedAt: fetchedAt,
            rawJSON: response.rawJSON
        )
    }

    /// Decodes the stored OpenDota JSON.
    public func detail() throws -> MatchDetail {
        try MatchDetail(openDotaJSON: rawJSON)
    }
}

/// One account's row for one match: the tracker's Match Log row
/// (design §2.2). Lists, filters and aggregates read these and never decode
/// JSON. Written from the match list (summary) and overwritten from the full
/// match when it arrives; fields the summary lacks stay `nil` until then.
public struct PlayerMatch: Sendable, Hashable, Codable, Identifiable {
    public struct ID: Sendable, Hashable, Codable {
        public var accountID: Int64
        public var matchID: Int64

        public init(accountID: Int64, matchID: Int64) {
            self.accountID = accountID
            self.matchID = matchID
        }
    }

    public var accountID: Int64
    public var matchID: Int64
    public var startTime: Date
    /// Seconds.
    public var duration: Int
    public var patchID: Int?
    public var gameModeID: Int
    public var lobbyTypeID: Int
    public var heroID: Int
    /// 0–4 Radiant, 128–132 Dire.
    public var playerSlot: Int
    /// `nil` while OpenDota doesn't know the result.
    public var didWin: Bool?
    public var kills: Int
    public var deaths: Int
    public var assists: Int
    public var lastHits: Int?
    public var denies: Int?
    public var netWorth: Int?
    public var goldPerMinute: Int?
    public var xpPerMinute: Int?
    public var heroDamage: Int?
    public var towerDamage: Int?
    public var heroHealing: Int?
    public var level: Int?
    /// Own team's kills (full match only).
    public var teamKills: Int?
    /// Enemy team's kills (full match only).
    public var enemyKills: Int?
    public var leaverStatus: Int?
    public var partySize: Int?
    public var averageRank: Int?
    /// Parsed matches only. A lane (1–4), not a position.
    public var laneRole: Int?
    public var isRoaming: Bool?
    public var isParsed: Bool
    public var fetchedAt: Date

    public var id: ID { ID(accountID: accountID, matchID: matchID) }

    public init(
        accountID: Int64,
        matchID: Int64,
        startTime: Date,
        duration: Int,
        patchID: Int? = nil,
        gameModeID: Int,
        lobbyTypeID: Int,
        heroID: Int,
        playerSlot: Int,
        didWin: Bool?,
        kills: Int,
        deaths: Int,
        assists: Int,
        lastHits: Int? = nil,
        denies: Int? = nil,
        netWorth: Int? = nil,
        goldPerMinute: Int? = nil,
        xpPerMinute: Int? = nil,
        heroDamage: Int? = nil,
        towerDamage: Int? = nil,
        heroHealing: Int? = nil,
        level: Int? = nil,
        teamKills: Int? = nil,
        enemyKills: Int? = nil,
        leaverStatus: Int? = nil,
        partySize: Int? = nil,
        averageRank: Int? = nil,
        laneRole: Int? = nil,
        isRoaming: Bool? = nil,
        isParsed: Bool = false,
        fetchedAt: Date
    ) {
        self.accountID = accountID
        self.matchID = matchID
        self.startTime = startTime
        self.duration = duration
        self.patchID = patchID
        self.gameModeID = gameModeID
        self.lobbyTypeID = lobbyTypeID
        self.heroID = heroID
        self.playerSlot = playerSlot
        self.didWin = didWin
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
        self.level = level
        self.teamKills = teamKills
        self.enemyKills = enemyKills
        self.leaverStatus = leaverStatus
        self.partySize = partySize
        self.averageRank = averageRank
        self.laneRole = laneRole
        self.isRoaming = isRoaming
        self.isParsed = isParsed
        self.fetchedAt = fetchedAt
    }

    /// The account's row from a full match; `nil` if the account didn't play
    /// in it or hides its match data.
    public init?(detail: MatchDetail, accountID: Int64, fetchedAt: Date, patchID fallbackPatchID: Int? = nil) {
        guard let player = detail.player(accountID: accountID) else { return nil }
        let enemy: MatchDetail.Team = player.team == .radiant ? .dire : .radiant
        self.init(
            accountID: accountID,
            matchID: detail.id,
            startTime: detail.startTime,
            duration: detail.duration,
            patchID: detail.patchID ?? fallbackPatchID,
            gameModeID: detail.gameModeID,
            lobbyTypeID: detail.lobbyTypeID,
            heroID: player.heroID,
            playerSlot: player.slot,
            didWin: detail.didWin(player.team),
            kills: player.kills,
            deaths: player.deaths,
            assists: player.assists,
            lastHits: player.lastHits,
            denies: player.denies,
            netWorth: player.netWorth,
            goldPerMinute: player.goldPerMinute,
            xpPerMinute: player.xpPerMinute,
            heroDamage: player.heroDamage,
            towerDamage: player.towerDamage,
            heroHealing: player.heroHealing,
            level: player.level,
            teamKills: detail.score(of: player.team),
            enemyKills: detail.score(of: enemy),
            leaverStatus: player.leaverStatus,
            partySize: player.partySize,
            laneRole: player.laneRole,
            isRoaming: player.isRoaming,
            isParsed: detail.isParsed,
            fetchedAt: fetchedAt
        )
    }

    /// This row updated with a newer download: the newer values win, but a
    /// field the newer copy doesn't have (a list summary has no net worth or
    /// team kills) keeps its old value, and a parsed row stays parsed.
    public func merging(_ newer: PlayerMatch) -> PlayerMatch {
        var merged = newer
        merged.patchID = newer.patchID ?? patchID
        merged.didWin = newer.didWin ?? didWin
        merged.lastHits = newer.lastHits ?? lastHits
        merged.denies = newer.denies ?? denies
        merged.netWorth = newer.netWorth ?? netWorth
        merged.goldPerMinute = newer.goldPerMinute ?? goldPerMinute
        merged.xpPerMinute = newer.xpPerMinute ?? xpPerMinute
        merged.heroDamage = newer.heroDamage ?? heroDamage
        merged.towerDamage = newer.towerDamage ?? towerDamage
        merged.heroHealing = newer.heroHealing ?? heroHealing
        merged.level = newer.level ?? level
        merged.teamKills = newer.teamKills ?? teamKills
        merged.enemyKills = newer.enemyKills ?? enemyKills
        merged.leaverStatus = newer.leaverStatus ?? leaverStatus
        merged.partySize = newer.partySize ?? partySize
        merged.averageRank = newer.averageRank ?? averageRank
        merged.laneRole = newer.laneRole ?? laneRole
        merged.isRoaming = newer.isRoaming ?? isRoaming
        merged.isParsed = newer.isParsed || isParsed
        merged.fetchedAt = max(newer.fetchedAt, fetchedAt)
        return merged
    }

    public var team: MatchDetail.Team { playerSlot < 128 ? .radiant : .dire }

    public var gameMode: GameMode { GameMode(openDotaGameMode: gameModeID, lobbyType: lobbyTypeID) }

    /// The shape the match list shows.
    public var match: Match {
        Match(
            id: matchID,
            heroID: heroID,
            didWin: didWin ?? false,
            gameMode: gameMode,
            startTime: startTime,
            duration: duration,
            kills: kills,
            deaths: deaths,
            assists: assists,
            goldPerMinute: goldPerMinute,
            xpPerMinute: xpPerMinute,
            lastHits: lastHits
        )
    }
}

/// Where a manual record came from.
public enum RecordSource: String, Sendable, Hashable, Codable, CaseIterable {
    case manual
    case sheetImport = "sheet-import"
}

/// What the player wrote about a match (design §2.3). Can't be downloaded
/// again, so clearing or refetching matches never touches it.
public struct MatchAnnotation: Sendable, Hashable, Codable, Identifiable {
    public var accountID: Int64
    public var matchID: Int64
    /// Personal rating, 0–10 in steps of 0.5.
    public var rating: Double?
    /// Position 1–5 when the estimate is wrong.
    public var positionOverride: Int?
    public var summaryNote: String?
    public var nextMatchAction: String?
    public var isHighlight: Bool
    public var highlightReason: String?
    public var source: RecordSource?
    /// Last edit; the newest copy wins when devices disagree.
    public var updatedAt: Date

    public var id: PlayerMatch.ID { PlayerMatch.ID(accountID: accountID, matchID: matchID) }

    public init(
        accountID: Int64,
        matchID: Int64,
        rating: Double? = nil,
        positionOverride: Int? = nil,
        summaryNote: String? = nil,
        nextMatchAction: String? = nil,
        isHighlight: Bool = false,
        highlightReason: String? = nil,
        source: RecordSource? = .manual,
        updatedAt: Date
    ) {
        self.accountID = accountID
        self.matchID = matchID
        self.rating = rating
        self.positionOverride = positionOverride
        self.summaryNote = summaryNote
        self.nextMatchAction = nextMatchAction
        self.isHighlight = isHighlight
        self.highlightReason = highlightReason
        self.source = source
        self.updatedAt = updatedAt
    }
}

/// A known MMR value (design §2.4). OpenDota doesn't expose MMR, so these are
/// entered by hand or imported.
public struct MMRCheckpoint: Sendable, Hashable, Codable, Identifiable {
    public enum Confidence: String, Sendable, Hashable, Codable, CaseIterable {
        case exact, reported, approximate
    }

    public var id: UUID
    public var accountID: Int64
    /// `nil` for an undated baseline.
    public var date: Date?
    public var mmr: Int
    public var label: String?
    /// OpenDota rank tier, e.g. 15 = Herald V.
    public var medalRankTier: Int?
    /// The match that led to this value.
    public var triggerMatchID: Int64?
    public var confidence: Confidence
    public var note: String?
    /// A reference value ("historical max ≈650") kept off the chart.
    public var isReference: Bool
    public var source: RecordSource?

    public init(
        id: UUID = UUID(),
        accountID: Int64,
        date: Date?,
        mmr: Int,
        label: String? = nil,
        medalRankTier: Int? = nil,
        triggerMatchID: Int64? = nil,
        confidence: Confidence = .exact,
        note: String? = nil,
        isReference: Bool = false,
        source: RecordSource? = .manual
    ) {
        self.id = id
        self.accountID = accountID
        self.date = date
        self.mmr = mmr
        self.label = label
        self.medalRankTier = medalRankTier
        self.triggerMatchID = triggerMatchID
        self.confidence = confidence
        self.note = note
        self.isReference = isReference
        self.source = source
    }
}

/// The profile as fetched, kept whenever something changed (design §2.5), so
/// the medal history fills itself from install onward.
public struct ProfileSnapshot: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var accountID: Int64
    public var fetchedAt: Date
    public var rankTier: Int?
    public var leaderboardRank: Int?
    public var personaName: String?

    public init(
        id: UUID = UUID(),
        accountID: Int64,
        fetchedAt: Date,
        rankTier: Int?,
        leaderboardRank: Int?,
        personaName: String?
    ) {
        self.id = id
        self.accountID = accountID
        self.fetchedAt = fetchedAt
        self.rankTier = rankTier
        self.leaderboardRank = leaderboardRank
        self.personaName = personaName
    }

    public init(player: Player, fetchedAt: Date) {
        self.init(
            accountID: player.id,
            fetchedAt: fetchedAt,
            rankTier: player.rankTier,
            leaderboardRank: player.leaderboardRank,
            personaName: player.personaName
        )
    }

    /// Whether the visible profile differs (ignores id and time).
    public func differs(from other: ProfileSnapshot) -> Bool {
        rankTier != other.rankTier
            || leaderboardRank != other.leaderboardRank
            || personaName != other.personaName
    }

    /// The profile this snapshot describes; it has no avatar.
    public var player: Player {
        Player(id: accountID, personaName: personaName, rankTier: rankTier, leaderboardRank: leaderboardRank)
    }
}

/// Valve's in-game conduct summary (design §2.6). Not in OpenDota; entered by
/// hand or imported. Account-wide, covering Ranked and Turbo together.
public struct ConductSummary: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var accountID: Int64
    public var summaryDate: Date?
    /// The last match the summary covers.
    public var windowEndMatchID: Int64?
    public var isPeriodic: Bool
    public var excessiveReports: Bool?
    public var excessiveAbandons: Bool?
    public var matchCount: Int?
    public var positiveMatches: Int?
    public var reportedMatches: Int?
    public var abandonedMatches: Int?
    public var gameplayReports: Int?
    public var gameplayReportingParties: Int?
    public var commsReports: Int?
    public var commsReportingParties: Int?
    public var commends: Int?
    public var behaviourScore: Int?
    public var source: RecordSource?

    public init(
        id: UUID = UUID(),
        accountID: Int64,
        summaryDate: Date?,
        windowEndMatchID: Int64? = nil,
        isPeriodic: Bool = true,
        excessiveReports: Bool? = nil,
        excessiveAbandons: Bool? = nil,
        matchCount: Int? = nil,
        positiveMatches: Int? = nil,
        reportedMatches: Int? = nil,
        abandonedMatches: Int? = nil,
        gameplayReports: Int? = nil,
        gameplayReportingParties: Int? = nil,
        commsReports: Int? = nil,
        commsReportingParties: Int? = nil,
        commends: Int? = nil,
        behaviourScore: Int? = nil,
        source: RecordSource? = .manual
    ) {
        self.id = id
        self.accountID = accountID
        self.summaryDate = summaryDate
        self.windowEndMatchID = windowEndMatchID
        self.isPeriodic = isPeriodic
        self.excessiveReports = excessiveReports
        self.excessiveAbandons = excessiveAbandons
        self.matchCount = matchCount
        self.positiveMatches = positiveMatches
        self.reportedMatches = reportedMatches
        self.abandonedMatches = abandonedMatches
        self.gameplayReports = gameplayReports
        self.gameplayReportingParties = gameplayReportingParties
        self.commsReports = commsReports
        self.commsReportingParties = commsReportingParties
        self.commends = commends
        self.behaviourScore = behaviourScore
        self.source = source
    }
}
