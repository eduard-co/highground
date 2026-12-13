import Foundation

/// Client for the OpenDota API (https://docs.opendota.com).
/// No API key needed for basic use (~60 requests/minute).
public struct OpenDotaClient: Sendable {
    public static let defaultBaseURL = URL(string: "https://api.opendota.com/api")!

    /// Host for the image and icon paths in OpenDota constants.
    public static let assetBaseURL = URL(string: "https://cdn.cloudflare.steamstatic.com")!

    /// Resolves an asset path from OpenDota constants (e.g. a hero `img`).
    /// OpenDota adds a trailing "?" cache-buster, which is dropped.
    public static func assetURL(for path: String) -> URL? {
        var trimmed = path
        while trimmed.hasSuffix("?") { trimmed.removeLast() }
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed, relativeTo: assetBaseURL)?.absoluteURL
    }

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
            rankTier: dto.rank_tier,
            leaderboardRank: dto.leaderboard_rank
        )
    }

    /// `GET /players/{account_id}/recentMatches` (the last 20 matches).
    public func recentMatches(accountID: Int64) async throws -> [Match] {
        let dtos: [RecentMatchDTO] = try await get("players/\(accountID)/recentMatches")
        return dtos.map(\.match)
    }

    /// The recent list as match-store rows for `accountID`, stamped `fetchedAt`.
    public func recentPlayerMatches(accountID: Int64, fetchedAt: Date = .now) async throws -> [PlayerMatch] {
        let dtos: [RecentMatchDTO] = try await get("players/\(accountID)/recentMatches")
        return dtos.map { $0.playerMatch(accountID: accountID, fetchedAt: fetchedAt) }
    }

    /// `GET /players/{account_id}/matches`: every match of the account (all
    /// modes, `significant=0`), or those of the last `days` days, as summary
    /// rows like the recent list's. One call, however many matches.
    public func playerMatches(accountID: Int64, days: Int? = nil, fetchedAt: Date = .now) async throws -> [PlayerMatch] {
        var query = [URLQueryItem(name: "significant", value: "0")]
        if let days { query.append(URLQueryItem(name: "date", value: String(days))) }
        // A projection replaces OpenDota's default field list, so every field
        // the row needs is named.
        query += Self.playerMatchesFields.map { URLQueryItem(name: "project", value: $0) }
        let data = try await sendRaw("players/\(accountID)/matches", method: "GET", query: query)
        let dtos = try JSONDecoder().decode([RecentMatchDTO].self, from: data)
        return dtos.map { $0.playerMatch(accountID: accountID, fetchedAt: fetchedAt) }
    }

    static let playerMatchesFields = [
        "match_id", "player_slot", "radiant_win", "hero_id", "start_time", "duration",
        "game_mode", "lobby_type", "kills", "deaths", "assists", "gold_per_min",
        "xp_per_min", "last_hits", "hero_damage", "tower_damage", "hero_healing",
        "leaver_status", "party_size", "average_rank", "version",
    ]

    /// `GET /matches/{match_id}`: both teams and every player.
    public func match(id: Int64) async throws -> MatchDetail {
        try await matchResponse(id: id).detail
    }

    /// `GET /matches/{match_id}`, keeping the response body for the match store.
    public func matchResponse(id: Int64) async throws -> MatchResponse {
        let data = try await sendRaw("matches/\(id)", method: "GET")
        return MatchResponse(detail: try MatchDetail(openDotaJSON: data), rawJSON: data)
    }

    /// `POST /request/{match_id}`: asks OpenDota to download and parse the
    /// match replay. Returns the job to poll with `parseJobIsPending(_:)`.
    public func requestParse(matchID: Int64) async throws -> ParseJob {
        let dto: ParseRequestDTO = try await send("request/\(matchID)", method: "POST")
        guard let job = dto.job else { throw OpenDotaError.parseRequestRejected }
        return ParseJob(id: job.jobId, matchID: matchID)
    }

    /// `GET /request/{job_id}`: OpenDota returns the job while it's queued or
    /// running, and `null` once it has finished (whether or not it worked).
    public func parseJobIsPending(_ job: ParseJob) async throws -> Bool {
        let dto: ParseJobDTO? = try await send("request/\(job.id)", method: "GET")
        return dto != nil
    }

    /// `GET /constants/heroes`, keyed by hero id.
    public func heroes() async throws -> [Int: Hero] {
        let dtos: [String: HeroDTO] = try await get("constants/heroes")
        var heroes: [Int: Hero] = [:]
        for dto in dtos.values {
            heroes[dto.id] = dto.hero
        }
        return heroes
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        try await send(path, method: "GET")
    }

    private func send<T: Decodable>(_ path: String, method: String) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await sendRaw(path, method: method))
    }

    private func sendRaw(_ path: String, method: String, query: [URLQueryItem] = []) async throws -> Data {
        var url = baseURL.appendingPathComponent(path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await transport(request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw OpenDotaError.httpStatus(http.statusCode)
        }
        return data
    }
}

