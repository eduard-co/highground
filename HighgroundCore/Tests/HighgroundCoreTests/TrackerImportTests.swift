#if DEBUG
import Foundation
import Testing
@testable import HighgroundCore

/// The tracker history bundled into Debug builds (task 003), read from the
/// real files in Highground/DebugData/TrackerHistory.
@MainActor
@Suite struct TrackerImportTests {
    nonisolated static let account: Int64 = 47868590
    nonisolated static let importedAt = Date(timeIntervalSince1970: 1_800_000_000)

    /// The real bundle in the app folder (Highground/DebugData/TrackerHistory).
    nonisolated static let bundleFolder = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Highground/DebugData/TrackerHistory")

    private func history() throws -> TrackerHistory {
        try TrackerHistory(url: { name in
            let file = Self.bundleFolder.appending(path: "\(name).json")
            return FileManager.default.fileExists(atPath: file.path()) ? file : nil
        }, importedAt: Self.importedAt)
    }

    @Test func bundleLoads() throws {
        let history = try history()
        #expect(history.manifest.accountID == Self.account)
        #expect(history.data.trackedMatches.count == Set(history.data.trackedMatchIDs).count)
        #expect(!history.data.tracked(.turbo).isEmpty)
        #expect(!history.data.tracked(.ranked).isEmpty)
        let check1 = history.data.annotations.allSatisfy { $0.source == .sheetImport }
        #expect(check1)
        let check2 = history.data.annotations.allSatisfy { $0.rating != nil || $0.summaryNote != nil || $0.nextMatchAction != nil }
        #expect(check2)
        // No generated text survived (decision 5).
        // Generated summaries open with "Won 42–10" / "Lost 24–43".
        let check3 = !history.data.annotations.contains { $0.summaryNote?.range(of: #"^(Won|Lost) \d+\s*[–-]\s*\d+"#, options: .regularExpression) != nil }
        #expect(check3)
        let check4 = !history.data.annotations.contains { $0.nextMatchAction?.hasPrefix("Item review:") == true }
        #expect(check4)
        let check5 = history.data.checkpoints.contains(where: \.isReference)
        #expect(check5)
        #expect(!history.data.conductSummaries.isEmpty)
    }

    @Test func stableIDsRepeat() {
        #expect(TrackerHistory.stableID("a") == TrackerHistory.stableID("a"))
        #expect(TrackerHistory.stableID("a") != TrackerHistory.stableID("b"))
    }

    /// Task 003's parity check, sheets only: per tracker and season the Match
    /// Log rows give the same games and wins as the Seasons tab, and every row
    /// becomes a match-list row (known hero, length, K/D/A).
    @Test func matchLogMatchesTheSeasonsTab() throws {
        let data = try history().data
        var totals: [String: (games: Int, wins: Int)] = [:]
        for match in data.trackedMatches {
            let key = "\(match.tracker.rawValue)|\(match.season ?? "-")"
            totals[key, default: (0, 0)].games += 1
            if match.didWin == true { totals[key, default: (0, 0)].wins += 1 }
        }
        // Every game is in a season the Seasons tab lists.
        let listed = Set(data.seasonTotals.map { "\($0.tracker.rawValue)|\($0.season)" })
        #expect(Set(totals.keys).isSubset(of: listed), "\(Set(totals.keys).subtracting(listed))")
        for season in data.seasonTotals {
            let ours = totals["\(season.tracker.rawValue)|\(season.season)"] ?? (0, 0)
            #expect(ours.games == season.games, "\(season.tracker) \(season.season)")
            #expect(ours.wins == season.wins, "\(season.tracker) \(season.season)")
        }

        let unknownHeroes = Set(data.trackedMatches.compactMap(\.heroName).filter { TrackerImport.heroID(named: $0) == nil })
        #expect(unknownHeroes.isEmpty, "\(unknownHeroes)")
        let rows = data.playerMatches(accountID: Self.account, fetchedAt: Self.importedAt)
        #expect(rows.count == data.trackedMatches.count)
        let modes = Set(rows.map { "\($0.gameModeID)/\($0.lobbyTypeID)" })
        let expectedModes: Set<String> = ["23/0", "22/7"]
        #expect(modes == expectedModes)
        // Reviews belong to Match Log games.
        let ids = Set(data.trackedMatchIDs)
        let check = data.annotations.allSatisfy { ids.contains($0.matchID) }
        #expect(check)
    }

    @Test func sheetRowKeepsTheSheetNumbers() throws {
        let data = try history().data
        let rows = data.playerMatches(accountID: Self.account, fetchedAt: Self.importedAt)
        let row = try #require(rows.first { $0.matchID == 8500561993 })
        #expect(row.heroID == TrackerImport.heroID(named: "Necrophos"))
        #expect(row.didWin == true)
        #expect(row.playerSlot == 0)
        #expect(row.duration == 24 * 60 + 47)
        #expect(row.kills == 6)
        #expect(row.deaths == 4)
        #expect(row.assists == 11)
        #expect(row.netWorth == 27751)
        #expect(row.towerDamage == 3188)
        #expect(row.averageRank == 15)
        let ranked = try #require(rows.first { $0.matchID == 8932559001 })
        #expect(ranked.teamKills == 39)
        #expect(ranked.enemyKills == 47)
        #expect(ranked.heroHealing == nil)
        #expect(ranked.playerSlot == 128)
        // Same day, later match id: later in the list.
        let sameDay = rows.filter { Calendar.current.isDate($0.startTime, inSameDayAs: ranked.startTime) }.sorted { $0.matchID < $1.matchID }
        let check = zip(sameDay, sameDay.dropFirst()).allSatisfy { $0.startTime < $1.startTime }
        #expect(check)
    }

    // MARK: Importer

    @Test func secondSeedDuplicatesNothing() throws {
        let data = try history().data
        let store = InMemoryMatchStore()
        let first = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)
        #expect(first.matches.inserted == data.trackedMatches.count)
        #expect(first.annotations.inserted == data.annotations.count)
        #expect(first.checkpoints.inserted == data.checkpoints.count)
        #expect(first.conduct.inserted == data.conductSummaries.count)

        let second = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt.addingTimeInterval(60))
        #expect(second.matches.inserted == 0)
        #expect(second.matches.alreadyStored == data.trackedMatches.count)
        #expect(second.annotations.unchanged == data.annotations.count)
        #expect(second.checkpoints.unchanged == data.checkpoints.count)
        #expect(second.conduct.unchanged == data.conductSummaries.count)
        #expect(store.rows.count == data.trackedMatches.count)
        #expect(store.annotations.count == data.annotations.count)
        #expect(store.checkpoints.count == data.checkpoints.count)
        #expect(store.conduct.count == data.conductSummaries.count)
    }

