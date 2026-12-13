import HighgroundCore
import SwiftData
import SwiftUI

@main
struct HighgroundApp: App {
    private let container: ModelContainer
    /// The match store: kept forever, synced via iCloud when `MatchStoreSync` is on.
    private let matchesContainer: ModelContainer
    private let matchRepository: MatchRepository
    @State private var heroCatalog: HeroCatalog

    init() {
        container = Self.makeContainer()
        matchesContainer = MatchStoreContainer.make()
        matchRepository = MatchRepository(store: SwiftDataMatchStore(container: matchesContainer))
        _heroCatalog = State(initialValue: HeroCatalog(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(heroCatalog)
                .environment(\.matchRepository, matchRepository)
                .task { matchRepository.removeDuplicates() }
                #if DEBUG
                // Tracker history bundled into Debug builds (task 003).
                .task { await DebugTrackerSeed.run(repository: matchRepository) }
                #endif
                .task { await heroCatalog.refresh() }
                // Dark on every platform (the Info.plist key only covers iOS).
                .preferredColorScheme(.dark)
        }
        .modelContainer(container)
        #if os(macOS)
        .defaultSize(width: 1100, height: 760)
        #endif
    }

    /// Opens the local hero database. Everything in it is downloaded data
    /// (hero constants), so if the store can't be opened, e.g. after a
    /// schema change, it's deleted and rebuilt. It never syncs to iCloud.
    /// Match history lives in the separate match store (`MatchStoreContainer`),
    /// which is never deleted.
    private static func makeContainer() -> ModelContainer {
        let schema = Schema(AppSchema.models)
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            return container
        }
        let store = configuration.url
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.removeItem(at: URL(filePath: store.path() + suffix))
        }
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the app database: \(error)")
        }
    }
}
