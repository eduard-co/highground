#if DEBUG
import Foundation

// Eduard's Google Sheets tracker history, bundled into Debug builds (task 003,
// docs/match-database-design.md §7). Debug builds only: a Release build
// compiles none of this and ships none of the data.
//
// The data is plain JSON in Highground/DebugData/TrackerHistory/, taken from
// the two sheets alone: every tab as displayed (tracker-sheet-*.json), and the
// records the app stores, written by scripts/update-tracker-data.py: every
// Match Log row, personal ratings and hand-written review text (no generated
// text, no guessed ratings), MMR, conduct and season totals. Nothing here
// contacts OpenDota or downloads anything.

/// Which tracker a match came from.
public enum TrackerKind: String, Sendable, Hashable, Codable, CaseIterable {
    case turbo, ranked

    public var title: String { self == .turbo ? "Turbo" : "Ranked" }
}

/// A row of a tracker's Match Log tab, as the sheet records it.
public struct TrackedMatch: Sendable, Hashable, Codable, Identifiable {
    public var matchID: Int64
    public var tracker: TrackerKind
    /// The sheet's date (start of that Europe/Bucharest day). The sheets
    /// don't record the time of day.
    public var date: Date?
    public var heroName: String?
    public var didWin: Bool?
    public var isRadiant: Bool?
    /// Turbo: the lobby's medal as a rank tier (Herald V = 15).
    public var medalRankTier: Int?
    /// The position Eduard played (1–5).
    public var position: Int?
    /// Seconds.
    public var duration: Int?
    public var kills: Int?
    public var deaths: Int?
    public var assists: Int?
    public var lastHits: Int?
    public var denies: Int?
    public var netWorth: Int?
    public var goldPerMinute: Int?
    public var xpPerMinute: Int?
    public var heroDamage: Int?
    public var buildingDamage: Int?
    public var healing: Int?
    /// Ranked only: "Team kills (own–enemy)".
    public var teamKills: Int?
    public var enemyKills: Int?
    /// Dota Plus season label ("Autumn 2025").
    public var season: String?

    public var id: Int64 { matchID }

    public init(matchID: Int64, tracker: TrackerKind, date: Date? = nil, heroName: String? = nil, didWin: Bool? = nil, season: String? = nil) {
        self.matchID = matchID
        self.tracker = tracker
        self.date = date
        self.heroName = heroName
        self.didWin = didWin
        self.season = season
    }

    /// The match as a row of the account's match list, from the sheet's
    /// numbers alone. `startTime` is needed because the sheet has only the
    /// day. `nil` when the sheet lacks the hero, length or K/D/A.
    public func playerMatch(accountID: Int64, startTime: Date, heroID: Int?, fetchedAt: Date) -> PlayerMatch? {
        guard let heroID, let duration, let kills, let deaths, let assists else { return nil }
        let isTurbo = tracker == .turbo
        return PlayerMatch(
            accountID: accountID, matchID: matchID, startTime: startTime, duration: duration,
            patchID: GameData.current.patch(at: startTime)?.id,
            gameModeID: isTurbo ? 23 : 22, lobbyTypeID: isTurbo ? 0 : 7,
            heroID: heroID, playerSlot: isRadiant == false ? 128 : 0, didWin: didWin,
            kills: kills, deaths: deaths, assists: assists,
            lastHits: lastHits, denies: denies, netWorth: netWorth,
            goldPerMinute: goldPerMinute, xpPerMinute: xpPerMinute,
            heroDamage: heroDamage, towerDamage: buildingDamage, heroHealing: healing,
            teamKills: teamKills, enemyKills: enemyKills,
            averageRank: medalRankTier, isParsed: false, fetchedAt: fetchedAt
        )
    }
}

/// A row of a Seasons tab's summary table.
public struct SheetSeasonTotal: Sendable, Hashable, Codable {
    public var tracker: TrackerKind
    public var season: String
    public var games: Int
    public var wins: Int

    public init(tracker: TrackerKind, season: String, games: Int, wins: Int) {
        self.tracker = tracker
        self.season = season
        self.games = games
        self.wins = wins
    }
}

/// Everything the trackers hold that the app keeps, ready for the store.
public struct TrackerImport: Sendable, Hashable {
    /// Every Match Log row of both trackers.
    public var trackedMatches: [TrackedMatch] = []
    /// Only matches with something personal (a rating or written text).
    public var annotations: [MatchAnnotation] = []
    public var checkpoints: [MMRCheckpoint] = []
    public var conductSummaries: [ConductSummary] = []
    public var seasonTotals: [SheetSeasonTotal] = []

