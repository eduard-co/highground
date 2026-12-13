import Foundation
import HighgroundCore
import Observation

/// Loads one match from OpenDota (`GET /matches/{id}`) for the match screen.
@Observable
final class MatchDetailModel {
    enum State {
        case loading
        case loaded(MatchDetail)
        case failed(String)
    }

    private(set) var state: State = .loading

    let matchID: Int64
    /// The account to highlight in the scoreboard.
    let accountID: Int64?
    private let client: OpenDotaClient

    init(matchID: Int64, accountID: Int64? = AppConfig.pinnedAccountID, client: OpenDotaClient = OpenDotaClient()) {
        self.matchID = matchID
        self.accountID = accountID
        self.client = client
    }

    func load() async {
        if case .loaded = state {} else { state = .loading }
        do {
            state = .loaded(try await client.match(id: matchID))
        } catch is CancellationError {
            // The screen went away; keep whatever is shown.
        } catch {
            if case .loaded = state { return } // keep the match on a failed refresh
            state = .failed(error.localizedDescription)
        }
    }
}