/// A downloaded match and the response body it was decoded from.
public struct MatchResponse: Sendable, Hashable {
    public let detail: MatchDetail
    /// The OpenDota JSON exactly as received.
    public let rawJSON: Data

    public init(detail: MatchDetail, rawJSON: Data) {
        self.detail = detail
        self.rawJSON = rawJSON
    }
}

extension MatchDetail {
    /// Decodes a `GET /matches/{id}` response body, e.g. one kept in the match store.
    public init(openDotaJSON data: Data) throws {
        self = try JSONDecoder().decode(MatchDetailDTO.self, from: data).match
    }
}

public enum OpenDotaError: Error, Equatable {
    case httpStatus(Int)
    case playerNotFound(Int64)
    /// OpenDota answered a parse request without a job.
    case parseRequestRejected
}

/// A parse request queued at OpenDota.
public struct ParseJob: Sendable, Hashable, Codable {
    public let id: Int64
    public let matchID: Int64

    public init(id: Int64, matchID: Int64) {
        self.id = id
        self.matchID = matchID
    }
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
    let leaderboard_rank: Int?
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
    let hero_damage: Int?
    let tower_damage: Int?
    let hero_healing: Int?
    let leaver_status: Int?
    let party_size: Int?
    let average_rank: Int?
    let lane_role: Int?
    let is_roaming: Bool?
    /// Parser version; set once OpenDota has parsed the match.
    let version: Int?

    /// Player slots 0–127 are Radiant, 128–255 are Dire.
    var isRadiant: Bool { player_slot < 128 }

    func playerMatch(accountID: Int64, fetchedAt: Date) -> PlayerMatch {
        PlayerMatch(
            accountID: accountID,
            matchID: match_id,
            startTime: Date(timeIntervalSince1970: start_time),
            duration: duration,
            gameModeID: game_mode,
            lobbyTypeID: lobby_type,
            heroID: hero_id,
            playerSlot: player_slot,
            didWin: radiant_win.map { $0 == isRadiant },
            kills: kills,
            deaths: deaths,
            assists: assists,
            lastHits: last_hits,
            goldPerMinute: gold_per_min,
            xpPerMinute: xp_per_min,
            heroDamage: hero_damage,
            towerDamage: tower_damage,
            heroHealing: hero_healing,
            leaverStatus: leaver_status,
            partySize: party_size,
            averageRank: average_rank,
            laneRole: lane_role,
            isRoaming: is_roaming,
            isParsed: version != nil,
            fetchedAt: fetchedAt
        )
    }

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

struct ParseRequestDTO: Decodable {
    struct Job: Decodable { let jobId: Int64 }
    let job: Job?
}

/// Only its presence matters (see `parseJobIsPending`).
struct ParseJobDTO: Decodable {}

struct MatchDetailDTO: Decodable {
    struct ODData: Decodable { let has_parsed: Bool? }
    struct PlayerDTO: Decodable {
        let player_slot: Int
        let account_id: Int64?
        let personaname: String?
        let rank_tier: Int?
        let hero_id: Int
        let level: Int?
        let kills: Int?
        let deaths: Int?
        let assists: Int?
        let last_hits: Int?
        let denies: Int?
        let net_worth: Int?
        let gold_per_min: Int?
        let xp_per_min: Int?
        let hero_damage: Int?
        let tower_damage: Int?
        let hero_healing: Int?
        let item_0, item_1, item_2, item_3, item_4, item_5: Int?
        let backpack_0, backpack_1, backpack_2: Int?
        let item_neutral: Int?
        let item_neutral2: Int?
        let aghanims_scepter: Int?
        let aghanims_shard: Int?
        let leaver_status: Int?
        let party_size: Int?
        let lane_role: Int?
        let is_roaming: Bool?

