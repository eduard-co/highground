import Foundation
import HighgroundCore
import SwiftData

/// The app's `MatchStore`: the `Matches` SwiftData store, kept forever and
/// synced through the user's private iCloud when `MatchStoreSync` is on.
///
/// The store can hold duplicate copies (two devices downloading the same match
/// before syncing). Reads pick the best copy with `CachePolicy`; saves update
/// it; `removeDuplicates()` deletes the rest.
@MainActor
final class SwiftDataMatchStore: MatchStore {
    /// Held so the context stays valid: a `ModelContext` doesn't keep its
    /// container alive.
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    // MARK: Matches

    func match(id: Int64) throws -> StoredMatch? {
        try bestRecord(matchID: id)?.value
    }

    func save(_ match: StoredMatch) throws {
        if let record = try bestRecord(matchID: match.matchID) {
            if let current = record.value, !CachePolicy.shouldReplace(current, with: match) { return }
            record.update(from: match)
        } else {
            context.insert(StoredMatchRecord(match))
        }
        try context.save()
    }

    func markParseRequested(matchID: Int64, at date: Date) throws {
        for record in try records(matchID: matchID) { record.parseRequestedAt = date }
        try context.save()
    }

    private func records(matchID: Int64) throws -> [StoredMatchRecord] {
        try context.fetch(FetchDescriptor(predicate: #Predicate<StoredMatchRecord> { $0.matchID == matchID }))
    }

    private func bestRecord(matchID: Int64) throws -> StoredMatchRecord? {
        let records = try records(matchID: matchID)
        // A record whose JSON can't be read loses to any readable one.
        let readable = records.compactMap { record in record.value.map { (record, $0) } }
        guard let index = CachePolicy.bestIndex(of: readable.map(\.1)) else { return records.first }
        return readable[index].0
    }

    // MARK: Match rows

    func playerMatches(accountID: Int64, limit: Int?) throws -> [PlayerMatch] {
        let descriptor = FetchDescriptor(
            predicate: #Predicate<PlayerMatchRecord> { $0.accountID == accountID },
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        // Duplicates are rare, so merge in memory rather than limit the fetch.
        var seen: [Int64: Int] = [:]
        var rows: [PlayerMatch] = []
        for record in try context.fetch(descriptor) {
            let row = record.value
            if let index = seen[row.matchID] {
                rows[index] = CachePolicy.merge([rows[index], row])!
            } else {
                seen[row.matchID] = rows.count
                rows.append(row)
            }
        }
        return limit.map { Array(rows.prefix($0)) } ?? rows
    }

    func save(_ playerMatches: [PlayerMatch]) throws {
        for row in playerMatches {
            let accountID = row.accountID, matchID = row.matchID
            let existing = try context.fetch(FetchDescriptor(
                predicate: #Predicate<PlayerMatchRecord> { $0.accountID == accountID && $0.matchID == matchID }
            ))
            if let record = existing.first {
                let merged = CachePolicy.merge(existing.map(\.value))!.merging(row)
                record.update(from: merged)
            } else {
                context.insert(PlayerMatchRecord(row))
            }
        }
        try context.save()
    }

    // MARK: Annotations

    func annotation(accountID: Int64, matchID: Int64) throws -> MatchAnnotation? {
        CachePolicy.latest(try annotationRecords(accountID: accountID, matchID: matchID).map(\.value))
    }

    func save(_ annotation: MatchAnnotation) throws {
        let existing = try annotationRecords(accountID: annotation.accountID, matchID: annotation.matchID)
        if let record = existing.first {
            record.update(from: annotation)
        } else {
            context.insert(MatchAnnotationRecord(annotation))
        }
        try context.save()
    }

    private func annotationRecords(accountID: Int64, matchID: Int64) throws -> [MatchAnnotationRecord] {
        try context.fetch(FetchDescriptor(
            predicate: #Predicate<MatchAnnotationRecord> { $0.accountID == accountID && $0.matchID == matchID },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        ))
    }

    // MARK: MMR, conduct, profile

    func mmrCheckpoints(accountID: Int64) throws -> [MMRCheckpoint] {
        try context.fetch(FetchDescriptor(predicate: #Predicate<MMRCheckpointRecord> { $0.accountID == accountID }))
            .map(\.value)
            .sorted { Self.undatedFirst($0.date, $1.date) }
    }

    func save(_ checkpoint: MMRCheckpoint) throws {
        let id = checkpoint.id
        if let record = try context.fetch(FetchDescriptor(predicate: #Predicate<MMRCheckpointRecord> { $0.id == id })).first {
            record.update(from: checkpoint)
        } else {
            context.insert(MMRCheckpointRecord(checkpoint))
        }
        try context.save()
    }

    func conductSummaries(accountID: Int64) throws -> [ConductSummary] {
        try context.fetch(FetchDescriptor(predicate: #Predicate<ConductSummaryRecord> { $0.accountID == accountID }))
            .map(\.value)
            .sorted { Self.undatedFirst($0.summaryDate, $1.summaryDate) }
    }

    func save(_ summary: ConductSummary) throws {
        let id = summary.id
        if let record = try context.fetch(FetchDescriptor(predicate: #Predicate<ConductSummaryRecord> { $0.id == id })).first {
            record.update(from: summary)
        } else {
            context.insert(ConductSummaryRecord(summary))
        }
        try context.save()
    }

    func profileSnapshots(accountID: Int64) throws -> [ProfileSnapshot] {
        try context.fetch(FetchDescriptor(
            predicate: #Predicate<ProfileSnapshotRecord> { $0.accountID == accountID },
            sortBy: [SortDescriptor(\.fetchedAt)]
        )).map(\.value)
    }

    func save(_ snapshot: ProfileSnapshot) throws {
        context.insert(ProfileSnapshotRecord(snapshot))
        try context.save()
    }

    // MARK: Dedup

    func removeDuplicates() throws -> Int {
        var removed = 0

        let matches = Dictionary(grouping: try context.fetch(FetchDescriptor<StoredMatchRecord>()), by: \.matchID)
        for copies in matches.values where copies.count > 1 {
            let keep = try bestRecord(matchID: copies[0].matchID)
            for copy in copies where copy !== keep {
                context.delete(copy)
                removed += 1
            }
        }

        let rows = Dictionary(grouping: try context.fetch(FetchDescriptor<PlayerMatchRecord>())) {
            PlayerMatch.ID(accountID: $0.accountID, matchID: $0.matchID)
        }
        for copies in rows.values where copies.count > 1 {
            copies[0].update(from: CachePolicy.merge(copies.map(\.value))!)
            for copy in copies.dropFirst() {
                context.delete(copy)
                removed += 1
            }
        }

        let annotations = Dictionary(grouping: try context.fetch(FetchDescriptor<MatchAnnotationRecord>())) {
            PlayerMatch.ID(accountID: $0.accountID, matchID: $0.matchID)
        }
        for copies in annotations.values where copies.count > 1 {
            let keep = copies.max { $0.updatedAt < $1.updatedAt }
            for copy in copies where copy !== keep {
                context.delete(copy)
                removed += 1
            }
        }

        if removed > 0 { try context.save() }
        return removed
    }
}
