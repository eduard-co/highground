import HighgroundCore
import SwiftUI

/// One match: result, score, and both teams' scoreboards. The player whose
/// account the app is showing is highlighted.
struct MatchDetailView: View {
    @State private var model: MatchDetailModel?
    @Environment(\.matchRepository) private var repository
    private let matchID: Int64
    private let gameData: GameData

    init(matchID: Int64, gameData: GameData = .bundled) {
        self.matchID = matchID
        self.gameData = gameData
    }

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
            .background(Theme.stone.ignoresSafeArea())
            .navigationTitle("Match")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .task {
                guard let repository else { return }
                let model = model ?? MatchDetailModel(matchID: matchID, repository: repository)
                self.model = model
                await model.load()
            }
            .onDisappear { model?.cancelParse() }
    }

    @ViewBuilder
    private func content(_ model: MatchDetailModel) -> some View {
        switch model.state {
        case .loading:
            ProgressView("Loading match…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't load match", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await model.load() } }
            }
        case .loaded(let match):
            scoreboard(match, model: model)
        }
    }

    private func scoreboard(_ match: MatchDetail, model: MatchDetailModel) -> some View {
        let me = match.player(accountID: model.accountID)
        return List {
            Section {
                MatchHeader(match: match, myTeam: me?.team, gameData: gameData)
                    .listRowSeparator(.hidden)
            }
            .listRowBackground(Theme.rowBackground)
            ParseSection(
                isParsed: match.isParsed,
                request: model.parseRequest,
                parse: model.requestParse
            )
            .listRowBackground(Theme.rowBackground)
            ForEach(MatchDetail.Team.allCases, id: \.self) { team in
                Section {
                    ForEach(match.players(on: team)) { player in
                        let isMe = player.slot == me?.slot
                        PlayerRow(player: player, isMe: isMe, gameData: gameData)
                            .listRowBackground(isMe ? Theme.gold.opacity(0.14) : Theme.rowBackground)
                    }
                } header: {
                    TeamHeader(team: team, match: match)
                }
            }
        }
        .edgeAlignedListStyle()
        .scrollContentBackground(.hidden)
        .refreshable { await model.load() }
    }
}

// MARK: - Header

private struct MatchHeader: View {
    let match: MatchDetail
    /// The highlighted player's team, if they're in this match.
    let myTeam: MatchDetail.Team?
    let gameData: GameData

    var body: some View {
        VStack(spacing: 10) {
            Text(resultTitle)
                .font(.largeTitle.weight(.bold))
                .fontDesign(.serif)
                .foregroundStyle(resultColor)

            HStack(alignment: .firstTextBaseline, spacing: 16) {
                teamScore(.radiant)
                Text("–").font(.title2).foregroundStyle(.secondary)
                teamScore(.dire)
            }

            Text(details)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Text(match.startTime, format: .dateTime.day().month().year().hour().minute())
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func teamScore(_ team: MatchDetail.Team) -> some View {
        VStack(spacing: 2) {
            Text(match.score(of: team), format: .number)
                .font(.system(size: 40, weight: .semibold).monospacedDigit())
                .foregroundStyle(team.color)
            Text(team.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(team.color)
        }
        .frame(minWidth: 80)
    }

    private var resultTitle: String {
        guard let winner = match.winner else { return "Result unknown" }
        if let myTeam { return winner == myTeam ? "Victory" : "Defeat" }
        return "\(winner.title) Victory"
    }

    private var resultColor: Color {
        guard let winner = match.winner else { return .secondary }
        if let myTeam { return winner == myTeam ? Theme.radiant : Theme.dire }
        return winner.color
    }

    /// e.g. "Turbo · Unranked · 14:33 · Patch 7.42".
    private var details: String {
        var parts: [String] = []
        parts.append(gameData.gameMode(id: match.gameModeID)?.name ?? "Mode #\(match.gameModeID)")
        if let lobby = gameData.lobbyType(id: match.lobbyTypeID) { parts.append(lobby.name) }
        parts.append(Duration.seconds(match.duration).formatted(.time(pattern: .minuteSecond)))
        let patch = match.patchID.flatMap(gameData.patch(id:)) ?? gameData.patch(at: match.startTime)
        if let patch { parts.append("Patch \(patch.name)") }
        return parts.joined(separator: " · ")
    }
}

private struct TeamHeader: View {
    let team: MatchDetail.Team
    let match: MatchDetail

    var body: some View {
        HStack {
            Text(team.title)
                .foregroundStyle(team.color)
            if match.didWin(team) == true {
                Image(systemName: "crown.fill")
                    .foregroundStyle(Theme.gold)
                    .accessibilityLabel("Winner")
            }
            Spacer()
            if let netWorth = match.netWorth(of: team) {
                Text("Net worth \(netWorth.formatted(.number.notation(.compactName)))")
                    .monospacedDigit()
            }
        }
    }
}

// MARK: - Parse status

/// Whether OpenDota has parsed the replay, with a button to ask it to.
private struct ParseSection: View {
    let isParsed: Bool
    let request: MatchDetailModel.ParseRequestState
    let parse: () -> Void

    var body: some View {
        Section {
            HStack(spacing: 12) {
                status
                Spacer()
                action
            }
            .listRowSeparator(.hidden)
        } footer: {
            Text(footer)
        }
    }

    @ViewBuilder
    private var status: some View {
        if isParsed {
            Label("Parsed", systemImage: "checkmark.seal.fill")
                .foregroundStyle(Theme.radiant)
        } else {
            switch request {
            case .idle:
                Label("Not parsed", systemImage: "doc.text.magnifyingglass")
                    .foregroundStyle(.secondary)
            case .parsing:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Parsing…")
                }
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.dire)
            }
        }
    }

    @ViewBuilder
    private var action: some View {
        if !isParsed {
            switch request {
            case .idle:
                Button("Parse", action: parse)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.gold)
                    .foregroundStyle(Theme.stone)
            case .failed:
                Button("Try Again", action: parse)
                    .buttonStyle(.bordered)
            case .parsing:
                EmptyView()
            }
        }
    }

