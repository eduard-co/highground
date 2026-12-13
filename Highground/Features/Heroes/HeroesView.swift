import HighgroundCore
import SwiftUI

/// Every hero as a portrait grid, grouped by primary attribute. Searchable,
/// filterable by attack type; tap a hero for its page.
struct HeroesView: View {
    @Environment(HeroCatalog.self) private var catalog
    @State private var search = ""
    @State private var attackFilter: AttackFilter = .all

    var body: some View {
        Group {
            if catalog.heroes.isEmpty {
                emptyState
            } else {
                grid
            }
        }
        .background(Theme.stone.ignoresSafeArea())
        .navigationTitle("Heroes")
        .navigationDestination(for: Hero.self) { hero in
            HeroDetailView(hero: hero)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Attack type", selection: $attackFilter) {
                        ForEach(AttackFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                } label: {
                    Label("Filter", systemImage: attackFilter == .all
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
    }

    private var grid: some View {
        let groups = catalog.byAttribute
        let visible = Hero.Attribute.allCases.map { attribute in
            (attribute, (groups[attribute] ?? []).filter(isVisible))
        }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 24, pinnedViews: []) {
                ForEach(visible, id: \.0) { attribute, heroes in
                    if !heroes.isEmpty {
                        AttributeSection(attribute: attribute, heroes: heroes)
                    }
                }
                if visible.allSatisfy({ $0.1.isEmpty }) {
                    ContentUnavailableView.search(text: search)
                }
                footer
            }
            .padding()
        }
        .searchable(text: $search, prompt: "Hero, alias or role")
        .refreshable { await catalog.refresh(force: true) }
    }

    private var footer: some View {
        Text("\(catalog.heroes.count) heroes · game data patch \(GameData.bundled.manifest.patch)")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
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

    private func isVisible(_ hero: Hero) -> Bool {
        switch attackFilter {
        case .all: break
        case .melee: if hero.attackType != .melee { return false }
        case .ranged: if hero.attackType != .ranged { return false }
        }
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return hero.localizedName.localizedStandardContains(query)
            || hero.aliases.contains { $0.localizedStandardContains(query) }
            || hero.roles.contains { $0.localizedStandardContains(query) }
    }
}

private enum AttackFilter: String, CaseIterable, Identifiable {
    case all, melee, ranged
    var id: Self { self }
    var title: LocalizedStringKey {
        switch self {
        case .all: "All heroes"
        case .melee: "Melee"
        case .ranged: "Ranged"
        }
    }
}

/// One attribute's heroes: a coloured header and an adaptive portrait grid
/// (more columns on iPad and Mac).
private struct AttributeSection: View {
    let attribute: Hero.Attribute
    let heroes: [Hero]

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 160), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                AttributeBadge(attribute: attribute)
                Text(attribute.title)
                    .font(.title3.weight(.semibold))
                    .fontDesign(.serif)
                    .foregroundStyle(attribute.color)
                Spacer()
                Text("\(heroes.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(heroes) { hero in
                    NavigationLink(value: hero) {
                        HeroCard(hero: hero)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// A hero portrait with its name, edged in the attribute colour.
private struct HeroCard: View {
    let hero: Hero

    var body: some View {
        VStack(spacing: 0) {
            GameImage(heroPortrait: hero)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipped()
            Rectangle()
                .fill(hero.primaryAttribute.color)
                .frame(height: 2)
            Text(hero.localizedName)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
        }
        .background(.white.opacity(0.06))
        .clipShape(.rect(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(hero.primaryAttribute.color.opacity(0.35), lineWidth: 1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hero.localizedName)
        .accessibilityHint(Text(hero.primaryAttribute.title))
    }
}

/// A small filled circle with the attribute's initial, in its colour.
struct AttributeBadge: View {
    let attribute: Hero.Attribute
    var size: CGFloat = 20

    var body: some View {
        Text(attribute.initial)
            .font(.system(size: size * 0.55, weight: .bold))
            .foregroundStyle(Theme.stone)
            .frame(width: size, height: size)
            .background(attribute.color, in: .circle)
            .accessibilityHidden(true)
    }
}

extension Hero.Attribute {
    /// "S", "A", "I", "U".
    var initial: String {
        switch self {
        case .strength: "S"
        case .agility: "A"
        case .intelligence: "I"
        case .universal: "U"
        }
    }
}

#Preview {
    NavigationStack { HeroesView() }
        .previewEnvironment()
}