    @Test func changedSheetUpdatesAndManualEditsWin() throws {
        var data = try history().data
        let store = InMemoryMatchStore()
        try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)

        let editedID = data.annotations[0].matchID
        var manual = try #require(try store.annotation(accountID: Self.account, matchID: editedID))
        manual.rating = 6
        manual.source = .manual
        try store.save(manual)

        let changedID = data.annotations[1].matchID
        data.annotations[1].nextMatchAction = "Changed in the sheet."
        data.checkpoints[0].mmr += 1

        let report = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)
        #expect(report.annotations.updated == 1)
        #expect(report.annotations.keptManual == 1)
        #expect(report.checkpoints.updated == 1)
        #expect(try store.annotation(accountID: Self.account, matchID: changedID)?.nextMatchAction == "Changed in the sheet.")
        #expect(try store.annotation(accountID: Self.account, matchID: editedID)?.rating == 6)
        #expect(store.checkpoints.count == data.checkpoints.count)
    }

    @Test func storedRowIsNotReplaced() throws {
        let data = try history().data
        let store = InMemoryMatchStore()
        var stored = try #require(data.playerMatches(accountID: Self.account, fetchedAt: Self.importedAt).first)
        stored.kills = 99
        try store.save([stored])
        let report = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)
        #expect(report.matches.alreadyStored == 1)
        #expect(store.rows.first { $0.matchID == stored.matchID }?.kills == 99)
    }
}
#endif
