import Foundation
import Testing
@testable import HighgroundCore

@Suite struct HeroTests {
    private let heroes = [
        Hero(id: 2, localizedName: "Axe", primaryAttribute: .strength),
        Hero(id: 8, localizedName: "Juggernaut", primaryAttribute: .agility),
        Hero(id: 1, localizedName: "Anti-Mage", primaryAttribute: .agility),
        Hero(id: 40, localizedName: "Venomancer", primaryAttribute: .universal),
    ]

    @Test func groupsByAttributeSortedByName() {
        let groups = Hero.groupedByAttribute(heroes)
        #expect(groups[.strength]?.map(\.id) == [2])
        #expect(groups[.agility]?.map(\.localizedName) == ["Anti-Mage", "Juggernaut"])
        #expect(groups[.universal]?.map(\.id) == [40])
    }

    @Test func everyAttributeHasAGroup() {
        let groups = Hero.groupedByAttribute(heroes)
        #expect(groups[.intelligence] == [])
        #expect(Set(groups.keys) == Set(Hero.Attribute.allCases))
    }

    @Test func attributeRawValuesMatchOpenDota() {
        #expect(Hero.Attribute.allCases.map(\.rawValue) == ["str", "agi", "int", "all"])
    }

    @Test func decodesHeroes() throws {
        let url = try #require(Bundle.module.url(forResource: "heroes", withExtension: "json", subdirectory: "Fixtures"))
        let decoded = try JSONDecoder().decode([String: HeroDTO].self, from: Data(contentsOf: url)).values.map(\.hero)
        let heroes = Dictionary(uniqueKeysWithValues: decoded.map { ($0.id, $0) })
        #expect(heroes.count == 6)
        #expect(heroes[4]?.localizedName == "Bloodseeker")
        #expect(heroes[1]?.name == "npc_dota_hero_antimage")
        #expect(heroes[1]?.attackType == .melee)
        #expect(heroes[5]?.attackType == .ranged)
        #expect(heroes[1]?.roles.contains("Carry") == true)
        #expect(heroes[2]?.primaryAttribute == .strength)
        #expect(heroes[1]?.primaryAttribute == .agility)
        #expect(heroes[5]?.primaryAttribute == .intelligence)
        #expect(heroes[40]?.primaryAttribute == .universal)

        let antiMage = try #require(heroes[1])
        #expect(antiMage.aliases.contains("am"))
        #expect(antiMage.stats.moveSpeed == 315)
        #expect(antiMage.stats.agilityGain == 2.8)
        #expect(antiMage.stats.legs == 2)
        #expect(antiMage.imageURL?.absoluteString
            == "https://cdn.cloudflare.steamstatic.com/apps/dota2/images/dota_react/heroes/antimage.png")
    }
}
