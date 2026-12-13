import Foundation
import HighgroundCore
import Observation
import SwiftData

/// The app's hero database: SwiftData records kept in sync with OpenDota's
/// hero constants. Views read `heroes` / `hero(id:)`; call `refresh()` on
/// launch. It downloads when the store is empty, older than `maxAge`, or
/// written by an older `formatVersion`; otherwise it uses what's stored.
/// Until the first download succeeds (e.g. first launch offline) it shows
/// the heroes bundled with the app's game data.
@Observable
final class HeroCatalog {
    /// Bump when `HeroRecord` gains fields that need a fresh download.
    static let formatVersion = 1
    static let maxAge: TimeInterval = 24 * 60 * 60
    private static let catalogKey = "heroes"

    private(set) var heroes: [Int: Hero] = [:]
    private(set) var syncedAt: Date?
    private(set) var isRefreshing = false
    private(set) var lastError: String?
    /// True while showing the bundled heroes because nothing is stored yet.
    private(set) var usesBundledHeroes = false

    private let context: ModelContext
    private let client: OpenDotaClient
    private let now: () -> Date

    init(context: ModelContext, client: OpenDotaClient = OpenDotaClient(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.client = client
        self.now = now
        loadFromStore()
    }

    func hero(id: Int) -> Hero? { heroes[id] ?? GameData.bundled.hero(id: id) }

    /// Heroes grouped by primary attribute, each group sorted by name.
    var byAttribute: [Hero.Attribute: [Hero]] { Hero.groupedByAttribute(heroes.values) }

    var needsRefresh: Bool {
        guard !heroes.isEmpty, !usesBundledHeroes, let state = syncState() else { return true }
        return state.formatVersion < Self.formatVersion
            || now().timeIntervalSince(state.syncedAt) > Self.maxAge
    }

    /// Downloads heroes if needed (or always, with `force`) and saves them.
    /// On failure the stored heroes stay in place and `lastError` is set.
    func refresh(force: Bool = false) async {
        guard force || needsRefresh, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let fresh = try await client.heroes()
            try save(Array(fresh.values))
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: - Store

    private func loadFromStore() {
        let records = (try? context.fetch(FetchDescriptor<HeroRecord>())) ?? []
        heroes = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0.hero) })
        syncedAt = syncState()?.syncedAt
        if heroes.isEmpty {
            heroes = GameData.bundled.heroes
            usesBundledHeroes = true
        } else {
            usesBundledHeroes = false
        }
    }

    /// Upserts by hero id and removes heroes OpenDota no longer lists.
    private func save(_ fresh: [Hero]) throws {
        let date = now()
        let existing = try context.fetch(FetchDescriptor<HeroRecord>())
        var byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })

        for hero in fresh {
            if let record = byID.removeValue(forKey: hero.id) {
                record.update(from: hero, at: date)
            } else {
                context.insert(HeroRecord(hero, updatedAt: date))
            }
        }
        for stale in byID.values {
            context.delete(stale)
        }

        if let state = syncState() {
            state.syncedAt = date
            state.formatVersion = Self.formatVersion
        } else {
            context.insert(CatalogSyncState(catalog: Self.catalogKey, syncedAt: date, formatVersion: Self.formatVersion))
        }
        try context.save()
        loadFromStore()
    }

    private func syncState() -> CatalogSyncState? {
        let key = Self.catalogKey
        var descriptor = FetchDescriptor<CatalogSyncState>(predicate: #Predicate { $0.catalog == key })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
