import Foundation
import HighgroundCore
import Observation

/// Loads the player's profile and recent matches from OpenDota.
/// Hero details come from `HeroCatalog`.
@Observable
final class MatchesModel {
    enum State {
        case noAccount
        case loading
        case loaded
        case failed(String)
    }

    private(set) var state: State
    private(set) var player: Player?
    private(set) var matches: [Match] = []

    let accountID: Int64?
    private let client: OpenDotaClient

    init(accountID: Int64? = AppConfig.pinnedAccountID, client: OpenDotaClient = OpenDotaClient()) {
        self.accountID = accountID
        self.client = client
        self.state = accountID == nil ? .noAccount : .loading
    }

    func load() async {
        guard let accountID else {
            state = .noAccount
            return
        }
        if matches.isEmpty { state = .loading }
        do {
            async let player = client.player(accountID: accountID)
            async let matches = client.recentMatches(accountID: accountID)
            (self.player, self.matches) = try await (player, matches)
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

}
