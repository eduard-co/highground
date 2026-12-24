import HighgroundCore
import SwiftUI

/// One hero: portrait, attribute, attack type, roles and base stats, all
/// from the hero database (works offline).
struct HeroDetailView: View {
    let hero: Hero

    private var color: Color { hero.primaryAttribute.color }

    var body: some View {
        List {
            sections
                .listRowBackground(Theme.rowBackground)
        }
        .edgeAlignedListStyle()
        .scrollContentBackground(.hidden)
        .background(Theme.stone.ignoresSafeArea())
        .navigationTitle(hero.localizedName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private var sections: some View {
        Section {
            header
                .listRowInsets(Self.headerInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }

        if !hero.roles.isEmpty {
            Section("Roles") {
                FlowLayout(spacing: 6) {
                    ForEach(hero.roles, id: \.self) { role in
                        Text(role)
                            .font(.subheadline)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(color.opacity(0.18), in: .capsule)
                            .overlay(Capsule().strokeBorder(color.opacity(0.4)))
                    }
                }
                .padding(.vertical, 4)
            }
        }

        Section {
            AttributeRow(attribute: .strength, base: stats.strength, gain: stats.strengthGain, isPrimary: isPrimary(.strength))
            AttributeRow(attribute: .agility, base: stats.agility, gain: stats.agilityGain, isPrimary: isPrimary(.agility))
            AttributeRow(attribute: .intelligence, base: stats.intelligence, gain: stats.intelligenceGain, isPrimary: isPrimary(.intelligence))
        } header: {
            Text("Attributes")
        } footer: {
            Text(hero.primaryAttribute == .universal
                 ? "Universal heroes gain damage from all three attributes."
                 : "Base value at level 1, then gain per level.")
        }

        Section {
            StatRow("Health", stats.health)
            StatRow("Health regen", stats.healthRegen, digits: 1)
            StatRow("Mana", stats.mana)
            StatRow("Mana regen", stats.manaRegen, digits: 1)
            StatRow("Armor", stats.armor, digits: 1)
            StatRow("Magic resistance", stats.magicResist, suffix: "%")
        } header: {
            Text("Defence")
        } footer: {
            Text("Base values before attribute bonuses, as OpenDota lists them.")
        }

        Section("Attack") {
            LabeledContent("Damage", value: damage)
            StatRow("Attack range", stats.attackRange)
            StatRow("Attack rate", stats.attackRate, digits: 2, suffix: " s")
            StatRow("Attack point", stats.attackPoint, digits: 2, suffix: " s")
            if hero.attackType == .ranged {
                StatRow("Projectile speed", stats.projectileSpeed)
            }
        }

        Section("Mobility and vision") {
            StatRow("Move speed", stats.moveSpeed)
            StatRow("Turn rate", stats.turnRate, digits: 2)
            LabeledContent("Vision (day / night)", value: vision)
        }

        if !hero.aliases.isEmpty {
            Section("Also known as") {
                Text(hero.aliases.joined(separator: ", "))
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// On iPhone and iPad the portrait keeps the standard row insets, so it
    /// lines up with the rows below; on Mac it fills the row.
    #if os(macOS)
    private static let headerInsets: EdgeInsets? = EdgeInsets()
    #else
    private static let headerInsets: EdgeInsets? = nil
    #endif

    private var stats: Hero.Stats { hero.stats }

    private func isPrimary(_ attribute: Hero.Attribute) -> Bool {
        hero.primaryAttribute == attribute || hero.primaryAttribute == .universal
    }

    private var header: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                GameImage(heroPortrait: hero)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay {
                        LinearGradient(colors: [.clear, Theme.stone.opacity(0.95)],
                                       startPoint: .center, endPoint: .bottom)
                    }
                VStack(alignment: .leading, spacing: 6) {
                    Text(hero.localizedName)
                        .font(.largeTitle.weight(.bold))
                        .fontDesign(.serif)
                        .foregroundStyle(.white)
                        .shadow(radius: 4)
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            AttributeBadge(attribute: hero.primaryAttribute, size: 18)
                            Text(hero.primaryAttribute.title)
                        }
                        .foregroundStyle(color)
                        if let attackType = hero.attackType {
                            Text("·").foregroundStyle(.secondary)
                            Label(attackType == .melee ? "Melee" : "Ranged",
                                  systemImage: attackType == .melee ? "shield.lefthalf.filled" : "scope")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline.weight(.medium))
                }
                .padding()
            }
            Rectangle().fill(color).frame(height: 3)
        }
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private var damage: String {
        switch (stats.attackDamageMin, stats.attackDamageMax) {
        case let (min?, max?): "\(Int(min))–\(Int(max))"
        case let (value?, nil), let (nil, value?): "\(Int(value))"
        default: "–"
        }
    }

    private var vision: String {
        let day = stats.dayVision.map { "\(Int($0))" } ?? "–"
        let night = stats.nightVision.map { "\(Int($0))" } ?? "–"
        return "\(day) / \(night)"
    }
}

/// An attribute with its base value, gain per level and a bar for the base
/// value; the hero's primary attribute (all three for universal) is bold.
private struct AttributeRow: View {
    let attribute: Hero.Attribute
    let base: Double?
    let gain: Double?
    let isPrimary: Bool

    /// Rough top of the base-attribute range, for the bar.
    private static let barMax = 35.0

    var body: some View {
        HStack(spacing: 10) {
            AttributeBadge(attribute: attribute, size: 22)
            Text(attribute.title)
                .fontWeight(isPrimary ? .semibold : .regular)
                .frame(width: 100, alignment: .leading)
            GeometryReader { proxy in
                Capsule()
                    .fill(attribute.color.opacity(0.15))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(attribute.color.opacity(isPrimary ? 0.9 : 0.55))
                            .frame(width: proxy.size.width * min((base ?? 0) / Self.barMax, 1))
                    }
            }
            .frame(height: 6)
            Text(base.map { "\(Int($0))" } ?? "–")
                .font(.body.monospacedDigit().weight(isPrimary ? .semibold : .regular))
                .frame(minWidth: 26, alignment: .trailing)
            Text(gain.map { "+\($0.formatted(.number.precision(.fractionLength(1))))" } ?? "")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 36, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Text(attribute.title)), \(base.map { "\(Int($0))" } ?? "unknown"), plus \(gain.map { $0.formatted() } ?? "unknown") per level")
    }
}

private struct StatRow: View {
    let title: LocalizedStringKey
    let value: Double?
    var digits = 0
    var suffix = ""

    init(_ title: LocalizedStringKey, _ value: Double?, digits: Int = 0, suffix: String = "") {
        self.title = title
        self.value = value
        self.digits = digits
        self.suffix = suffix
    }

    var body: some View {
        LabeledContent(title) {
            Text(value.map { $0.formatted(.number.precision(.fractionLength(digits))) + suffix } ?? "–")
                .monospacedDigit()
        }
    }
}

/// Lays out children left to right, wrapping onto new lines.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}

#Preview {
    NavigationStack {
        HeroDetailView(hero: GameData.bundled.hero(id: 1)!)
    }
    .previewEnvironment()
}
