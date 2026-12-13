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
    static let bundleFolder = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Highground/DebugData/TrackerHistory")

    private func history() throws -> TrackerHistory {
        try TrackerHistory(url: { Self.bundleFolder.appending(path: "\($0).json") }, importedAt: Self.importedAt)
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
        // Only All Pick, Ranked and Turbo (decision 7).
        let check6 = history.summaryRows.allSatisfy { $0.gameMode != .other || [1, 22].contains($0.gameModeID) }
        #expect(check6)
    }

    @Test func stableIDsRepeat() {
        #expect(TrackerHistory.stableID("a") == TrackerHistory.stableID("a"))
        #expect(TrackerHistory.stableID("a") != TrackerHistory.stableID("b"))
    }

    /// Task 003's parity check on the real data: per tracker and season, the
    /// OpenDota rows give the same games and wins as the sheet's rows and its
    /// Seasons tab, and every match agrees on result and hero.
    @Test func bundledOpenDotaRowsMatchTheSheets() throws {
        let history = try history()
        let report = TrackerParity.compare(
            tracked: history.data.trackedMatches,
            rows: history.summaryRows,
            seasonTotals: history.data.seasonTotals,
            heroName: { GameData.bundled.hero(id: $0)?.localizedName }
        )
        #expect(report.mismatches.isEmpty, "\(report.mismatches.prefix(10))")
        for line in report.lines {
            #expect(line.matches, "\(line)")
            #expect(line.seasonsTabGames != nil, "\(line.tracker) \(line.season) not on the Seasons tab")
        }
    }

    // MARK: Importer

    @Test func secondSeedDuplicatesNothing() throws {
        let data = try history().data
        let store = InMemoryMatchStore()
        let first = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt)
        #expect(first.annotations.inserted == data.annotations.count)
        #expect(first.checkpoints.inserted == data.checkpoints.count)
        #expect(first.conduct.inserted == data.conductSummaries.count)

        let second = try TrackerImporter.apply(data, to: store, accountID: Self.account, now: Self.importedAt.addingTimeInterval(60))
        #expect(second.annotations.unchanged == data.annotations.count)
        #expect(second.checkpoints.unchanged == data.checkpoints.count)
        #expect(second.conduct.unchanged == data.conductSummaries.count)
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

    // MARK: Parity

    private func row(_ id: Int64, heroID: Int = 1, win: Bool?) -> PlayerMatch {
        PlayerMatch(
            accountID: Self.account, matchID: id, startTime: .now, duration: 1500,
            gameModeID: 23, lobbyTypeID: 0, heroID: heroID, playerSlot: 0, didWin: win,
            kills: 0, deaths: 0, assists: 0, fetchedAt: .now
        )
    }

    @Test func parityReportsMissingAndDifferentMatches() throws {
        let turbo = [
            TrackedMatch(matchID: 1, tracker: .turbo, heroName: "Necrophos", didWin: true),
            TrackedMatch(matchID: 2, tracker: .turbo, heroName: "Leshrac", didWin: false),
            TrackedMatch(matchID: 3, tracker: .turbo, heroName: "Lich", didWin: true),
        ]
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
