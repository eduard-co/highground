import HighgroundCore
import SwiftUI

struct MatchesView: View {
    @State private var model: MatchesModel?
    @Environment(HeroCatalog.self) private var heroCatalog
    @Environment(\.matchRepository) private var repository

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
            .background(Theme.stone.ignoresSafeArea())
            .navigationTitle("Matches")
            .task {
                guard let repository else { return }
                let model = model ?? MatchesModel(repository: repository)
                self.model = model
                await model.load()
            }
            .navigationDestination(for: Match.self) { match in
                MatchDetailView(matchID: match.id)
            }
    }

    @ViewBuilder
    private func content(_ model: MatchesModel) -> some View {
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
            list(model)
        }
    }

    private func list(_ model: MatchesModel) -> some View {
        List {
            if let player = model.player {
                Section {
                    PlayerHeader(player: player)
                }
                .matchRowBackground()
            }
            if let refreshError = model.refreshError {
                Section {
                    Label("Showing saved matches. \(refreshError)", systemImage: "wifi.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .matchRowBackground()
            }
            Section {
                ForEach(model.visibleMatches) { match in
                    NavigationLink(value: match) {
                        MatchRow(match: match, hero: heroCatalog.hero(id: match.heroID))
                    }
                }
                if model.hasMoreMatches {
                    Button("Load More") { model.showMoreMatches() }
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden, edges: .bottom)
                }
            } header: {
                Text("Matches")
            } footer: {
                if model.hasMoreMatches {
                    Text("Showing \(model.visibleMatches.count) of \(model.matches.count) matches")
                        .frame(maxWidth: .infinity)
                }
            }
            .matchRowBackground()
        }
        .matchListStyle()
        .scrollContentBackground(.hidden)
        .refreshable { await model.load() }
    }
}

private extension View {
    /// Lines the rows up with the "Matches" title. The iPhone and iPad default
    /// puts rows in cards, which insets them twice; the Mac default already
    /// lines up.
    @ViewBuilder
    func matchListStyle() -> some View {
        #if os(macOS)
        self
        #else
        listStyle(.plain)
        #endif
    }

    /// Lets the stone background show through plain rows.
    @ViewBuilder
    func matchRowBackground() -> some View {
        #if os(macOS)
        self
        #else
        listRowBackground(Color.clear)
        #endif
    }
}

private struct PlayerHeader: View {
    let player: Player

    var body: some View {
        HStack(spacing: 12) {
            CachedRemoteImage(url: player.avatarURL)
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

            HeroPortrait(hero: hero, width: 56)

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
