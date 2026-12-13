#if DEBUG
import Foundation
import Testing
@testable import HighgroundCore

/// The Debug-only tracker import (task 003) on anonymised exports in
/// Fixtures/tracker.
@MainActor
@Suite struct TrackerImportTests {
    nonisolated static let account: Int64 = 47868590
    nonisolated static let importedAt = Date(timeIntervalSince1970: 1_800_000_000)

    private func files() throws -> [(name: String, text: String)] {
        let folder = try #require(Bundle.module.url(forResource: "tracker", withExtension: nil, subdirectory: "Fixtures"))
        let urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "csv" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return try urls.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    private func parsed() throws -> TrackerImport {
        try TrackerImport.parse(files: try files(), accountID: Self.account, importedAt: Self.importedAt)
    }

    @Test func csvHandlesQuotesCommasAndLineBreaks() {
        let rows = CSV.rows("a,\"b, c\",\"say \"\"hi\"\"\"\r\n\"line1\nline2\",,z\n")
        #expect(rows == [["a", "b, c", "say \"hi\""], ["line1\nline2", "", "z"]])
    }

    @Test func readsEveryTrackedMatch() throws {
        let data = try parsed()
        #expect(data.tracked(.turbo).count == 5)
        #expect(data.tracked(.ranked).count == 3)
        let first = try #require(data.trackedMatches.first { $0.matchID == 8500561993 })
        #expect(first.heroName == "Necrophos")
        #expect(first.didWin == true)
        #expect(first.season == "Autumn 2025")
        #expect(data.tracked(.ranked).allSatisfy { $0.season == nil })
        #expect(data.warnings.isEmpty)
    }

    @Test func keepsOnlyPersonalRatingsAndWrittenText() throws {
        let data = try parsed()
        let byID = Dictionary(uniqueKeysWithValues: data.annotations.map { ($0.matchID, $0) })
        // Rule-rated, generated text only: nothing to import.
        #expect(byID[8500561993] == nil)
        #expect(byID[8500580677] == nil)
        // Personal rating; the generated summary and item review are dropped.
        let parsedMatch = try #require(byID[8604117112])
        #expect(parsedMatch.rating == 8.0)
        #expect(parsedMatch.summaryNote == nil)
        #expect(parsedMatch.nextMatchAction == nil)
        // Written review, multi-line, quotes kept.
        let written = try #require(byID[9027664217])
        #expect(written.rating == 4.0)
        #expect(written.summaryNote == "Sample written review, with a comma and \"quotes\".\nSecond line of the same note.")
        #expect(written.nextMatchAction == "Sample written advice for the next match.")
        // No rating, text only.
        #expect(byID[9027895376]?.rating == nil)
        #expect(byID[9027895376]?.summaryNote == "Another sample written review.")
        // Ranked: written summaries count even without a rating.
        #expect(byID[8932559001]?.summaryNote == "Dire 39–47; sample written summary.")
        #expect(byID[8992222117]?.rating == 9.5)
        #expect(data.annotations.allSatisfy { $0.source == .sheetImport })
    }

    @Test func readsMMRCheckpoints() throws {
        let data = try parsed()
        #expect(data.checkpoints.count == 7)
        let regular = data.checkpoints.filter { !$0.isReference }
        #expect(regular.map(\.mmr) == [505, 604, 604, 771, 851])
        #expect(regular[0].confidence == .exact)
        #expect(regular[1].confidence == .reported)
        #expect(regular[1].medalRankTier == 15)
        #expect(regular[1].triggerMatchID == 8967346017)
        #expect(regular[2].date == nil)
        #expect(regular[3].label == "Win, promoted")
        #expect(regular[3].medalRankTier == 21)
        #expect(regular[4].confidence == .approximate)
        let references = data.checkpoints.filter(\.isReference)
        #expect(references.map(\.mmr) == [560, 650])
        #expect(references.allSatisfy { $0.confidence == .approximate && $0.date == nil })
    }

    @Test func readsConductOnceAcrossBothFiles() throws {
        let data = try parsed()
        #expect(data.conductSummaries.count == 3)
        let latest = try #require(data.conductSummaries.first { $0.windowEndMatchID == 8683506065 })
        #expect(latest.behaviourScore == 7630)
        #expect(latest.abandonedMatches == 1)
        #expect(latest.commsReportingParties == 3)
        #expect(latest.excessiveReports == false)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TrackerImport.sheetTimeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: try #require(latest.summaryDate))
        #expect(parts.year == 2026 && parts.month == 2 && parts.day == 8)
    }

    @Test func medalNames() {
        #expect(TrackerImport.rankTier("Herald V") == 15)
        #expect(TrackerImport.rankTier("Guardian I") == 21)
        #expect(TrackerImport.rankTier("Divine 3") == 73)
        #expect(TrackerImport.rankTier("Immortal") == 80)
        #expect(TrackerImport.rankTier("Unknown") == nil)
    }

    @Test func fileWithoutTrackerNameIsRejected() {
        let text = "Date,Match,Hero,Result,Rating,What happened,Next match,Data\n"
        #expect(throws: TrackerImportError.unknownTracker("export.csv")) {
            try TrackerImport.parse(files: [("export.csv", text)], accountID: 1, importedAt: .now)
        }
        #expect(throws: TrackerImportError.unrecognisedFile("x.csv")) {
            try TrackerImport.parse(files: [("x.csv", "a,b\n1,2\n")], accountID: 1, importedAt: .now)
        }
    }

    // MARK: Importer

    @Test func secondImportDuplicatesNothing() throws {
        let data = try parsed()
        let store = InMemoryMatchStore()
        let first = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)
        #expect(first.annotations.inserted == data.annotations.count)
        #expect(first.checkpoints.inserted == 7)
        #expect(first.conduct.inserted == 3)

        let second = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt.addingTimeInterval(60))
        #expect(second.annotations.unchanged == data.annotations.count)
        #expect(second.checkpoints.unchanged == 7)
        #expect(second.conduct.unchanged == 3)
        #expect(store.annotations.count == data.annotations.count)
        #expect(store.checkpoints.count == 7)
        #expect(store.conduct.count == 3)
    }

    @Test func changedSheetUpdatesAndManualEditsWin() throws {
        var data = try parsed()
        let store = InMemoryMatchStore()
        try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)

        // Edited in the app: never overwritten.
        var manual = try #require(try store.annotation(accountID: Self.account, matchID: 9027664217))
        manual.rating = 6
        manual.source = .manual
        try store.save(manual)

        // Changed in the sheet: updated in place.
        let index = try #require(data.annotations.firstIndex { $0.matchID == 8604117112 })
        data.annotations[index].rating = 8.5
        data.checkpoints[0].mmr = 506

        let report = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)
        #expect(report.annotations.updated == 1)
        #expect(report.annotations.keptManual == 1)
        #expect(report.checkpoints.updated == 1)
        #expect(try store.annotation(accountID: Self.account, matchID: 8604117112)?.rating == 8.5)
        #expect(try store.annotation(accountID: Self.account, matchID: 9027664217)?.rating == 6)
        #expect(store.checkpoints.count == 7)
    }

    // MARK: Parity

    private func row(_ id: Int64, heroID: Int = 1, win: Bool?) -> PlayerMatch {
        PlayerMatch(
            accountID: Self.account, matchID: id, startTime: .now, duration: 1500,
            gameModeID: 23, lobbyTypeID: 0, heroID: heroID, playerSlot: 0, didWin: win,
            kills: 0, deaths: 0, assists: 0, fetchedAt: .now
        )
    }

    @Test func parityPerSeason() throws {
        let data = try parsed()
        let turbo = data.tracked(.turbo)
        let rows = turbo.map { row($0.matchID, win: $0.didWin) }
        let report = TrackerParity.compare(tracked: turbo, rows: rows, seasonTotals: data.seasonTotals)
        #expect(report.lines.map(\.season) == ["Autumn 2025", "Winter 2025", "Autumn 2026"])
        let everyLineMatches = report.lines.allSatisfy { $0.matches }
        #expect(everyLineMatches)
        #expect(report.allMatch)
        #expect(report.lines[0].sheetGames == 2 && report.lines[0].sheetWins == 1)
        #expect(report.lines[0].seasonsTabGames == 2)
    }

    @Test func parityReportsMissingAndDifferentMatches() throws {
        let data = try parsed()
        let turbo = data.tracked(.turbo)
        // First match missing, second has the wrong result, third the wrong hero.
        let rows = [
            row(turbo[1].matchID, win: true),
            row(turbo[2].matchID, heroID: 2, win: turbo[2].didWin),
        ]
        let report = TrackerParity.compare(tracked: Array(turbo.prefix(3)), rows: rows) { $0 == 2 ? "Axe" : nil }
        #expect(!report.allMatch)
        #expect(report.mismatches.contains(.init(matchID: turbo[0].matchID, tracker: .turbo, difference: .missing)))
        #expect(report.mismatches.contains(.init(matchID: turbo[1].matchID, tracker: .turbo, difference: .result(sheet: false, app: true))))
        #expect(report.mismatches.contains(.init(matchID: turbo[2].matchID, tracker: .turbo, difference: .hero(sheet: "Lich", app: "Axe"))))
    }

    // MARK: Backfill

    /// Serves a match list and one detail fixture; `limited` answers 429.
    private final class Server: @unchecked Sendable {
        var routes: [String: Data] = [:]
        var limited: Set<String> = []
        var requests: [String] = []

        var client: OpenDotaClient {
            OpenDotaClient { [self] request in
                let path = request.url!.path.replacingOccurrences(of: "/api/", with: "")
                requests.append(path)
                let status = limited.contains(path) ? 429 : (routes[path] == nil ? 404 : 200)
                return (routes[path] ?? Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
        }
    }

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    @Test func backfillStoresSummariesAndDetailsAndResumes() async throws {
        let server = Server()
        let detailID: Int64 = 9141245212
        let list = """
        [{"match_id":\(detailID),"player_slot":0,"radiant_win":true,"hero_id":1,"start_time":1765000000,"duration":1500,"game_mode":23,"lobby_type":0,"kills":1,"deaths":2,"assists":3},
         {"match_id":123,"player_slot":0,"radiant_win":true,"hero_id":1,"start_time":1765000000,"duration":1500,"game_mode":23,"lobby_type":0,"kills":1,"deaths":2,"assists":3}]
        """
        server.routes["players/\(Self.account)/matches"] = Data(list.utf8)
        server.routes["matches/\(detailID)"] = try fixture("\(detailID).match")
        let store = InMemoryMatchStore()
        let repository = MatchRepository(store: store, client: server.client, now: { Self.importedAt }, patchID: { _ in 1 })
        let backfill = TrackerBackfill(
            repository: repository, accountID: Self.account, trackedIDs: [detailID, 555],
            sleep: { _ in }, now: { Self.importedAt }
        )

        // Only tracked matches are kept from the list.
        #expect(try await backfill.fetchSummaries(since: Self.importedAt.addingTimeInterval(-86_400 * 30)) == 1)
        #expect(backfill.summaryCount() == 1)
        #expect(server.requests.last == "players/\(Self.account)/matches")

        var last: TrackerBackfill.Progress?
        let outcome = await backfill.run { last = $0 }
        #expect(outcome == .finished)
        #expect(last?.done == 1)
        #expect(last?.failed.keys.contains(555) == true)
        #expect(try store.match(id: detailID) != nil)

        // Resume: only the match OpenDota didn't have is left.
        #expect(backfill.pendingIDs() == [555])
    }

    @Test func backfillBacksOffThenStopsWhenRateLimited() async throws {
        let server = Server()
        server.limited = ["matches/1"]
        final class Sleeps: @unchecked Sendable { var values: [Duration] = [] }
        let sleeps = Sleeps()
        let repository = MatchRepository(store: InMemoryMatchStore(), client: server.client, now: { Self.importedAt }, patchID: { _ in 1 })
        let backfill = TrackerBackfill(
            repository: repository, accountID: Self.account, trackedIDs: [1, 2],
            backoffs: [.seconds(1), .seconds(2)],
            sleep: { sleeps.values.append($0) }
        )
        let outcome = await backfill.run { _ in }
        #expect(outcome == .rateLimited)
        #expect(sleeps.values == [.seconds(1), .seconds(2)])
        #expect(server.requests == ["matches/1", "matches/1", "matches/1"])
    }
}
#endif
