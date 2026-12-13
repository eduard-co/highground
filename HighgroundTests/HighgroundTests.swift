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
