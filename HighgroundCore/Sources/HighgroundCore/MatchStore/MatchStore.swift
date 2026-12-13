import Foundation

/// Where downloaded matches and the player's own notes are kept. The app backs
/// it with SwiftData (synced through the user's iCloud when that is on); tests
/// and previews use `InMemoryMatchStore`; an Android port would use Room.
///
/// Implementations may hold duplicate copies (see `CachePolicy`): reads return
/// the best copy, saves update it, and `removeDuplicates()` cleans up.
@MainActor
public protocol MatchStore: AnyObject {
    /// The best stored copy of a match.
    func match(id: Int64) throws -> StoredMatch?
    /// Stores a download, unless the stored copy is better
    /// (`CachePolicy.shouldReplace`).
    func save(_ match: StoredMatch) throws
    func markParseRequested(matchID: Int64, at date: Date) throws

    /// The account's rows, newest first.
    func playerMatches(accountID: Int64, limit: Int?) throws -> [PlayerMatch]
    /// Inserts or merges rows by account × match (`PlayerMatch.merging`).
    func save(_ playerMatches: [PlayerMatch]) throws

    func annotation(accountID: Int64, matchID: Int64) throws -> MatchAnnotation?
    /// Inserts or replaces by account × match.
    func save(_ annotation: MatchAnnotation) throws

    /// Oldest first; undated ones first.
    func mmrCheckpoints(accountID: Int64) throws -> [MMRCheckpoint]
    /// Inserts or replaces by id.
    func save(_ checkpoint: MMRCheckpoint) throws

    /// Oldest first; undated ones first.
    func conductSummaries(accountID: Int64) throws -> [ConductSummary]
    /// Inserts or replaces by id.
    func save(_ summary: ConductSummary) throws

    /// Oldest first.
    func profileSnapshots(accountID: Int64) throws -> [ProfileSnapshot]
    func save(_ snapshot: ProfileSnapshot) throws

    /// Deletes duplicate copies of matches, rows and annotations, keeping the
    /// best (merged) one. Returns how many records were removed.
    @discardableResult
    func removeDuplicates() throws -> Int
}

/// Sort helpers shared by stores.
extension MatchStore {
    public static func undatedFirst(_ lhs: Date?, _ rhs: Date?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): false
        case (nil, _): true
        case (_, nil): false
        case let (l?, r?): l < r
        }
    }
}

/// A match store in memory, for tests and previews. It keeps duplicate copies
/// the way the synced store can, so dedup behaves the same.
@MainActor
public final class InMemoryMatchStore: MatchStore {
    public private(set) var matches: [StoredMatch] = []
    public private(set) var rows: [PlayerMatch] = []
    public private(set) var annotations: [MatchAnnotation] = []
    public private(set) var checkpoints: [MMRCheckpoint] = []
    public private(set) var conduct: [ConductSummary] = []
    public private(set) var snapshots: [ProfileSnapshot] = []

    public init() {}

    /// Adds a copy without any merging, as a second device's sync would.
    public func insertCopy(_ match: StoredMatch) { matches.append(match) }
    public func insertCopy(_ row: PlayerMatch) { rows.append(row) }
    public func insertCopy(_ annotation: MatchAnnotation) { annotations.append(annotation) }

    public func match(id: Int64) throws -> StoredMatch? {
        CachePolicy.bestCopy(of: matches.filter { $0.matchID == id })
    }

    public func save(_ match: StoredMatch) throws {
        let copies = matches.indices.filter { matches[$0].matchID == match.matchID }
        guard let best = CachePolicy.bestIndex(of: copies.map { matches[$0] }).map({ copies[$0] }) else {
            matches.append(match)
            return
        }
        guard CachePolicy.shouldReplace(matches[best], with: match) else { return }
        var updated = match
        updated.parseRequestedAt = match.parseRequestedAt ?? matches[best].parseRequestedAt
        matches[best] = updated
    }

    public func markParseRequested(matchID: Int64, at date: Date) throws {
        for index in matches.indices where matches[index].matchID == matchID {
            matches[index].parseRequestedAt = date
        }
    }

    public func playerMatches(accountID: Int64, limit: Int?) throws -> [PlayerMatch] {
        let grouped = Dictionary(grouping: rows.filter { $0.accountID == accountID }, by: \.matchID)
        let merged = grouped.values.compactMap(CachePolicy.merge).sorted { $0.startTime > $1.startTime }
        return limit.map { Array(merged.prefix($0)) } ?? merged
    }

    public func save(_ playerMatches: [PlayerMatch]) throws {
        for row in playerMatches {
            if let index = rows.firstIndex(where: { $0.id == row.id }) {
                rows[index] = rows[index].merging(row)
            } else {
                rows.append(row)
            }
        }
    }

    public func annotation(accountID: Int64, matchID: Int64) throws -> MatchAnnotation? {
        CachePolicy.latest(annotations.filter { $0.accountID == accountID && $0.matchID == matchID })
    }

    public func save(_ annotation: MatchAnnotation) throws {
        annotations.removeAll { $0.id == annotation.id }
        annotations.append(annotation)
    }

    public func mmrCheckpoints(accountID: Int64) throws -> [MMRCheckpoint] {
        checkpoints.filter { $0.accountID == accountID }.sorted { Self.undatedFirst($0.date, $1.date) }
    }

    public func save(_ checkpoint: MMRCheckpoint) throws {
        checkpoints.removeAll { $0.id == checkpoint.id }
        checkpoints.append(checkpoint)
    }

    public func conductSummaries(accountID: Int64) throws -> [ConductSummary] {
        conduct.filter { $0.accountID == accountID }.sorted { Self.undatedFirst($0.summaryDate, $1.summaryDate) }
    }

    public func save(_ summary: ConductSummary) throws {
        conduct.removeAll { $0.id == summary.id }
        conduct.append(summary)
    }

    public func profileSnapshots(accountID: Int64) throws -> [ProfileSnapshot] {
        snapshots.filter { $0.accountID == accountID }.sorted { $0.fetchedAt < $1.fetchedAt }
    }

    public func save(_ snapshot: ProfileSnapshot) throws {
        snapshots.append(snapshot)
    }

    public func removeDuplicates() throws -> Int {
        let before = matches.count + rows.count + annotations.count
        matches = Dictionary(grouping: matches, by: \.matchID).values.compactMap(CachePolicy.bestCopy)
        rows = Dictionary(grouping: rows, by: \.id).values.compactMap(CachePolicy.merge)
        annotations = Dictionary(grouping: annotations, by: \.id).values.compactMap(CachePolicy.latest)
        return before - (matches.count + rows.count + annotations.count)
    }
}
