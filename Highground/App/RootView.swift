import SwiftUI

/// The app's top-level tabs. The tab bar is standard SwiftUI so it gets
/// Liquid Glass from the system (PLAN.md section 5).
enum AppTab: String, CaseIterable, Identifiable {
    case matches, heroes, trends, coach, settings

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .matches: "Matches"
        case .heroes: "Heroes"
        case .trends: "Trends"
        case .coach: "Coach"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .matches: "list.bullet.rectangle"
        case .heroes: "person.3"
        case .trends: "chart.line.uptrend.xyaxis"
        case .coach: "sparkles"
        case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    @State private var selection: AppTab = .matches

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    NavigationStack {
                        screen(for: tab)
                    }
                }
            }
        }
        // Tab bar on iPhone; a sidebar on iPad (and Mac) where there's room.
        .tabViewStyle(.sidebarAdaptable)
        .tint(Theme.gold)
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .matches: MatchesView()
        case .heroes: HeroesView()
        case .trends: TrendsView()
        case .coach: CoachView()
        case .settings: SettingsView()
        }
    }
}

#Preview {
    RootView()
        .previewEnvironment()
}
