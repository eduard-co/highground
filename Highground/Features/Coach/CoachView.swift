import SwiftUI

struct CoachView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Coach",
            systemImage: "sparkles",
            message: "Match reviews with strengths, mistakes and three things to fix."
        )
    }
}

#Preview {
    NavigationStack { CoachView() }
}
