import Foundation
import Testing
@testable import HighgroundCore

/// Decodes real OpenDota responses saved in Fixtures/.
@Suite struct OpenDotaClientTests {
    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    /// A client that answers every request from one fixture file and records the URL.
    private func client(serving name: String, record: RequestLog? = nil) throws -> OpenDotaClient {
        let data = try fixture(name)
        return OpenDotaClient { request in
            await record?.append(request.url)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (data, response)
        }
    }

    @Test func decodesPlayer() async throws {
        let log = RequestLog()
        let player = try await client(serving: "player", record: log).player(accountID: 47868590)
        #expect(player.id == 47868590)
        #expect(player.personaName == "Mr. Weenus")
        #expect(player.rankTier == 21)
        #expect(player.avatarURL != nil)
        #expect(await log.urls.map(\.?.path) == ["/api/players/47868590"])
    }

    @Test func decodesRecentMatches() async throws {
        let matches = try await client(serving: "recentMatches").recentMatches(accountID: 47868590)
        #expect(matches.count == 3)

        let first = try #require(matches.first)
        #expect(first.id == 9141245212)
        #expect(first.heroID == 4)
        #expect(first.gameMode == .turbo)
        #expect(first.didWin == false) // Radiant slot, Dire won
        #expect(first.kills == 0 && first.deaths == 3 && first.assists == 3)
        #expect(first.duration == 873)
        #expect(first.goldPerMinute == 675)

        let dire = matches[2]
        #expect(dire.id == 9140301473)
        #expect(dire.didWin == false) // Dire slot, Radiant won
    }

    @Test func decodesHeroes() async throws {
        let heroes = try await client(serving: "heroes").heroes()
        #expect(heroes.count == 6)
        #expect(heroes[4]?.localizedName == "Bloodseeker")
        #expect(heroes[1]?.name == "npc_dota_hero_antimage")
        #expect(heroes[1]?.attackType == .melee)
        #expect(heroes[5]?.attackType == .ranged)
        #expect(heroes[1]?.roles.contains("Carry") == true)
        #expect(heroes[2]?.primaryAttribute == .strength)
        #expect(heroes[1]?.primaryAttribute == .agility)
        #expect(heroes[5]?.primaryAttribute == .intelligence)
        #expect(heroes[40]?.primaryAttribute == .universal)

        let antiMage = try #require(heroes[1])
        #expect(antiMage.aliases.contains("am"))
        #expect(antiMage.stats.moveSpeed == 315)
        #expect(antiMage.stats.agilityGain == 2.8)
        #expect(antiMage.stats.legs == 2)
        #expect(antiMage.imageURL?.absoluteString
            == "https://cdn.cloudflare.steamstatic.com/apps/dota2/images/dota_react/heroes/antimage.png")
    }

    @Test func decodesMatchDetail() async throws {
        let log = RequestLog()
        let match = try await client(serving: "9141245212.match", record: log).match(id: 9141245212)
        #expect(await log.urls.map(\.?.path) == ["/api/matches/9141245212"])

        #expect(match.id == 9141245212)
        #expect(match.radiantWin == false)
        #expect(match.winner == .dire)
        #expect(match.radiantScore == 5 && match.direScore == 20)
        #expect(match.duration == 873)
        #expect(match.gameModeID == 23 && match.gameMode == .turbo)
        #expect(match.patchID == 61)
        #expect(match.players.count == 10)
        #expect(match.players(on: .radiant).map(\.slot) == [0, 1, 2, 3, 4])
        #expect(match.players(on: .dire).map(\.slot) == [128, 129, 130, 131, 132])

        let me = try #require(match.player(accountID: 47868590))
        #expect(me.team == .radiant)
        #expect(me.personaName == "Mr. Weenus")
        #expect(me.heroID == 4)
        #expect(me.kills == 0 && me.deaths == 3 && me.assists == 3)
        #expect(me.netWorth == 9182)
        #expect(me.goldPerMinute == 675 && me.xpPerMinute == 860)
        #expect(me.lastHits == 52 && me.denies == 0)
        #expect(me.level == 13)
        #expect(me.items == [158, 21, 75, 218, 244, 50])
        #expect(me.backpack == [17, 0, 0])
        #expect(me.neutralItem == 1638 && me.neutralEnchantment == 1584)
        #expect(me.hasScepter == false)
        #expect(match.didWin(me.team) == false)

        // Hidden profiles have no account id.
        #expect(match.players[0].isAnonymous)
        #expect(match.player(accountID: nil) == nil)
        #expect(match.netWorth(of: .radiant) == 5202 + 7767 + 962 + 12104 + 9182)
    }

    @Test func parseState() async throws {
        let unparsed = try await client(serving: "9141245212.match").match(id: 9141245212)
        #expect(unparsed.isParsed == false)
        let parsed = try await client(serving: "9140669722.match").match(id: 9140669722)
        #expect(parsed.isParsed)
    }

    @Test func requestsParse() async throws {
        let log = RequestLog()
        let client = OpenDotaClient { request in
            await log.append(request.url)
            #expect(request.httpMethod == "POST")
            let body = #"{"job":{"jobId":4242}}"#
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let job = try await client.requestParse(matchID: 9141245212)
        #expect(job == ParseJob(id: 4242, matchID: 9141245212))
        #expect(await log.urls.map(\.?.path) == ["/api/request/9141245212"])
    }

    @Test func parseRequestWithoutJobIsRejected() async {
        let client = OpenDotaClient { request in
            (Data(#"{"error":"nope"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        await #expect(throws: OpenDotaError.parseRequestRejected) {
            try await client.requestParse(matchID: 1)
        }
    }

    @Test func parseJobPendingUntilNull() async throws {
        let pending = OpenDotaClient { request in
            (Data(#"{"jobId":4242,"type":"parse","attempts":0}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let done = OpenDotaClient { request in
            (Data("null".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let job = ParseJob(id: 4242, matchID: 1)
        #expect(try await pending.parseJobIsPending(job))
        #expect(try await done.parseJobIsPending(job) == false)
    }

    @Test func throwsOnHTTPError() async {
        let client = OpenDotaClient { request in
            (Data(), HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!)
        }
        await #expect(throws: OpenDotaError.httpStatus(429)) {
            try await client.recentMatches(accountID: 1)
        }
    }

    @Test(arguments: [
        (23, 0, GameMode.turbo),
        (22, 7, GameMode.ranked),
        (22, 0, GameMode.other),
    ])
    func mapsGameMode(gameMode: Int, lobbyType: Int, expected: GameMode) {
        #expect(GameMode(openDotaGameMode: gameMode, lobbyType: lobbyType) == expected)
    }
}

actor RequestLog {
    private(set) var urls: [URL?] = []
    func append(_ url: URL?) { urls.append(url) }
}