    public init() {}

    public var trackedMatchIDs: [Int64] { trackedMatches.map(\.matchID) }

    public func tracked(_ kind: TrackerKind) -> [TrackedMatch] {
        trackedMatches.filter { $0.tracker == kind }
    }

    /// The Match Log rows as match-list rows. The sheets have dates only, so
    /// each match starts at noon Bucharest time plus a minute per earlier
    /// match that day (by match id), which keeps the list in play order.
    /// Rows whose hero isn't in the bundled game data are left out.
    public func playerMatches(
        accountID: Int64,
        fetchedAt: Date,
        heroID: (String) -> Int? = { TrackerImport.heroID(named: $0) }
    ) -> [PlayerMatch] {
        var perDay: [Date: Int] = [:]
        return trackedMatches.sorted { $0.matchID < $1.matchID }.compactMap { match in
            guard let day = match.date, let hero = match.heroName else { return nil }
            let order = perDay[day, default: 0]
            perDay[day] = order + 1
            let start = day.addingTimeInterval(12 * 3600 + Double(order) * 60)
            return match.playerMatch(accountID: accountID, startTime: start, heroID: heroID(hero), fetchedAt: fetchedAt)
        }
    }

    private static let heroIDsByName: [String: Int] = Dictionary(
        GameData.current.heroes.values.map { ($0.localizedName.lowercased(), $0.id) },
        uniquingKeysWith: { first, _ in first }
    )

    /// A hero's id from the name the sheets use ("Necrophos").
    public static func heroID(named name: String) -> Int? {
        heroIDsByName[name.lowercased()]
    }

    /// What identifies a conduct summary across re-imports.
    static func conductKey(_ summary: ConductSummary) -> String {
        "\(summary.windowEndMatchID.map(String.init) ?? "-")|\(summary.summaryDate?.timeIntervalSince1970 ?? 0)"
    }
}

/// The bundled files (Highground/DebugData/TrackerHistory/tracker-*.json).
public struct TrackerHistory: Sendable {
    public struct Manifest: Sendable, Hashable, Codable {
        /// Changes every time the script runs; the app re-seeds when it does.
        public var generatedAt: String
        public var accountID: Int64
    }

    public static let fileNames = [
        "tracker-manifest", "tracker-tracked-matches", "tracker-reviews", "tracker-mmr",
        "tracker-conduct", "tracker-seasons",
    ]

    public let manifest: Manifest
    public let data: TrackerImport