    private var footer: String {
        if isParsed {
            return "OpenDota has the full replay data for this match."
        }
        switch request {
        case .parsing:
            return "OpenDota is downloading and analysing the replay. This usually takes a minute or two; keep this screen open."
        default:
            return "Parsing asks OpenDota to analyse the replay, which adds timelines, item builds and skill builds. Replays are only kept for about two weeks."
        }
    }
}

// MARK: - Player row

private struct PlayerRow: View {
    let player: MatchPlayer
    let isMe: Bool
    let gameData: GameData
    @Environment(HeroCatalog.self) private var heroCatalog

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                HeroPortrait(hero: heroCatalog.hero(id: player.heroID), width: 56)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        HeroName(hero: heroCatalog.hero(id: player.heroID), heroID: player.heroID)
                        if let level = player.level {
                            Text("Lv \(level)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    playerName
                }
                Spacer()
                Text("\(player.kills)/\(player.deaths)/\(player.assists)")
                    .font(.body.monospacedDigit())
            }

            HStack(spacing: 0) {
                stat("Net worth", player.netWorth.map { $0.formatted(.number.notation(.compactName)) })
                stat("GPM / XPM", pair(player.goldPerMinute, player.xpPerMinute))
                stat("LH / DN", pair(player.lastHits, player.denies))
            }

            ItemsRow(player: player, gameData: gameData)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var playerName: some View {
        HStack(spacing: 6) {
            if let name = player.personaName, !player.isAnonymous {
                Text(name)
            } else {
                Text("Anonymous").italic()
            }
            if isMe {
                Text("You")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Theme.gold, in: .capsule)
                    .foregroundStyle(Theme.stone)
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func stat(_ label: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value ?? "–")
                .font(.subheadline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pair(_ first: Int?, _ second: Int?) -> String? {
        guard first != nil || second != nil else { return nil }
        return "\(first.map(String.init) ?? "–") / \(second.map(String.init) ?? "–")"
    }
}

/// The six inventory slots, then the neutral item and its enchantment.
private struct ItemsRow: View {
    let player: MatchPlayer
    let gameData: GameData

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(player.items.enumerated()), id: \.offset) { _, id in
                ItemIcon(itemID: id, gameData: gameData)
            }
            Spacer(minLength: 8)
            ItemIcon(itemID: player.neutralItem, gameData: gameData, isNeutral: true)
            ItemIcon(itemID: player.neutralEnchantment, gameData: gameData, isNeutral: true)
        }
    }
}

/// An item icon, bundled with the app (works offline). Empty slots are a dim box;
/// ids the data doesn't know yet show as "#123".
private struct ItemIcon: View {
    let itemID: Int
    let gameData: GameData
    var isNeutral = false

    private static let size = CGSize(width: 36, height: 26)

    var body: some View {
        let item = gameData.item(id: itemID)
        Group {
            if itemID == 0 {
                Color.secondary.opacity(0.12)
            } else if let item {
                GameImage(item: item)
            } else {
                Text("#\(itemID)")
                    .font(.system(size: 9).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.secondary.opacity(0.25))
            }
        }
        .frame(width: isNeutral ? Self.size.height : Self.size.width, height: Self.size.height)
        .clipShape(isNeutral ? AnyShape(.circle) : AnyShape(.rect(cornerRadius: 4)))
        .accessibilityElement()
        .accessibilityLabel(itemID == 0 ? "Empty slot" : item?.name ?? "Item #\(itemID)")
        .accessibilityHidden(itemID == 0)
    }
}

// MARK: - Team styling

extension MatchDetail.Team {
    var title: String {
        switch self {
        case .radiant: "Radiant"
        case .dire: "Dire"
        }
    }

    var color: Color {
        switch self {
        case .radiant: Theme.radiant
        case .dire: Theme.dire
        }
    }
}

#Preview {
    NavigationStack { MatchDetailView(matchID: 9141245212) }
        .previewEnvironment()
}
