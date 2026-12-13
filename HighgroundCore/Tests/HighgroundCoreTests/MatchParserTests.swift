import Foundation
import Testing
@testable import HighgroundCore

/// Drives `MatchParser` with a scripted fake OpenDota: the job stays pending
/// for a number of polls, then the match is served parsed or unparsed.
@Suite struct MatchParserTests {
    actor FakeOpenDota {
        var pendingPolls: Int
        var matchFixture: String
        private(set) var paths: [String] = []
        private(set) var sleeps = 0

        init(pendingPolls: Int, matchFixture: String) {
            self.pendingPolls = pendingPolls
            self.matchFixture = matchFixture
        }

        func slept() { sleeps += 1 }

        func respond(to request: URLRequest) throws -> Data {
            let path = request.url!.path
            paths.append("\(request.httpMethod ?? "GET") \(path)")
            switch (request.httpMethod, path) {
            case ("POST", _):
                return Data(#"{"job":{"jobId":7}}"#.utf8)
            case (_, "/api/request/7"):
                if pendingPolls > 0 {
                    pendingPolls -= 1
                    return Data(#"{"jobId":7}"#.utf8)
                }
                return Data("null".utf8)
            default:
                let url = Bundle.module.url(forResource: matchFixture, withExtension: "json", subdirectory: "Fixtures")!
                return try Data(contentsOf: url)
            }
        }
    }

    private func parser(_ fake: FakeOpenDota, timeout: Duration = .seconds(300)) -> MatchParser {
        let client = OpenDotaClient { request in
            let data = try await fake.respond(to: request)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        return MatchParser(client: client, pollInterval: .seconds(5), timeout: timeout) { _ in await fake.slept() }
    }

    @Test func pollsUntilTheJobFinishesThenReturnsTheParsedMatch() async throws {
        let fake = FakeOpenDota(pendingPolls: 2, matchFixture: "9140669722.match")
        let match = try await parser(fake).parse(matchID: 9140669722)
        #expect(match.isParsed)
        #expect(await fake.paths == [
            "POST /api/request/9140669722",
            "GET /api/request/7", "GET /api/request/7", "GET /api/request/7",
            "GET /api/matches/9140669722",
        ])
        #expect(await fake.sleeps == 2)
    }

    @Test func failsWhenTheMatchStaysUnparsed() async {
        let fake = FakeOpenDota(pendingPolls: 0, matchFixture: "9141245212.match")
        await #expect(throws: MatchParser.Failure.notParsed) {
            try await parser(fake).parse(matchID: 9141245212)
        }
        // Re-checks the match a few times before giving up.
        #expect(await fake.paths.filter { $0.hasPrefix("GET /api/matches") }.count == 3)
    }

    @Test func timesOut() async {
        let fake = FakeOpenDota(pendingPolls: 1_000, matchFixture: "9140669722.match")
        await #expect(throws: MatchParser.Failure.timedOut) {
            try await parser(fake, timeout: .seconds(20)).parse(matchID: 1)
        }
        #expect(await fake.sleeps == 4)
    }
}
