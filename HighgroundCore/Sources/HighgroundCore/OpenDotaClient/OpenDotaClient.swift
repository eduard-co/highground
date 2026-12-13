import Foundation

/// Client for the OpenDota API (https://docs.opendota.com).
/// No API key needed for basic use (~60 requests/minute).
public struct OpenDotaClient: Sendable {
    public static let defaultBaseURL = URL(string: "https://api.opendota.com/api")!

    /// Sends a request and returns the body and response. Swap it out in tests.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public let baseURL: URL
    private let transport: Transport

    public init(baseURL: URL = OpenDotaClient.defaultBaseURL, transport: Transport? = nil) {
        self.baseURL = baseURL
        self.transport = transport ?? { request in
            try await URLSession.shared.data(for: request)
        }
    }

    /// `GET /players/{account_id}`
    public func player(accountID: Int64) async throws -> Player {
        let dto: PlayerDTO = try await get("players/\(accountID)")
        guard let profile = dto.profile else { throw OpenDotaError.playerNotFound(accountID) }
        return Player(
            id: profile.account_id ?? accountID,
            personaName: profile.personaname,
            avatarURL: profile.avatarfull.flatMap(URL.init(string:)),
            rankTier: dto.rank_tier
        )
    }

    /// `GET /players/{account_id}/recentMatches` (the last 20 matches).
    public func recentMatches(accountID: Int64) async throws -> [Match] {
        let dtos: [RecentMatchDTO] = try await get("players/\(accountID)/recentMatches")
        return dtos.map(\.match)
    }

    /// `GET /constants/heroes`, keyed by hero id.
    public func heroes() async throws -> [Int: Hero] {
        let dtos: [String: HeroDTO] = try await get("constants/heroes")
        var heroes: [Int: Hero] = [:]
        for dto in dtos.values {
            heroes[dto.id] = Hero(
                id: dto.id,
                localizedName: dto.localized_name,
                primaryAttribute: Hero.Attribute(rawValue: dto.primary_attr) ?? .universal
            )
        }
        return heroes
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await transport(request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw OpenDotaError.httpStatus(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

public enum OpenDotaError: Error, Equatable {
    case httpStatus(Int)
    case playerNotFound(Int64)
}

// MARK: - Wire format

// Field names match OpenDota's JSON exactly; mapped to Models above.

struct PlayerDTO: Decodable {
    struct Profile: Decodable {
        let account_id: Int64?
        let personaname: String?
        let avatarfull: String?
    }

    let profile: Profile?
    let rank_tier: Int?
}

struct RecentMatchDTO: Decodable {
    let match_id: Int64
    let player_slot: Int
    let radiant_win: Bool?
    let hero_id: Int
    let start_time: TimeInterval
    let duration: Int
    let game_mode: Int
    let lobby_type: Int
    let kills: Int
    let deaths: Int
    let assists: Int
    let gold_per_min: Int?
    let xp_per_min: Int?
    let last_hits: Int?

    /// Player slots 0–127 are Radiant, 128–255 are Dire.
    var isRadiant: Bool { player_slot < 128 }

    var match: Match {
        Match(
            id: match_id,
            heroID: hero_id,
            didWin: radiant_win.map { $0 == isRadiant } ?? false,
            gameMode: GameMode(openDotaGameMode: game_mode, lobbyType: lobby_type),
            startTime: Date(timeIntervalSince1970: start_time),
            duration: duration,
            kills: kills,
            deaths: deaths,
            assists: assists,
            goldPerMinute: gold_per_min,
            xpPerMinute: xp_per_min,
            lastHits: last_hits
        )
    }
}

struct HeroDTO: Decodable {
    let id: Int
    let localized_name: String
    let primary_attr: String
}
