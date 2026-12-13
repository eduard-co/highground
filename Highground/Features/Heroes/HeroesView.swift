import HighgroundCore
import SwiftUI

/// Every hero in the database, grouped by primary attribute.
struct HeroesView: View {
    @Environment(HeroCatalog.self) private var catalog
    @State private var search = ""

    var body: some View {
        Group {
            if catalog.heroes.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .background(Theme.stone.ignoresSafeArea())
        .navigationTitle("Heroes")
    }

    private var list: some View {
        let groups = catalog.byAttribute
        return List {
            ForEach(Hero.Attribute.allCases, id: \.self) { attribute in
                let heroes = (groups[attribute] ?? []).filter(matchesSearch)
                if !heroes.isEmpty {
                    Section {
                        ForEach(heroes) { hero in
                            HeroRow(hero: hero)
                        }
                    } header: {
                        Text(attribute.title)
                            .foregroundStyle(attribute.color)
                    } footer: {
                        Text("\(heroes.count) heroes")
                    }
                }
            }
            if let syncedAt = catalog.syncedAt {
                Section {
                    LabeledContent("Updated", value: syncedAt.formatted(.relative(presentation: .named)))
                } footer: {
                    Text("Hero data comes from OpenDota and updates once a day.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $search, prompt: "Hero or alias")
        .refreshable { await catalog.refresh(force: true) }
    }

    @ViewBuilder
    private var emptyState: some View {
        if catalog.isRefreshing {
            ProgressView("Loading heroes…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label("No heroes yet", systemImage: "person.3")
            } description: {
                Text(catalog.lastError ?? "Hero data hasn't been downloaded yet.")
            } actions: {
                Button("Download") { Task { await catalog.refresh(force: true) } }
            }
        }
    }

    private func matchesSearch(_ hero: Hero) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return hero.localizedName.localizedStandardContains(query)
            || hero.aliases.contains { $0.localizedStandardContains(query) }
    }
}

private struct HeroRow: View {
    let hero: Hero

    var body: some View {
        HStack {
            HeroName(hero: hero, font: .body)
            Spacer()
            if let attackType = hero.attackType {
                Text(attackType == .melee ? "Melee" : "Ranged")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { HeroesView() }
        .previewEnvironment()
}
