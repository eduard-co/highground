import Testing
import HighgroundCore
@testable import Highground

@MainActor
struct HighgroundTests {
    @Test func appTabsCoverThePlan() {
        #expect(AppTab.allCases == [.matches, .trends, .coach, .settings])
    }

    @Test func coreIsLinked() {
        #expect(!HighgroundCore.version.isEmpty)
    }
}
