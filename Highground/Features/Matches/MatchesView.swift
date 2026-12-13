import SwiftUI

struct MatchesView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Matches",
            systemImage: "list.bullet.rectangle",
            message: "Your recent matches from OpenDota will appear here."
        )
    }
}

#Preview {
    NavigationStack { MatchesView() }
}
