import HighgroundCore
import SwiftUI

struct MatchesView: View {
    @State private var model = MatchesModel()
    @Environment(HeroCatalog.self) private var heroCatalog

    var body: some View {
        content
            .background(Theme.stone.ignoresSafeArea())
            .navigationTitle("Matches")
            .task { await model.load() }
            .navigationDestination(for: Match.self) { match in
                MatchDetailView(matchID: match.id)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .noAccount:
            PlaceholderScreen(
                title: "Matches",
                systemImage: "list.bullet.rectangle",
                message: "Add your OpenDota account to see your recent matches."
            )
        case .loading:
            ProgressView("Loading matches…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't load matches", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await model.load() } }
            }
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            if let player = model.player {
                Section {
                    PlayerHeader(player: player)
                }
            }
            Section("Recent matches") {
                ForEach(model.matches) { match in
                    NavigationLink(value: match) {
                        MatchRow(match: match, hero: heroCatalog.hero(id: match.heroID))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .refreshable { await model.load() }
    }
}

private struct PlayerHeader: View {
    let player: Player

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: player.avatarURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.secondary.opacity(0.2)
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(player.personaName ?? "Unknown player")
                    .font(.headline)
                Text("Account \(String(player.id))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct MatchRow: View {
    let match: Match
    let hero: Hero?

    var body: some View {
        HStack {
            Rectangle()
                .fill(match.didWin ? Theme.radiant : Theme.dire)
                .frame(width: 4)
                .clipShape(.capsule)

            VStack(alignment: .leading, spacing: 2) {
                HeroName(hero: hero, heroID: match.heroID)
                Text("\(match.gameMode.label) · \(Duration.seconds(match.duration).formatted(.time(pattern: .minuteSecond)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(match.kills)/\(match.deaths)/\(match.assists)")
                    .font(.body.monospacedDigit())
                Text(match.startTime, format: .relative(presentation: .named))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(match.didWin ? "Win" : "Loss"), \(hero?.localizedName ?? "Hero \(match.heroID)"), \(match.kills) kills, \(match.deaths) deaths, \(match.assists) assists")
    }
}

private extension GameMode {
    var label: String {
        switch self {
        case .ranked: "Ranked"
        case .turbo: "Turbo"
        case .other: "Unranked"
        }
    }
}

#Preview {
    NavigationStack { MatchesView() }
        .previewEnvironment()
}
