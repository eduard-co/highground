import SwiftData
import SwiftUI

extension View {
    /// Gives previews an in-memory database and hero catalog.
    func previewEnvironment() -> some View {
        let container = try! ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let catalog = HeroCatalog(context: container.mainContext)
        return self
            .environment(catalog)
            .modelContainer(container)
            .task { await catalog.refresh() }
    }
}
