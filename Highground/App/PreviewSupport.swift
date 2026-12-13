import HighgroundCore
import SwiftData
import SwiftUI

extension View {
    /// Gives previews an in-memory database, hero catalog and match store.
    func previewEnvironment() -> some View {
        let container = try! ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let catalog = HeroCatalog(context: container.mainContext)
        return self
            .environment(catalog)
            .environment(\.matchRepository, MatchRepository.inMemory())
            .modelContainer(container)
            .task { await catalog.refresh() }
    }
}