    /// Reads the files. `url` finds a file by name (without `.json`).
    public init(url: @escaping @Sendable (String) -> URL?, importedAt: Date) throws {
        func read<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
            guard let file = url(name) else { throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: name]) }
            return try JSONDecoder().decode(T.self, from: Data(contentsOf: file))
        }
        manifest = try read("tracker-manifest", as: Manifest.self)
        let account = manifest.accountID

        var data = TrackerImport()
        data.trackedMatches = try read("tracker-tracked-matches", as: [TrackedDTO].self).map(\.match)
        data.annotations = try read("tracker-reviews", as: [ReviewDTO].self).map {
            MatchAnnotation(
                accountID: account, matchID: $0.matchID, rating: $0.rating,
                summaryNote: $0.whatHappened, nextMatchAction: $0.nextMatch,
                source: .sheetImport, updatedAt: importedAt
            )
        }
        data.checkpoints = try read("tracker-mmr", as: [CheckpointDTO].self).map {
            MMRCheckpoint(
                id: Self.stableID("mmr|\($0.date ?? "-")|\($0.label ?? "")|\($0.isReference)"),
                accountID: account, date: $0.date.flatMap(Self.day), mmr: $0.mmr, label: $0.label,
                medalRankTier: $0.medalRankTier, triggerMatchID: $0.triggerMatchID,
                confidence: MMRCheckpoint.Confidence(rawValue: $0.confidence) ?? .reported,
                note: $0.note, isReference: $0.isReference, source: .sheetImport
            )
        }
        data.conductSummaries = try read("tracker-conduct", as: [ConductDTO].self).map {
            ConductSummary(
                id: Self.stableID("conduct|\($0.summaryDate)|\($0.windowEndMatchID ?? 0)"),
                accountID: account, summaryDate: Self.day($0.summaryDate), windowEndMatchID: $0.windowEndMatchID,
                isPeriodic: $0.isPeriodic, excessiveReports: $0.excessiveReports, excessiveAbandons: $0.excessiveAbandons,
                matchCount: $0.matchCount, positiveMatches: $0.positiveMatches, reportedMatches: $0.reportedMatches,
                abandonedMatches: $0.abandonedMatches, gameplayReports: $0.gameplayReports,
                gameplayReportingParties: $0.gameplayReportingParties, commsReports: $0.commsReports,
                commsReportingParties: $0.commsReportingParties, commends: $0.commends,
                behaviourScore: $0.behaviourScore, source: .sheetImport
            )
        }
        data.seasonTotals = try read("tracker-seasons", as: [SeasonDTO].self).map {
            SheetSeasonTotal(tracker: $0.tracker, season: $0.season, games: $0.games, wins: $0.wins)
        }
        self.data = data
    }

    /// The sheets use Europe/Bucharest local dates.
    static let sheetTimeZone = TimeZone(identifier: "Europe/Bucharest")!

    /// "2025-10-08" as the start of that day in Bucharest.
    static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = sheetTimeZone
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// The same id for the same sheet row on every run and device, so
    /// re-seeding and iCloud sync replace a record instead of adding one.
    static func stableID(_ key: String) -> UUID {
        // FNV-1a, twice with different seeds, for 128 bits.
        func fnv(_ seed: UInt64) -> UInt64 {
            var hash: UInt64 = seed
            for byte in key.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x100000001b3
            }
            return hash
        }
        let a = fnv(0xcbf29ce484222325), b = fnv(0x84222325cbf29ce4)
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 {
            bytes[i] = UInt8(truncatingIfNeeded: a >> (8 * i))
            bytes[8 + i] = UInt8(truncatingIfNeeded: b >> (8 * i))
        }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: File formats (written by scripts/update-tracker-data.py)

    private struct TrackedDTO: Decodable {
        let matchID: Int64
        let tracker: TrackerKind
        let date: String?
        let hero: String?
        let won: Bool?
        let side: String?
        let medalRankTier: Int?
        let position: Int?
        let duration: Int?
        let kills: Int?
        let deaths: Int?
        let assists: Int?
        let lastHits: Int?
        let denies: Int?
        let netWorth: Int?
        let goldPerMinute: Int?
        let xpPerMinute: Int?
        let heroDamage: Int?
        let buildingDamage: Int?
        let healing: Int?
        let teamKills: Int?
        let enemyKills: Int?
        let season: String?

        var match: TrackedMatch {
            var m = TrackedMatch(matchID: matchID, tracker: tracker, date: date.flatMap(TrackerHistory.day), heroName: hero, didWin: won, season: season)
            m.isRadiant = side.map { $0 == "radiant" }
            m.medalRankTier = medalRankTier
            m.position = position
            m.duration = duration
            m.kills = kills
            m.deaths = deaths
            m.assists = assists
            m.lastHits = lastHits
            m.denies = denies
            m.netWorth = netWorth
            m.goldPerMinute = goldPerMinute
            m.xpPerMinute = xpPerMinute
            m.heroDamage = heroDamage
            m.buildingDamage = buildingDamage
            m.healing = healing
            m.teamKills = teamKills
            m.enemyKills = enemyKills
            return m
        }
    }

    private struct ReviewDTO: Decodable {
        let matchID: Int64
        let rating: Double?
        let whatHappened: String?
        let nextMatch: String?
    }

    private struct CheckpointDTO: Decodable {
        let date: String?
        let label: String?
        let mmr: Int
        let medalRankTier: Int?
        let triggerMatchID: Int64?
        let confidence: String
        let note: String?
        let isReference: Bool
    }

    private struct ConductDTO: Decodable {
        let summaryDate: String
        let windowEndMatchID: Int64?
        let isPeriodic: Bool
        let excessiveReports: Bool?
        let excessiveAbandons: Bool?
        let matchCount: Int?
        let positiveMatches: Int?
        let reportedMatches: Int?
        let abandonedMatches: Int?
        let gameplayReports: Int?
        let gameplayReportingParties: Int?
        let commsReports: Int?
        let commsReportingParties: Int?
        let commends: Int?
        let behaviourScore: Int?
    }

    private struct SeasonDTO: Decodable {
        let tracker: TrackerKind
        let season: String
        let games: Int
        let wins: Int
    }
}
#endif
