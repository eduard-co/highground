import HighgroundCore
import SwiftData
import SwiftUI

@main
struct HighgroundApp: App {
    /// The match store: kept forever, synced via iCloud when `MatchStoreSync` is on.
    private let matchesContainer: ModelContainer
    private let matchRepository: MatchRepository
    @State private var heroCatalog = HeroCatalog()

    init() {
        matchesContainer = MatchStoreContainer.make()
        matchRepository = MatchRepository(store: SwiftDataMatchStore(container: matchesContainer))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(heroCatalog)
                .environment(\.matchRepository, matchRepository)
                .task { matchRepository.removeDuplicates() }
                #if DEBUG
                // Tracker history bundled into Debug builds (task 003).
                .task { DebugTrackerSeed.run(repository: matchRepository) }
                #endif
                // Dark on every platform (the Info.plist key only covers iOS).
                .preferredColorScheme(.dark)
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 760)
        #endif
    }
}
