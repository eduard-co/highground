import SwiftUI

/// Content-layer palette: stone / gold / deep red (PLAN.md section 5).
/// Placeholder values; tune when the design pass happens.
enum Theme {
    static let stone = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let gold = Color(red: 0.83, green: 0.66, blue: 0.29)
    static let deepRed = Color(red: 0.55, green: 0.10, blue: 0.10)

    // Radiant / Dire, also used as win / loss.
    static let radiant = Color(red: 0.36, green: 0.69, blue: 0.29)
    static let dire = Color(red: 0.76, green: 0.20, blue: 0.16)

    // Hero attribute colours.
    static let strength = Color(red: 0.80, green: 0.25, blue: 0.20)
    static let agility = Color(red: 0.30, green: 0.70, blue: 0.30)
    static let intelligence = Color(red: 0.25, green: 0.55, blue: 0.85)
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
