import Foundation

/// The one place screens get matches from: the store first, then OpenDota,
/// then the store again (docs/caching-plan.md §9). Everything downloaded is
/// kept, so stored matches open with no network.
///
/// Reads from the store never throw: a store error is kept in
/// `lastStoreError` and the screen carries on with what the network gave it.
@MainActor
public final class MatchRepository {
    public let store: any MatchStore
    public let client: OpenDotaClient
    private let parser: MatchParser
    private let now: @Sendable () -> Date
    private let patchID: @Sendable (Date) -> Int?

    /// The last error the store reported, for diagnostics.
    public private(set) var lastStoreError: Error?

    /// - Parameter patchID: The patch live at a date, for matches OpenDota
    ///   sends without one (the recent list never has it).
    public init(
        store: any MatchStore,
        client: OpenDotaClient = OpenDotaClient(),
        parser: MatchParser? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        patchID: @escaping @Sendable (Date) -> Int? = { GameData.bundled.patch(at: $0)?.id }
    ) {
        self.store = store
        self.client = client
        self.parser = parser ?? MatchParser(client: client)
        self.now = now
        self.patchID = patchID
    }

    // MARK: - One match

    /// The stored match, if it was downloaded before.
    public func storedMatch(id: Int64) -> MatchDetail? {
        guard let stored = attempt({ try store.match(id: id) }) ?? nil else { return nil }
        return attempt { try stored.detail() }
    }

    /// Whether OpenDota could have something newer than the stored copy.
    public func needsRefresh(matchID: Int64) -> Bool {
        CachePolicy.needsRefresh(attempt { try store.match(id: matchID) } ?? nil)
    }

    /// Downloads a match and stores it, with `accountID`'s row. Returns the
    /// best copy, so a stored parsed match isn't replaced by an unparsed one.
    @discardableResult
    public func fetchMatch(id: Int64, accountID: Int64?) async throws -> MatchDetail {
        let response = try await client.matchResponse(id: id)
        return keep(response, accountID: accountID)
    }

    /// Asks OpenDota to parse the match, waits for it, and stores the result.
    public func parseMatch(id: Int64, accountID: Int64?) async throws -> MatchDetail {
        attempt { try store.markParseRequested(matchID: id, at: now()) }
        let response = try await parser.parseResponse(matchID: id)
        return keep(response, accountID: accountID)
    }

    private func keep(_ response: MatchResponse, accountID: Int64?) -> MatchDetail {
        let fetchedAt = now()
        let fallbackPatch = patchID(response.detail.startTime)
        attempt { try store.save(StoredMatch(response: response, fetchedAt: fetchedAt, patchID: fallbackPatch)) }
        if let accountID,
           let row = PlayerMatch(detail: response.detail, accountID: accountID, fetchedAt: fetchedAt, patchID: fallbackPatch) {
            attempt { try store.save([row]) }
        }
        if !response.detail.isParsed, let stored = storedMatch(id: response.detail.id), stored.isParsed {
            return stored
        }
        return response.detail
    }

    // MARK: - Match list

    /// Every stored match of the account, newest first.
    public func storedMatches(accountID: Int64, limit: Int? = nil) -> [PlayerMatch] {
        attempt { try store.playerMatches(accountID: accountID, limit: limit) } ?? []
    }

    /// Downloads the recent list, stores it, and returns every stored match
    /// of the account (newest first), so history grows past the last 20.
    @discardableResult
    public func fetchRecentMatches(accountID: Int64) async throws -> [PlayerMatch] {
        let rows = try await client.recentPlayerMatches(accountID: accountID, fetchedAt: now())
            .map { row in
                var row = row
                row.patchID = row.patchID ?? patchID(row.startTime)
                return row
            }
        attempt { try store.save(rows) }
        let stored = storedMatches(accountID: accountID)
        return stored.isEmpty ? rows : stored
    }

    // MARK: - Profile

    /// The last profile seen, without an avatar.
    public func storedPlayer(accountID: Int64) -> Player? {
        (attempt { try store.profileSnapshots(accountID: accountID) } ?? []).last?.player
    }

    /// Downloads the profile and keeps a snapshot when it changed.
    public func fetchPlayer(accountID: Int64) async throws -> Player {
        let player = try await client.player(accountID: accountID)
        let snapshot = ProfileSnapshot(player: player, fetchedAt: now())
        let last = (attempt { try store.profileSnapshots(accountID: accountID) } ?? []).last
        if last.map(snapshot.differs(from:)) ?? true {
            attempt { try store.save(snapshot) }
        }
        return player
    }

    // MARK: - Maintenance

    /// Deletes duplicate copies (run at launch and after iCloud changes arrive).
    @discardableResult
    public func removeDuplicates() -> Int {
        attempt { try store.removeDuplicates() } ?? 0
    }

    private func attempt<T>(_ work: () throws -> T) -> T? {
        do {
            return try work()
        } catch {
            lastStoreError = error
            return nil
        }
    }
}
