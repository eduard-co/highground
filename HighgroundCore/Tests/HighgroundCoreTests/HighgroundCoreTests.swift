import Foundation
import Testing
@testable import HighgroundCore

@Suite struct HighgroundCoreTests {
    @Test func benchmarkGapDifference() {
        let gap = BenchmarkGap(metric: "gpm", value: 520, benchmark: 480)
        #expect(gap.difference == 40)
    }

    @Test func openDotaDefaultBaseURL() {
        #expect(OpenDotaClient().baseURL.absoluteString == "https://api.opendota.com/api")
    }

    @Test func fixturesAreBundled() throws {
        let url = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        #expect(FileManager.default.fileExists(atPath: url.appendingPathComponent("README.md").path))
    }
}
