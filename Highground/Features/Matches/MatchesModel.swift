import Foundation
import HighgroundCore
import Observation

/// Loads the player's profile, recent matches and hero names from OpenDota.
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
    private(set) var heroes: [Int: Hero] = [:]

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
            async let heroes = client.heroes()
            (self.player, self.matches, self.heroes) = try await (player, matches, heroes)
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func heroName(for match: Match) -> String {
        heroes[match.heroID]?.localizedName ?? "Hero \(match.heroID)"
    }
}
