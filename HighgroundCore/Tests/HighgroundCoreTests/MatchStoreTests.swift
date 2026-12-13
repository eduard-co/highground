import Foundation
import Testing
@testable import HighgroundCore

/// The match store rules (CachePolicy), the in-memory store and the
/// repository's store-first flow, using real OpenDota fixtures.
@MainActor
@Suite struct MatchStoreTests {
    static let account: Int64 = 47868590
    static let unparsedID: Int64 = 9141245212
    static let parsedID: Int64 = 9140669722

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    private func response(_ id: Int64) throws -> MatchResponse {
        let data = try fixture("\(id).match")
        return MatchResponse(detail: try MatchDetail(openDotaJSON: data), rawJSON: data)
    }

    private func stored(_ id: Int64, parsed: Bool? = nil, fetchedAt: Date) throws -> StoredMatch {
        var match = StoredMatch(response: try response(id), fetchedAt: fetchedAt)
        if let parsed { match.isParsed = parsed }
        return match
    }

    /// Serves fixtures by path; `offline` makes every request fail.
    private final class Server: @unchecked Sendable {
        var offline = false
        var routes: [String: Data] = [:]
        var requests: [String] = []

        var client: OpenDotaClient {
            OpenDotaClient { [self] request in
                let path = request.url!.path.replacingOccurrences(of: "/api/", with: "")
                requests.append(path)
                if offline { throw URLError(.notConnectedToInternet) }
                guard let data = routes[path] else {
                    return (Data(), HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!)
                }
                return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }
    }

    private func repository(_ server: Server, store: InMemoryMatchStore = InMemoryMatchStore()) -> MatchRepository {
        MatchRepository(store: store, client: server.client, now: { Date(timeIntervalSince1970: 2_000_000_000) }, patchID: { _ in 99 })
    }

    // MARK: CachePolicy

    @Test func parsedCopyBeatsNewerUnparsed() throws {
        let parsed = try stored(Self.parsedID, parsed: true, fetchedAt: Date(timeIntervalSince1970: 1))
        let newer = try stored(Self.parsedID, parsed: false, fetchedAt: Date(timeIntervalSince1970: 2))
        #expect(CachePolicy.bestCopy(of: [newer, parsed]) == parsed)
        #expect(!CachePolicy.shouldReplace(parsed, with: newer))
        #expect(CachePolicy.shouldReplace(newer, with: parsed))
    }

    @Test func newestCopyWinsWhenBothParsed() throws {
        let old = try stored(Self.parsedID, fetchedAt: Date(timeIntervalSince1970: 1))
        let new = try stored(Self.parsedID, fetchedAt: Date(timeIntervalSince1970: 2))
        #expect(CachePolicy.bestCopy(of: [old, new]) == new)
        #expect(CachePolicy.bestCopy(of: []) == nil)
    }

    @Test func refreshOnlyWhenSomethingCanChange() throws {
        #expect(CachePolicy.needsRefresh(nil))
        #expect(CachePolicy.needsRefresh(try stored(Self.unparsedID, fetchedAt: .now)))
        #expect(!CachePolicy.needsRefresh(try stored(Self.parsedID, fetchedAt: .now)))
    }

    @Test func mergingKeepsFieldsTheSummaryLacks() throws {
        let detail = try response(Self.parsedID).detail
        let full = try #require(PlayerMatch(detail: detail, accountID: Self.account, fetchedAt: Date(timeIntervalSince1970: 1)))
        var summary = full
        summary.netWorth = nil
        summary.teamKills = nil
        summary.isParsed = false
        summary.averageRank = 43
        summary.fetchedAt = Date(timeIntervalSince1970: 2)

        let merged = full.merging(summary)
        #expect(merged.netWorth == full.netWorth)
        #expect(merged.teamKills == full.teamKills)
        #expect(merged.averageRank == 43)
        #expect(merged.isParsed)
        #expect(merged.fetchedAt == Date(timeIntervalSince1970: 2))
        #expect(CachePolicy.merge([summary, full]) == merged)
    }

    // MARK: Records

    @Test func playerMatchFromDetail() throws {
        let detail = try response(Self.parsedID).detail
        let row = try #require(PlayerMatch(detail: detail, accountID: Self.account, fetchedAt: .now, patchID: 1))
        let player = try #require(detail.player(accountID: Self.account))
        #expect(row.heroID == player.heroID)
        #expect(row.playerSlot == player.slot)
        #expect(row.teamKills == detail.score(of: player.team))
        #expect(row.didWin == detail.didWin(player.team))
        #expect(row.patchID == detail.patchID) // the match's own patch beats the fallback
        #expect(row.isParsed)
        #expect(PlayerMatch(detail: detail, accountID: 1, fetchedAt: .now) == nil)
    }

    @Test func storedMatchDecodesItsRawJSON() throws {
        let match = try stored(Self.unparsedID, fetchedAt: .now)
        #expect(try match.detail() == response(Self.unparsedID).detail)
        #expect(match.patchID == 61)
        #expect(!match.isParsed)
    }

