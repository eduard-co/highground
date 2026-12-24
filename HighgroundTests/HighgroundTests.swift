import Foundation
import Testing
import HighgroundCore
@testable import Highground

@MainActor
struct HighgroundTests {
    @Test func appTabsCoverThePlan() {
        #expect(AppTab.allCases == [.matches, .heroes, .trends, .coach, .settings])
    }

    @Test func coreIsLinked() {
        #expect(!HighgroundCore.version.isEmpty)
    }
}

@MainActor
struct DebugAccountTests {
    @Test func debugBuildIsPinnedToDevAccount() {
        #if DEBUG
        #expect(AppConfig.pinnedAccountID == 47868590)
        #else
        #expect(AppConfig.pinnedAccountID == nil)
        #endif
    }

    @Test func noAccountMeansNoLoad() async {
        let model = MatchesModel(repository: .inMemory(), accountID: nil)
        await model.load()
        guard case .noAccount = model.state else {
            Issue.record("Expected .noAccount, got \(model.state)")
            return
        }
    }
}

@MainActor
struct MatchListPagingTests {
    @Test func listGrowsTwentyAtATime() async throws {
        let store = InMemoryMatchStore()
        try store.save((1...45).map { id in
            PlayerMatch(
                accountID: 1, matchID: Int64(id), startTime: Date(timeIntervalSince1970: Double(id)),
                duration: 1800, gameModeID: 23, lobbyTypeID: 0, heroID: 1, playerSlot: 0,
                didWin: true, kills: 0, deaths: 0, assists: 0, fetchedAt: .now
            )
        })
        let offline = OpenDotaClient { _ in throw URLError(.notConnectedToInternet) }
        let model = MatchesModel(repository: MatchRepository(store: store, client: offline), accountID: 1)
        await model.load()

        #expect(model.visibleMatches.count == 20)
        #expect(model.visibleMatches.first?.id == 45)
        model.showMoreMatches()
        #expect(model.visibleMatches.count == 40)
        #expect(model.hasMoreMatches)
        model.showMoreMatches()
        #expect(model.visibleMatches.count == 45)
        #expect(!model.hasMoreMatches)
    }
}
