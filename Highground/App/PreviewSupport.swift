import HighgroundCore
import SwiftUI

extension View {
    /// Gives previews the hero catalog and an in-memory match store.
    func previewEnvironment() -> some View {
        self
            .environment(HeroCatalog())
            .environment(\.matchRepository, MatchRepository.inMemory())
    }
}