        var player: MatchPlayer {
            MatchPlayer(
                slot: player_slot,
                accountID: account_id,
                personaName: personaname,
                rankTier: rank_tier,
                heroID: hero_id,
                level: level,
                kills: kills ?? 0,
                deaths: deaths ?? 0,
                assists: assists ?? 0,
                lastHits: last_hits,
                denies: denies,
                netWorth: net_worth,
                goldPerMinute: gold_per_min,
                xpPerMinute: xp_per_min,
                heroDamage: hero_damage,
                towerDamage: tower_damage,
                heroHealing: hero_healing,
                items: [item_0, item_1, item_2, item_3, item_4, item_5].map { $0 ?? 0 },
                backpack: [backpack_0, backpack_1, backpack_2].map { $0 ?? 0 },
                neutralItem: item_neutral ?? 0,
                neutralEnchantment: item_neutral2 ?? 0,
                hasScepter: (aghanims_scepter ?? 0) > 0,
                hasShard: (aghanims_shard ?? 0) > 0,
                leaverStatus: leaver_status,
                partySize: party_size,
                laneRole: lane_role,
                isRoaming: is_roaming
            )
        }
    }

    let match_id: Int64
    let radiant_win: Bool?
    let radiant_score: Int?
    let dire_score: Int?
    let duration: Int?
    let start_time: TimeInterval?
    let game_mode: Int?
    let lobby_type: Int?
    let patch: Int?
    let region: Int?
    /// Parser version; only set on parsed matches.
    let version: Int?
    let od_data: ODData?
    let players: [PlayerDTO]

    var match: MatchDetail {
        MatchDetail(
            id: match_id,
            radiantWin: radiant_win,
            radiantScore: radiant_score ?? 0,
            direScore: dire_score ?? 0,
            duration: duration ?? 0,
            startTime: start_time.map(Date.init(timeIntervalSince1970:)) ?? .distantPast,
            gameModeID: game_mode ?? 0,
            lobbyTypeID: lobby_type ?? 0,
            patchID: patch,
            regionID: region,
            isParsed: version != nil || od_data?.has_parsed == true,
            players: players.map(\.player)
        )
    }
}

struct HeroDTO: Decodable {
    let id: Int
    let name: String
    let localized_name: String
    let primary_attr: String
    let attack_type: String?
    let roles: [String]?
    let aliases: [String]?
    let img: String?
    let icon: String?
    let base_health: Double?
    let base_health_regen: Double?
    let base_mana: Double?
    let base_mana_regen: Double?
    let base_armor: Double?
    let base_mr: Double?
    let base_attack_min: Double?
    let base_attack_max: Double?
    let base_str: Double?
    let base_agi: Double?
    let base_int: Double?
    let str_gain: Double?
    let agi_gain: Double?
    let int_gain: Double?
    let attack_range: Double?
    let projectile_speed: Double?
    let attack_rate: Double?
    let base_attack_time: Double?
    let attack_point: Double?
    let move_speed: Double?
    let turn_rate: Double?
    let day_vision: Double?
    let night_vision: Double?
    let legs: Int?

    var hero: Hero {
        Hero(
            id: id,
            name: name,
            localizedName: localized_name,
            primaryAttribute: Hero.Attribute(rawValue: primary_attr) ?? .universal,
            attackType: attack_type.flatMap(Hero.AttackType.init(rawValue:)),
            roles: roles ?? [],
            aliases: aliases ?? [],
            imagePath: img,
            iconPath: icon,
            stats: Hero.Stats(
                health: base_health, healthRegen: base_health_regen,
                mana: base_mana, manaRegen: base_mana_regen,
                armor: base_armor, magicResist: base_mr,
                attackDamageMin: base_attack_min, attackDamageMax: base_attack_max,
                strength: base_str, agility: base_agi, intelligence: base_int,
                strengthGain: str_gain, agilityGain: agi_gain, intelligenceGain: int_gain,
                attackRange: attack_range, projectileSpeed: projectile_speed,
                attackRate: attack_rate, baseAttackTime: base_attack_time, attackPoint: attack_point,
                moveSpeed: move_speed, turnRate: turn_rate,
                dayVision: day_vision, nightVision: night_vision,
                legs: legs
            )
        )
    }
}
