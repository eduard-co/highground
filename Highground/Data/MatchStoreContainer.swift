import Foundation
import HighgroundCore
import OSLog
import SwiftData
import SwiftUI

/// The switch for iCloud sync of the match store (docs/caching-plan.md §7,
/// phase C3). Off until the iCloud capability and the CloudKit container
/// below exist in the Apple Developer account and the project; see
/// tasks/002-match-store.md for the steps. When on, Debug builds sync to
/// CloudKit's development environment and TestFlight/App Store builds to
/// production. Only the match store syncs; the hero store stays local.
enum MatchStoreSync {
    static let containerIdentifier = "iCloud.com.eduardco.Highground"
    static let isEnabled = false

    static var cloudKitDatabase: ModelConfiguration.CloudKitDatabase {
        isEnabled ? .private(containerIdentifier) : .none
    }
}

enum MatchStoreContainer {
    private static let logger = Logger(subsystem: "com.eduardco.Highground", category: "MatchStore")

    /// Opens the `Matches` store (Matches.store in Application Support).
    ///
    /// Unlike the hero store, this one is never deleted to recover from an
    /// error: it holds ratings, notes, MMR and conduct records that can't be
    /// downloaded again. If it can't be opened, the app runs on an empty
    /// in-memory store for this launch and leaves the file untouched.
    static func make(inMemory: Bool = false) -> ModelContainer {
        let schema = Schema(versionedSchema: MatchesSchemaV1.self)
        let configuration = ModelConfiguration(
            "Matches",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: inMemory ? .none : MatchStoreSync.cloudKitDatabase
        )
        do {
            return try ModelContainer(for: schema, migrationPlan: MatchesMigrationPlan.self, configurations: configuration)
        } catch {
            logger.error("Could not open the match store, using memory for this launch: \(error)")
            let fallback = ModelConfiguration("Matches", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            do {
                return try ModelContainer(for: schema, migrationPlan: MatchesMigrationPlan.self, configurations: fallback)
            } catch {
                fatalError("Could not create an in-memory match store: \(error)")
            }
        }
    }
}

extension MatchRepository {
    /// A repository on an empty in-memory store, for previews.
    static func inMemory() -> MatchRepository {
        MatchRepository(store: InMemoryMatchStore())
    }
}

extension EnvironmentValues {
    /// Where screens get matches from. Set by `HighgroundApp`.
    @Entry var matchRepository: MatchRepository? = nil
}
