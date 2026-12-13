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
}
