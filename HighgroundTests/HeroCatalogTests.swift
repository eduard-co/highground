import Foundation
import HighgroundCore
import SwiftData
import Testing
@testable import Highground

@MainActor
struct HeroCatalogTests {
    private static let heroesJSON = """
    {
      "1": {"id": 1, "name": "npc_dota_hero_antimage", "localized_name": "Anti-Mage", "primary_attr": "agi",
            "attack_type": "Melee", "roles": ["Carry"], "aliases": ["am"], "move_speed": 315,
            "img": "/apps/dota2/images/dota_react/heroes/antimage.png?"},
      "2": {"id": 2, "name": "npc_dota_hero_axe", "localized_name": "Axe", "primary_attr": "str"},
      "5": {"id": 5, "name": "npc_dota_hero_crystal_maiden", "localized_name": "Crystal Maiden", "primary_attr": "int"},
      "40": {"id": 40, "name": "npc_dota_hero_venomancer", "localized_name": "Venomancer", "primary_attr": "all"}
    }
    """

    /// Counts requests so tests can tell whether the catalog hit the network.
    final class Counter: @unchecked Sendable { var requests = 0 }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func makeClient(json: String = heroesJSON, counter: Counter) -> OpenDotaClient {
        OpenDotaClient { request in
            counter.requests += 1
            return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func downloadsAndStoresHeroesByAttribute() async throws {
        let container = try makeContainer()
        let counter = Counter()
        let catalog = HeroCatalog(context: container.mainContext, client: makeClient(counter: counter))
        #expect(catalog.needsRefresh)

        await catalog.refresh()

        #expect(counter.requests == 1)
        #expect(catalog.heroes.count == 4)
        #expect(catalog.hero(id: 1)?.stats.moveSpeed == 315)
        #expect(catalog.byAttribute[.universal]?.map(\.localizedName) == ["Venomancer"])

        let stored = try container.mainContext.fetch(
            FetchDescriptor<HeroRecord>(predicate: #Predicate { $0.primaryAttributeRaw == "str" })
        )
        #expect(stored.map(\.localizedName) == ["Axe"])
    }

    @Test func usesStoredHeroesUntilTheyAreADayOld() async throws {
        let container = try makeContainer()
        let counter = Counter()
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let first = HeroCatalog(context: container.mainContext, client: makeClient(counter: counter), now: { clock })
        await first.refresh()

        // A new launch reads from the database without downloading.
        let second = HeroCatalog(context: container.mainContext, client: makeClient(counter: counter), now: { clock })
        #expect(second.heroes.count == 4)
        await second.refresh()
        #expect(counter.requests == 1)

        clock += HeroCatalog.maxAge + 1
        #expect(second.needsRefresh)
        await second.refresh()
        #expect(counter.requests == 2)
    }

    @Test func removesHeroesNoLongerListed() async throws {
        let container = try makeContainer()
        let counter = Counter()
        await HeroCatalog(context: container.mainContext, client: makeClient(counter: counter)).refresh()

        let smaller = #"{"2": {"id": 2, "name": "npc_dota_hero_axe", "localized_name": "Axe", "primary_attr": "str"}}"#
        let catalog = HeroCatalog(context: container.mainContext, client: makeClient(json: smaller, counter: counter))
        await catalog.refresh(force: true)

        #expect(catalog.heroes.keys.sorted() == [2])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<HeroRecord>()) == 1)
    }

    @Test func keepsStoredHeroesWhenDownloadFails() async throws {
        let container = try makeContainer()
        let counter = Counter()
        await HeroCatalog(context: container.mainContext, client: makeClient(counter: counter)).refresh()

        let failing = OpenDotaClient { request in
            (Data(), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
        let catalog = HeroCatalog(context: container.mainContext, client: failing)
        await catalog.refresh(force: true)

        #expect(catalog.heroes.count == 4)
        #expect(catalog.lastError != nil)
    }

    @Test func everyAttributeHasItsOwnColour() {
        let colours = Hero.Attribute.allCases.map { "\($0.color)" }
        #expect(Set(colours).count == Hero.Attribute.allCases.count)
    }
}
