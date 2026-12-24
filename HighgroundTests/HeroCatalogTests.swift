import HighgroundCore
import Testing
@testable import Highground

@MainActor
struct HeroCatalogTests {
    /// The Heroes tab shows the newest bundled patch, with no download.
    @Test func showsTheCurrentPatchsHeroes() {
        let catalog = HeroCatalog()
        #expect(catalog.heroes == GameData.current.heroes)
        #expect(catalog.patchVersion == GameData.current.manifest.version)
        #expect(catalog.hero(id: 1)?.localizedName == "Anti-Mage")
        #expect(catalog.hero(id: 99_999) == nil)
    }

    @Test func groupsEveryHeroByAttribute() {
        let catalog = HeroCatalog()
        let groups = catalog.byAttribute
        #expect(Hero.Attribute.allCases.allSatisfy { groups[$0]?.isEmpty == false })
        #expect(groups.values.map(\.count).reduce(0, +) == catalog.heroes.count)
    }

    @Test func everyAttributeHasItsOwnColour() {
        let colours = Hero.Attribute.allCases.map { "\($0.color)" }
        #expect(Set(colours).count == Hero.Attribute.allCases.count)
    }
}
