#if DEBUG
import Foundation

/// Downloads OpenDota data for every tracked match (task 003, design §6.1).
///
/// Two steps:
/// 1. `fetchSummaries` makes one `/players/{id}/matches` call and stores a
///    summary row for every tracked match (hero, result, KDA, mode, time), so
///    the match list and the parity check work right away.
/// 2. `run` downloads each tracked match's full details that the store doesn't
///    have yet, one request at a time with a pause between them, backing off
///    when OpenDota says to slow down (HTTP 429).
///
/// Resumable by design: what is left is worked out from the store each time
/// (tracked matches without a stored copy), so stopping, quitting the app or
/// a failed request loses nothing.
///
/// OpenDota's free tier allows about 60 requests a minute and 2,000 a day
/// (docs/caching-plan.md). The default pace, one request every 1.5 s, keeps
/// well under the minute limit; ~825 matches take about 20 minutes.
/// A shared pacer for every OpenDota call is caching-plan phase C4; this
/// one only paces itself.
@MainActor
public final class TrackerBackfill {
    public struct Progress: Sendable, Hashable {
        public var total: Int
        public var done: Int
        public var failed: [Int64: String]
        public var waitingUntil: Date?
        public var current: Int64?

        public var remaining: Int { total - done - failed.count }
    }

    public enum Outcome: Sendable, Hashable {
        case finished
        case cancelled
        /// OpenDota kept answering 429 after the back-offs (likely the daily cap).
        case rateLimited
    }

    public let repository: MatchRepository
    public let accountID: Int64
    public let trackedIDs: [Int64]
    private let pause: Duration
    private let backoffs: [Duration]
    private let sleep: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> Date

    public init(
        repository: MatchRepository,
        accountID: Int64,
        trackedIDs: [Int64],
        pause: Duration = .milliseconds(1500),
        backoffs: [Duration] = [.seconds(60), .seconds(120), .seconds(300)],
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.repository = repository
        self.accountID = accountID
        self.trackedIDs = trackedIDs
        self.pause = pause
        self.backoffs = backoffs
        self.sleep = sleep
        self.now = now
    }

    /// Tracked matches whose full details aren't stored yet, oldest first
    /// (match ids grow with time).
    public func pendingIDs() -> [Int64] {
        trackedIDs.sorted().filter { id in
            (try? repository.store.match(id: id)) == nil
        }
    }

    /// Tracked matches with a summary row in the store.
    public func summaryCount() -> Int {
        let rows = (try? repository.store.playerMatches(accountID: accountID, limit: nil)) ?? []
        let tracked = Set(trackedIDs)
        return rows.reduce(0) { $0 + (tracked.contains($1.matchID) ? 1 : 0) }
    }

    /// One call: stores summary rows for every tracked match OpenDota lists
    /// since `since`. Returns how many tracked matches it found; untracked
    /// matches in the answer are not stored.
    @discardableResult
    public func fetchSummaries(since: Date) async throws -> Int {
        let days = max(1, Int(now().timeIntervalSince(since) / 86_400) + 2)
        let tracked = Set(trackedIDs)
        let rows = try await repository.client.playerMatches(accountID: accountID, days: days, fetchedAt: now())
            .filter { tracked.contains($0.matchID) }
            .map { row in
                var row = row
                row.patchID = row.patchID ?? GameData.bundled.patch(at: row.startTime)?.id
                return row
            }
        try repository.store.save(rows)
        return rows.count
    }

    /// Downloads every pending match's details. `progress` is called before
    /// and after each request.
    public func run(progress: (Progress) -> Void) async -> Outcome {
        let pending = pendingIDs()
        var state = Progress(total: pending.count, done: 0, failed: [:])
        progress(state)
        for (index, id) in pending.enumerated() {
            if Task.isCancelled { return .cancelled }
            state.current = id
            progress(state)
            var attempt = 0
            while true {
                do {
                    try await repository.fetchMatch(id: id, accountID: accountID)
                    state.done += 1
                    break
                } catch OpenDotaError.httpStatus(429) {
                    guard attempt < backoffs.count else {
                        state.current = nil
                        progress(state)
                        return .rateLimited
                    }
                    state.waitingUntil = now().addingTimeInterval(Double(backoffs[attempt].components.seconds))
                    progress(state)
                    do { try await sleep(backoffs[attempt]) } catch { return .cancelled }
                    state.waitingUntil = nil
                    attempt += 1
                } catch is CancellationError {
                    return .cancelled
                } catch {
                    state.failed[id] = String(describing: error)
                    break
                }
            }
            state.current = nil
            progress(state)
            if index < pending.count - 1 {
                do { try await sleep(pause) } catch { return .cancelled }
            }
        }
        return .finished
    }
}
#endif
