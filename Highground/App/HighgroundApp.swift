import SwiftData
import SwiftUI

@main
struct HighgroundApp: App {
    private let container: ModelContainer
    @State private var heroCatalog: HeroCatalog

    init() {
        container = Self.makeContainer()
        _heroCatalog = State(initialValue: HeroCatalog(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(heroCatalog)
                .task { await heroCatalog.refresh() }
                // Dark on every platform (the Info.plist key only covers iOS).
                .preferredColorScheme(.dark)
        }
        .modelContainer(container)
        #if os(macOS)
        .defaultSize(width: 1100, height: 760)
        #endif
    }

    /// Opens the app database. Everything stored today is downloaded data
    /// (hero constants), so if the store can't be opened, e.g. after a
    /// schema change, it's deleted and rebuilt. Once the database holds data
    /// that can't be re-downloaded, replace this with a SwiftData migration plan.
    private static func makeContainer() -> ModelContainer {
        let schema = Schema(AppSchema.models)
        let configuration = ModelConfiguration(schema: schema)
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
