import SwiftUI

struct TrendsView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Trends",
            systemImage: "chart.line.uptrend.xyaxis",
            message: "Form over your last 20 games, split by role, Ranked and Turbo."
        )
    }
}

#Preview {
    NavigationStack { TrendsView() }
}
