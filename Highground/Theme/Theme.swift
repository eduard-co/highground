import HighgroundCore
import SwiftUI

/// Content-layer palette: stone / gold / deep red (PLAN.md section 5).
/// Placeholder values; tune when the design pass happens.
enum Theme {
    static let stone = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let gold = Color(red: 0.83, green: 0.66, blue: 0.29)
    static let deepRed = Color(red: 0.55, green: 0.10, blue: 0.10)

    /// Row background for `edgeAlignedListStyle()`: clear on iPhone and iPad so
    /// the stone shows through, the system default on Mac.
    #if os(macOS)
    static let rowBackground: Color? = nil
    #else
    static let rowBackground: Color? = .clear
    #endif

    // Radiant / Dire, also used as win / loss.
    static let radiant = Color(red: 0.36, green: 0.69, blue: 0.29)
    static let dire = Color(red: 0.76, green: 0.20, blue: 0.16)

    // Hero attribute colours. Use `Hero.Attribute.color` rather than these directly.
    static let strength = Color(red: 0.90, green: 0.32, blue: 0.25)
    static let agility = Color(red: 0.36, green: 0.78, blue: 0.36)
    static let intelligence = Color(red: 0.33, green: 0.62, blue: 0.95)
    static let universal = Color(red: 0.74, green: 0.56, blue: 0.95)
}

extension View {
    /// Lines list rows up with the navigation bar. The iPhone and iPad default
    /// puts rows in cards, which insets them twice and leaves wide gaps between
    /// sections; the Mac default already lines up. Give the rows
    /// `Theme.rowBackground`.
    @ViewBuilder
    func edgeAlignedListStyle() -> some View {
        #if os(macOS)
        self
        #else
        listStyle(.plain)
            .listSectionSpacing(.compact)
        #endif
    }
}

extension Hero.Attribute {
    /// The one place attribute colours are chosen. Every view that shows a
    /// hero colours it with this.
    var color: Color {
        switch self {
        case .strength: Theme.strength
        case .agility: Theme.agility
        case .intelligence: Theme.intelligence
        case .universal: Theme.universal
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .strength: "Strength"
        case .agility: "Agility"
        case .intelligence: "Intelligence"
        case .universal: "Universal"
        }
    }
}

/// A hero's name in its attribute colour, with a small attribute dot.
/// Falls back to "Hero <id>" in grey while the hero database is loading.
struct HeroName: View {
    let hero: Hero?
    var heroID: Int = 0
    var font: Font = .headline

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(hero?.primaryAttribute.color ?? .secondary)
                .frame(width: 8, height: 8)
            Text(hero?.localizedName ?? "Hero \(heroID)")
                .font(font)
                .foregroundStyle(hero?.primaryAttribute.color ?? .secondary)
        }
    }
}

/// Shared empty state used by placeholder screens until features land.
struct PlaceholderScreen: View {
    let title: LocalizedStringKey
    let systemImage: String
    let message: LocalizedStringKey

    var body: some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text(message))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.stone.ignoresSafeArea())
            .navigationTitle(title)
    }
}
