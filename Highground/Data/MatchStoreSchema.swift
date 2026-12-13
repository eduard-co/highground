import Foundation
import HighgroundCore
import SwiftData

// The synced match store's models (docs/match-database-design.md §2). Each
// mirrors a HighgroundCore value type; convert with `init(_:)` / `update(from:)`
// and `value`.
//
// CloudKit rules (docs/caching-plan.md §7), so sync can be switched on later:
// no `.unique`, every property optional or defaulted, no relationships (link
// by matchID / accountID), and once the schema is in CloudKit production only
// add fields and models: never rename, retype or remove them. A change means
// a new `MatchesSchemaV2` plus a stage in `MatchesMigrationPlan`.

typealias StoredMatchRecord = MatchesSchemaV1.StoredMatchRecord
typealias PlayerMatchRecord = MatchesSchemaV1.PlayerMatchRecord
typealias MatchAnnotationRecord = MatchesSchemaV1.MatchAnnotationRecord
typealias MMRCheckpointRecord = MatchesSchemaV1.MMRCheckpointRecord
typealias ProfileSnapshotRecord = MatchesSchemaV1.ProfileSnapshotRecord
typealias ConductSummaryRecord = MatchesSchemaV1.ConductSummaryRecord

enum MatchesSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            StoredMatchRecord.self,
            PlayerMatchRecord.self,
            MatchAnnotationRecord.self,
            MMRCheckpointRecord.self,
            ProfileSnapshotRecord.self,
            ConductSummaryRecord.self,
        ]
    }

    /// One downloaded OpenDota match. The raw JSON is LZFSE-compressed in
    /// external storage (a CloudKit asset when synced).
    @Model
    final class StoredMatchRecord {
        #Index<StoredMatchRecord>([\.matchID])

        var matchID: Int64 = 0
        var startTime: Date = Date.distantPast
        var duration: Int = 0
        var patchID: Int?
        var gameModeID: Int = 0
        var lobbyTypeID: Int = 0
        var radiantWin: Bool?
        var radiantScore: Int?
        var direScore: Int?
        var averageRank: Int?
        var isParsed: Bool = false
        var fetchedAt: Date = Date.distantPast
        var parseRequestedAt: Date?
        @Attribute(.externalStorage) var rawJSONCompressed: Data?

        init(_ match: StoredMatch) {
            update(from: match)
        }

        func update(from match: StoredMatch) {
            matchID = match.matchID
            startTime = match.startTime
            duration = match.duration
            patchID = match.patchID
            gameModeID = match.gameModeID
            lobbyTypeID = match.lobbyTypeID
            radiantWin = match.radiantWin
            radiantScore = match.radiantScore
            direScore = match.direScore
            averageRank = match.averageRank
            isParsed = match.isParsed
            fetchedAt = match.fetchedAt
            parseRequestedAt = match.parseRequestedAt ?? parseRequestedAt
            rawJSONCompressed = RawJSONCodec.compress(match.rawJSON)
        }

        /// `nil` if the stored JSON is missing or can't be decompressed.
        var value: StoredMatch? {
            guard let rawJSONCompressed, let raw = RawJSONCodec.decompress(rawJSONCompressed) else { return nil }
            return StoredMatch(
                matchID: matchID,
                startTime: startTime,
                duration: duration,
                patchID: patchID,
                gameModeID: gameModeID,
                lobbyTypeID: lobbyTypeID,
                radiantWin: radiantWin,
                radiantScore: radiantScore,
                direScore: direScore,
                averageRank: averageRank,
                isParsed: isParsed,
                fetchedAt: fetchedAt,
                parseRequestedAt: parseRequestedAt,
                rawJSON: raw
            )
        }
    }

    /// One account's Match Log row for one match.
    @Model
    final class PlayerMatchRecord {
        #Index<PlayerMatchRecord>([\.accountID, \.startTime], [\.matchID])

        var accountID: Int64 = 0
        var matchID: Int64 = 0
        var startTime: Date = Date.distantPast
        var duration: Int = 0
        var patchID: Int?
        var gameModeID: Int = 0
        var lobbyTypeID: Int = 0
        var heroID: Int = 0
        var playerSlot: Int = 0
        var didWin: Bool?
        var kills: Int = 0
        var deaths: Int = 0
        var assists: Int = 0
        var lastHits: Int?
        var denies: Int?
        var netWorth: Int?
        var goldPerMinute: Int?
        var xpPerMinute: Int?
        var heroDamage: Int?
        var towerDamage: Int?
        var heroHealing: Int?
        var level: Int?
        var teamKills: Int?
        var enemyKills: Int?
        var leaverStatus: Int?
        var partySize: Int?
        var averageRank: Int?
        var laneRole: Int?
        var isRoaming: Bool?
        var isParsed: Bool = false
        var fetchedAt: Date = Date.distantPast

        init(_ row: PlayerMatch) {
            update(from: row)
        }

        func update(from row: PlayerMatch) {
            accountID = row.accountID
            matchID = row.matchID
            startTime = row.startTime
            duration = row.duration
            patchID = row.patchID
            gameModeID = row.gameModeID
            lobbyTypeID = row.lobbyTypeID
            heroID = row.heroID
            playerSlot = row.playerSlot
            didWin = row.didWin
            kills = row.kills
            deaths = row.deaths
            assists = row.assists
            lastHits = row.lastHits
            denies = row.denies
            netWorth = row.netWorth
            goldPerMinute = row.goldPerMinute
            xpPerMinute = row.xpPerMinute
            heroDamage = row.heroDamage
            towerDamage = row.towerDamage
            heroHealing = row.heroHealing
            level = row.level
            teamKills = row.teamKills
            enemyKills = row.enemyKills
            leaverStatus = row.leaverStatus
            partySize = row.partySize
            averageRank = row.averageRank
            laneRole = row.laneRole
            isRoaming = row.isRoaming
            isParsed = row.isParsed
            fetchedAt = row.fetchedAt
        }

        var value: PlayerMatch {
            PlayerMatch(
                accountID: accountID,
                matchID: matchID,
                startTime: startTime,
                duration: duration,
                patchID: patchID,
                gameModeID: gameModeID,
                lobbyTypeID: lobbyTypeID,
                heroID: heroID,
                playerSlot: playerSlot,
                didWin: didWin,
                kills: kills,
                deaths: deaths,
                assists: assists,
                lastHits: lastHits,
                denies: denies,
                netWorth: netWorth,
                goldPerMinute: goldPerMinute,
                xpPerMinute: xpPerMinute,
                heroDamage: heroDamage,
                towerDamage: towerDamage,
                heroHealing: heroHealing,
                level: level,
                teamKills: teamKills,
                enemyKills: enemyKills,
                leaverStatus: leaverStatus,
                partySize: partySize,
                averageRank: averageRank,
                laneRole: laneRole,
                isRoaming: isRoaming,
                isParsed: isParsed,
                fetchedAt: fetchedAt
            )
        }
    }

    /// The player's own notes on a match. Never re-downloadable.
    @Model
    final class MatchAnnotationRecord {
        #Index<MatchAnnotationRecord>([\.accountID, \.matchID])

        var accountID: Int64 = 0
        var matchID: Int64 = 0
        var rating: Double?
        var positionOverride: Int?
        var summaryNote: String?
        var nextMatchAction: String?
        var isHighlight: Bool = false
        var highlightReason: String?
        var sourceRaw: String?
        var updatedAt: Date = Date.distantPast

        init(_ annotation: MatchAnnotation) {
            update(from: annotation)
        }

        func update(from annotation: MatchAnnotation) {
            accountID = annotation.accountID
            matchID = annotation.matchID
            rating = annotation.rating
            positionOverride = annotation.positionOverride
            summaryNote = annotation.summaryNote
            nextMatchAction = annotation.nextMatchAction
            isHighlight = annotation.isHighlight
            highlightReason = annotation.highlightReason
            sourceRaw = annotation.source?.rawValue
            updatedAt = annotation.updatedAt
        }

        var value: MatchAnnotation {
            MatchAnnotation(
                accountID: accountID,
                matchID: matchID,
                rating: rating,
                positionOverride: positionOverride,
                summaryNote: summaryNote,
                nextMatchAction: nextMatchAction,
                isHighlight: isHighlight,
                highlightReason: highlightReason,
                source: sourceRaw.flatMap(RecordSource.init(rawValue:)),
                updatedAt: updatedAt
            )
        }
    }

    /// A known MMR value.
    @Model
    final class MMRCheckpointRecord {
        #Index<MMRCheckpointRecord>([\.accountID], [\.id])

        var id: UUID = UUID()
        var accountID: Int64 = 0
        var date: Date?
        var mmr: Int = 0
        var label: String?
        var medalRankTier: Int?
        var triggerMatchID: Int64?
        var confidenceRaw: String = MMRCheckpoint.Confidence.exact.rawValue
        var note: String?
        var isReference: Bool = false
        var sourceRaw: String?

        init(_ checkpoint: MMRCheckpoint) {
            update(from: checkpoint)
        }

        func update(from checkpoint: MMRCheckpoint) {
            id = checkpoint.id
            accountID = checkpoint.accountID
            date = checkpoint.date
            mmr = checkpoint.mmr
            label = checkpoint.label
            medalRankTier = checkpoint.medalRankTier
            triggerMatchID = checkpoint.triggerMatchID
            confidenceRaw = checkpoint.confidence.rawValue
            note = checkpoint.note
            isReference = checkpoint.isReference
            sourceRaw = checkpoint.source?.rawValue
        }

        var value: MMRCheckpoint {
            MMRCheckpoint(
                id: id,
                accountID: accountID,
                date: date,
                mmr: mmr,
                label: label,
                medalRankTier: medalRankTier,
                triggerMatchID: triggerMatchID,
                confidence: MMRCheckpoint.Confidence(rawValue: confidenceRaw) ?? .reported,
                note: note,
                isReference: isReference,
                source: sourceRaw.flatMap(RecordSource.init(rawValue:))
            )
        }
    }

    /// The profile as fetched, kept when it changed.
    @Model
    final class ProfileSnapshotRecord {
        #Index<ProfileSnapshotRecord>([\.accountID, \.fetchedAt])

        var id: UUID = UUID()
        var accountID: Int64 = 0
        var fetchedAt: Date = Date.distantPast
        var rankTier: Int?
        var leaderboardRank: Int?
        var personaName: String?

        init(_ snapshot: ProfileSnapshot) {
            id = snapshot.id
            accountID = snapshot.accountID
            fetchedAt = snapshot.fetchedAt
            rankTier = snapshot.rankTier
            leaderboardRank = snapshot.leaderboardRank
            personaName = snapshot.personaName
        }

        var value: ProfileSnapshot {
            ProfileSnapshot(
                id: id,
                accountID: accountID,
                fetchedAt: fetchedAt,
                rankTier: rankTier,
                leaderboardRank: leaderboardRank,
                personaName: personaName
            )
        }
    }

    /// Valve's conduct summary, entered by hand or imported.
    @Model
    final class ConductSummaryRecord {
        #Index<ConductSummaryRecord>([\.accountID], [\.id])

        var id: UUID = UUID()
        var accountID: Int64 = 0
        var summaryDate: Date?
        var windowEndMatchID: Int64?
        var isPeriodic: Bool = true
        var excessiveReports: Bool?
        var excessiveAbandons: Bool?
        var matchCount: Int?
        var positiveMatches: Int?
        var reportedMatches: Int?
        var abandonedMatches: Int?
        var gameplayReports: Int?
        var gameplayReportingParties: Int?
        var commsReports: Int?
        var commsReportingParties: Int?
        var commends: Int?
        var behaviourScore: Int?
        var sourceRaw: String?

        init(_ summary: ConductSummary) {
            update(from: summary)
        }

        func update(from summary: ConductSummary) {
            id = summary.id
            accountID = summary.accountID
            summaryDate = summary.summaryDate
            windowEndMatchID = summary.windowEndMatchID
            isPeriodic = summary.isPeriodic
            excessiveReports = summary.excessiveReports
            excessiveAbandons = summary.excessiveAbandons
            matchCount = summary.matchCount
            positiveMatches = summary.positiveMatches
            reportedMatches = summary.reportedMatches
            abandonedMatches = summary.abandonedMatches
            gameplayReports = summary.gameplayReports
            gameplayReportingParties = summary.gameplayReportingParties
            commsReports = summary.commsReports
            commsReportingParties = summary.commsReportingParties
            commends = summary.commends
            behaviourScore = summary.behaviourScore
            sourceRaw = summary.source?.rawValue
        }

        var value: ConductSummary {
            ConductSummary(
                id: id,
                accountID: accountID,
                summaryDate: summaryDate,
                windowEndMatchID: windowEndMatchID,
                isPeriodic: isPeriodic,
                excessiveReports: excessiveReports,
                excessiveAbandons: excessiveAbandons,
                matchCount: matchCount,
                positiveMatches: positiveMatches,
                reportedMatches: reportedMatches,
                abandonedMatches: abandonedMatches,
                gameplayReports: gameplayReports,
                gameplayReportingParties: gameplayReportingParties,
                commsReports: commsReports,
                commsReportingParties: commsReportingParties,
                commends: commends,
                behaviourScore: behaviourScore,
                source: sourceRaw.flatMap(RecordSource.init(rawValue:))
            )
        }
    }
}

/// Versions of the match store. Only additive (lightweight) changes once the
/// schema is in CloudKit production.
enum MatchesMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [MatchesSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// LZFSE compression for stored match JSON (parsed matches compress roughly
/// tenfold).
nonisolated enum RawJSONCodec {
    static func compress(_ data: Data) -> Data? {
        try? (data as NSData).compressed(using: .lzfse) as Data
    }

    static func decompress(_ data: Data) -> Data? {
        try? (data as NSData).decompressed(using: .lzfse) as Data
    }
}
