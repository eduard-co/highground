import Foundation
import Testing
import HighgroundCore
import SwiftData
@testable import Highground

/// The SwiftData match store on an in-memory container: records round-trip,
/// the best copy wins, and dedup cleans up.
@MainActor
struct SwiftDataMatchStoreTests {
    private let container = MatchStoreContainer.make(inMemory: true)
    private var store: SwiftDataMatchStore { SwiftDataMatchStore(container: container) }

    private func storedMatch(parsed: Bool, fetchedAt: Date) -> StoredMatch {
        StoredMatch(
            matchID: 42, startTime: .now, duration: 1800, patchID: 61, gameModeID: 23, lobbyTypeID: 0,
            radiantWin: true, radiantScore: 30, direScore: 20, isParsed: parsed, fetchedAt: fetchedAt,
            rawJSON: Data(#"{"match_id":42,"players":[]}"#.utf8)
        )
    }

    @Test func matchRoundTripsWithCompressedJSON() throws {
        let match = storedMatch(parsed: false, fetchedAt: .now)
        try store.save(match)
        #expect(try store.match(id: 42) == match)
        #expect(try store.match(id: 42)?.detail().id == 42)
    }

    @Test func unparsedDownloadDoesNotReplaceParsed() throws {
        let parsed = storedMatch(parsed: true, fetchedAt: .distantPast)
        try store.save(parsed)
        try store.save(storedMatch(parsed: false, fetchedAt: .now))
        #expect(try store.match(id: 42) == parsed)
    }

    @Test func manualRecordsRoundTrip() throws {
        let note = MatchAnnotation(accountID: 1, matchID: 42, rating: 7.5, nextMatchAction: "Buy wards", updatedAt: .now)
        try store.save(note)
        #expect(try store.annotation(accountID: 1, matchID: 42) == note)

        let checkpoint = MMRCheckpoint(accountID: 1, date: .now, mmr: 610, triggerMatchID: 42, confidence: .reported)
        try store.save(checkpoint)
        #expect(try store.mmrCheckpoints(accountID: 1) == [checkpoint])

        var conduct = ConductSummary(accountID: 1, summaryDate: .now, windowEndMatchID: 42, behaviourScore: 9_500)
        try store.save(conduct)
        conduct.commends = 4
        try store.save(conduct)
        #expect(try store.conductSummaries(accountID: 1) == [conduct])
    }

    @Test func dedupKeepsTheBestCopy() throws {
        let context = container.mainContext
        context.insert(StoredMatchRecord(storedMatch(parsed: true, fetchedAt: .distantPast)))
        context.insert(StoredMatchRecord(storedMatch(parsed: false, fetchedAt: .now)))
        try context.save()

        #expect(try store.removeDuplicates() == 1)
        #expect(try store.match(id: 42)?.isParsed == true)
    }
}
