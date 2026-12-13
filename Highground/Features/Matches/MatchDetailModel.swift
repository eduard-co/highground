import Foundation
import HighgroundCore
import Observation

/// One match for the match screen. Shows the stored copy straight away (it
/// opens with no network), refreshes it from OpenDota while it can still
/// change, and can ask OpenDota to parse it. Everything goes through the
/// `MatchRepository`, which stores what it downloads.
@Observable
final class MatchDetailModel {
    enum State {
        case loading
        case loaded(MatchDetail)
        case failed(String)
    }

    /// A parse request from this screen. Whether the match is already parsed
    /// comes from `MatchDetail.isParsed`.
    enum ParseRequestState: Equatable {
        case idle
        case parsing
        case failed(String)
    }

    private(set) var state: State = .loading
    private(set) var parseRequest: ParseRequestState = .idle

    let matchID: Int64
    /// The account to highlight in the scoreboard.
    let accountID: Int64?
    private let repository: MatchRepository
    private var parseTask: Task<Void, Never>?

    init(
        matchID: Int64,
        repository: MatchRepository,
        accountID: Int64? = AppConfig.pinnedAccountID
    ) {
        self.matchID = matchID
        self.repository = repository
        self.accountID = accountID
    }

    func load() async {
        if case .loaded = state {
        } else if let stored = repository.storedMatch(id: matchID) {
            state = .loaded(stored)
        } else {
            state = .loading
        }
        // A parsed match with a result never changes, so it isn't fetched again.
        guard repository.needsRefresh(matchID: matchID) else { return }
        do {
            state = .loaded(try await repository.fetchMatch(id: matchID, accountID: accountID))
        } catch is CancellationError {
            // The screen went away; keep whatever is shown.
        } catch {
            if case .loaded = state { return } // keep the match on a failed refresh
            state = .failed(error.localizedDescription)
        }
    }

    /// Asks OpenDota to parse the match, waits for it, then shows the parsed
    /// match. Waiting stops if the screen closes (`cancelParse()`); the
    /// request itself stays queued at OpenDota.
    func requestParse() {
        guard parseRequest != .parsing else { return }
        parseRequest = .parsing
        parseTask = Task { [weak self, repository, matchID, accountID] in
            do {
                let parsed = try await repository.parseMatch(id: matchID, accountID: accountID)
                self?.state = .loaded(parsed)
                self?.parseRequest = .idle
            } catch is CancellationError {
                self?.parseRequest = .idle
            } catch {
                self?.parseRequest = .failed(Self.message(for: error))
            }
        }
    }

    func cancelParse() {
        parseTask?.cancel()
        parseTask = nil
    }

    static func message(for error: Error) -> String {
        switch error {
        case MatchParser.Failure.notParsed:
            "OpenDota couldn't parse this match. Replays are only kept for about two weeks."
        case MatchParser.Failure.timedOut:
            "OpenDota is taking longer than usual. Try again in a few minutes."
        case OpenDotaError.parseRequestRejected:
            "OpenDota didn't accept the parse request."
        case OpenDotaError.httpStatus(429):
            "OpenDota's rate limit was reached. Wait a minute and try again."
        default:
            error.localizedDescription
        }
    }
}
