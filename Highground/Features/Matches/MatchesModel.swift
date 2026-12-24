import Foundation
import HighgroundCore
import Observation

/// The player's profile and match list. Shows stored matches straight away,
/// then refreshes from OpenDota through the `MatchRepository`; with no
/// connection the stored list stays up. Hero details come from `HeroCatalog`.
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
    /// Every stored match of the account, newest first.
    private(set) var matches: [Match] = []
    /// How many matches the list shows at first, and adds per "Load More".
    static let pageSize = 20
    private var visibleLimit = pageSize
    /// The newest matches, up to where the user has loaded.
    var visibleMatches: ArraySlice<Match> { matches.prefix(visibleLimit) }
    var hasMoreMatches: Bool { matches.count > visibleLimit }

    /// Set when the last refresh failed but stored matches are shown.
    private(set) var refreshError: String?

    let accountID: Int64?
    private let repository: MatchRepository

    init(repository: MatchRepository, accountID: Int64? = AppConfig.pinnedAccountID) {
        self.repository = repository
        self.accountID = accountID
        self.state = accountID == nil ? .noAccount : .loading
    }

    /// Shows the next page of stored matches. They are already on the device,
    /// so this needs no network.
    func showMoreMatches() {
        guard hasMoreMatches else { return }
        visibleLimit += Self.pageSize
    }

    func load() async {
        guard let accountID else {
            state = .noAccount
            return
        }
        if matches.isEmpty {
            matches = repository.storedMatches(accountID: accountID).map(\.match)
            player = player ?? repository.storedPlayer(accountID: accountID)
            state = matches.isEmpty ? .loading : .loaded
        }
        do {
            async let player = repository.fetchPlayer(accountID: accountID)
            async let rows = repository.fetchRecentMatches(accountID: accountID)
            let (fetchedPlayer, fetchedRows) = try await (player, rows)
            self.player = fetchedPlayer
            matches = fetchedRows.map(\.match)
            refreshError = nil
            state = .loaded
        } catch is CancellationError {
            // The screen went away; keep whatever is shown.
        } catch {
            if matches.isEmpty {
                state = .failed(error.localizedDescription)
            } else {
                refreshError = error.localizedDescription
                state = .loaded
            }
        }
    }
}