    // MARK: In-memory store

    @Test func dedupKeepsBestCopies() throws {
        let store = InMemoryMatchStore()
        let parsed = try stored(Self.parsedID, fetchedAt: Date(timeIntervalSince1970: 1))
        store.insertCopy(parsed)
        store.insertCopy(try stored(Self.parsedID, parsed: false, fetchedAt: Date(timeIntervalSince1970: 5)))
        store.insertCopy(MatchAnnotation(accountID: 1, matchID: 2, rating: 6, updatedAt: Date(timeIntervalSince1970: 1)))
        store.insertCopy(MatchAnnotation(accountID: 1, matchID: 2, rating: 8, updatedAt: Date(timeIntervalSince1970: 2)))

        #expect(try store.match(id: Self.parsedID) == parsed)
        #expect(try store.removeDuplicates() == 2)
        #expect(store.matches == [parsed])
        #expect(try store.annotation(accountID: 1, matchID: 2)?.rating == 8)
        #expect(try store.removeDuplicates() == 0)
    }

    @Test func manualRecordsRoundTrip() throws {
        let store = InMemoryMatchStore()
        let note = MatchAnnotation(accountID: 1, matchID: 2, rating: 7.5, positionOverride: 4,
                                   nextMatchAction: "Ward earlier", isHighlight: true, updatedAt: .now)
        try store.save(note)
        #expect(try store.annotation(accountID: 1, matchID: 2) == note)

        let base = MMRCheckpoint(accountID: 1, date: nil, mmr: 560, label: "Baseline", confidence: .approximate)
        let later = MMRCheckpoint(accountID: 1, date: Date(timeIntervalSince1970: 10), mmr: 610, triggerMatchID: 2)
        try store.save(later)
        try store.save(base)
        #expect(try store.mmrCheckpoints(accountID: 1) == [base, later])

        let conduct = ConductSummary(accountID: 1, summaryDate: .now, windowEndMatchID: 2, matchCount: 15, behaviourScore: 9_800)
        try store.save(conduct)
        var edited = conduct
        edited.commends = 3
        try store.save(edited)
        #expect(try store.conductSummaries(accountID: 1) == [edited])
    }

    // MARK: Repository

    @Test func openedMatchReopensOffline() async throws {
        let server = Server()
        server.routes["matches/\(Self.unparsedID)"] = try fixture("\(Self.unparsedID).match")
        let repository = repository(server)

        #expect(repository.storedMatch(id: Self.unparsedID) == nil)
        let online = try await repository.fetchMatch(id: Self.unparsedID, accountID: Self.account)

        server.offline = true
        #expect(repository.storedMatch(id: Self.unparsedID) == online)
        let row = try #require(repository.storedMatches(accountID: Self.account).first)
        #expect(row.matchID == Self.unparsedID)
        #expect(row.fetchedAt == Date(timeIntervalSince1970: 2_000_000_000))
        await #expect(throws: URLError.self) { try await repository.fetchMatch(id: Self.unparsedID, accountID: Self.account) }
        #expect(repository.storedMatch(id: Self.unparsedID) == online)
    }

    @Test func unparsedDownloadKeepsStoredParsedCopy() async throws {
        let server = Server()
        let store = InMemoryMatchStore()
        let parsed = try stored(Self.parsedID, fetchedAt: .distantPast)
        try store.save(parsed)
        // OpenDota answers with the same match marked unparsed.
        var json = try JSONSerialization.jsonObject(with: fixture("\(Self.parsedID).match")) as! [String: Any]
        json["version"] = nil
        json["od_data"] = nil
        server.routes["matches/\(Self.parsedID)"] = try JSONSerialization.data(withJSONObject: json)

        let shown = try await repository(server, store: store).fetchMatch(id: Self.parsedID, accountID: Self.account)
        #expect(shown.isParsed)
        #expect(try store.match(id: Self.parsedID)?.isParsed == true)
    }

    @Test func recentListIsStoredWithPatch() async throws {
        let server = Server()
        server.routes["players/\(Self.account)/recentMatches"] = try fixture("recentMatches")
        let repository = repository(server)

        let rows = try await repository.fetchRecentMatches(accountID: Self.account)
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { $0.patchID == 99 && $0.accountID == Self.account })
        #expect(rows.map(\.startTime) == rows.map(\.startTime).sorted(by: >))
        #expect(rows.first?.averageRank != nil)

        server.offline = true
        #expect(repository.storedMatches(accountID: Self.account) == rows)
    }

    @Test func profileSnapshotOnlyWhenChanged() async throws {
        let server = Server()
        server.routes["players/\(Self.account)"] = try fixture("player")
        let repository = repository(server)

        _ = try await repository.fetchPlayer(accountID: Self.account)
        _ = try await repository.fetchPlayer(accountID: Self.account)
        let snapshots = try repository.store.profileSnapshots(accountID: Self.account)
        #expect(snapshots.count == 1)
        #expect(repository.storedPlayer(accountID: Self.account)?.rankTier == 21)
    }
}
