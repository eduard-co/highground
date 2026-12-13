import Foundation

/// Requests an OpenDota parse for a match and waits until the parsed match
/// is available: request → poll the job → re-fetch the match until it reports
/// parsed. Polls every `pollInterval` (12 calls a minute at 5 s, well inside
/// OpenDota's ~60/minute) and gives up after `timeout`.
public struct MatchParser: Sendable {
    public typealias Sleep = @Sendable (Duration) async throws -> Void

    public enum Failure: Error, Equatable {
        /// The job ended but the match still isn't parsed. Usually the replay
        /// is no longer available (Valve keeps replays for about two weeks).
        case notParsed
        /// Still not parsed after `timeout`; OpenDota may be busy.
        case timedOut
    }

    public let client: OpenDotaClient
    public var pollInterval: Duration
    public var timeout: Duration
    /// After the job finishes, how many times to re-fetch the match before
    /// deciding the parse didn't work (results can lag the job by a moment).
    public var matchChecks: Int
    private let sleep: Sleep

    public init(
        client: OpenDotaClient,
        pollInterval: Duration = .seconds(5),
        timeout: Duration = .seconds(300),
        matchChecks: Int = 3,
        sleep: @escaping Sleep = { try await Task.sleep(for: $0) }
    ) {
        self.client = client
        self.pollInterval = pollInterval
        self.timeout = timeout
        self.matchChecks = matchChecks
        self.sleep = sleep
    }

    /// Returns the parsed match. Throws `Failure`, `OpenDotaError`, network
    /// errors, or `CancellationError` if the calling task is cancelled.
    public func parse(matchID: Int64) async throws -> MatchDetail {
        try await parseResponse(matchID: matchID).detail
    }

    /// Like `parse(matchID:)`, keeping the response body for the match store.
    public func parseResponse(matchID: Int64) async throws -> MatchResponse {
        let job = try await client.requestParse(matchID: matchID)
        var waited = Duration.zero

        while try await client.parseJobIsPending(job) {
            guard waited < timeout else { throw Failure.timedOut }
            try await sleep(pollInterval)
            waited += pollInterval
        }

        for attempt in 0..<max(matchChecks, 1) {
            if attempt > 0 { try await sleep(pollInterval) }
            let response = try await client.matchResponse(id: matchID)
            if response.detail.isParsed { return response }
        }
        throw Failure.notParsed
    }
}
