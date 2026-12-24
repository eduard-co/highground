import Foundation
import Testing
@testable import HighgroundCore

/// Decodes trimmed constants from Fixtures/constants and checks the bundled data.
@Suite struct GameDataTests {
    private func heroes() throws -> Data {
        let url = try #require(Bundle.module.url(forResource: "heroes", withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    private func constants(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/constants"))
        return try Data(contentsOf: url)
    }

    private func fixtureData() throws -> GameData {
        try GameData(
            manifest: constants("manifest"),
            heroes: heroes(),
            items: constants("items"),
            abilities: constants("abilities"),
            abilityIDs: constants("ability_ids"),
            heroAbilities: constants("hero_abilities"),
            aghanims: constants("aghs_desc"),
            patchNotes: constants("patchnotes"),
            gameModes: constants("game_mode"),
            lobbyTypes: constants("lobby_type"),
            patches: constants("patch"),
            names: constants("gameModeNames")
        )
    }

    @Test func decodesItems() throws {
        let data = try fixtureData()
        let bkb = try #require(data.item(id: 116))
        #expect(bkb.key == "black_king_bar")
        #expect(bkb.name == "Black King Bar")
        #expect(bkb.cost == 4050)
        #expect(bkb.quality == .epic)
        #expect(bkb.components == ["mithril_hammer", "ogre_axe"])
        #expect(bkb.isRecipe == false)
        #expect(bkb.imageURL?.absoluteString == "https://cdn.cloudflare.steamstatic.com/apps/dota2/images/dota_react/items/black_king_bar.png")
        #expect(data.item(key: "black_king_bar") == bkb)

        let recipe = try #require(data.item(key: "recipe_black_king_bar"))
        #expect(recipe.isRecipe)
        #expect(recipe.quality == nil)
        #expect(recipe.components.isEmpty)

        // Neutral items and enchantments have no quality and cost 0.
        #expect(data.item(id: 334)?.name == "Imp Claw")
        #expect(data.item(id: 1584)?.name == "Alert")
    }

    @Test func decodesItemDetails() throws {
        let data = try fixtureData()
        let bkb = try #require(data.item(id: 116))
        #expect(bkb.abilities.map(\.name) == ["Avatar"])
        #expect(bkb.abilities.first?.kind == "active")
        #expect(bkb.abilities.first?.description?.hasPrefix("Applies a basic dispel.") == true)
        #expect(bkb.cooldown == 95)
        #expect(bkb.manaCost == 50)
        #expect(bkb.notes?.isEmpty == false)
        #expect(bkb.attributes.first == Item.Attribute(key: "bonus_strength", display: "+ {value} Strength", values: ["10"]))

        // `false`, `null` and "" in the source are missing values, not zeros.
        #expect(bkb.healthCost == nil)
        #expect(bkb.charges == nil)
        let ghost = try #require(data.item(key: "ghost"))
        #expect(ghost.manaCost == nil)
        #expect(ghost.cooldown == 22)
        let superBlink = try #require(data.item(id: 1029))
        #expect(superBlink.cost == nil)
        #expect(superBlink.notes == nil)
        #expect(data.item(id: 334)?.cost == 0) // given as 0
    }

    @Test func decodesAbilities() throws {
        let data = try fixtureData()
        let void = try #require(data.ability(key: "antimage_mana_void"))
        #expect(void.name == "Mana Void")
        #expect(void.behavior == ["Unit Target", "AOE"])
        #expect(void.damageType == "Magical")
        #expect(void.piercesBKB == false)
        #expect(void.dispellable == nil)
        #expect(void.cooldown == [100, 85, 70])
        #expect(void.manaCost == [100, 150, 200])
        #expect(void.isInnate == false)
        #expect(void.attributes.first { $0.key == "mana_void_aoe_radius" }?.values == ["400", "450", "500"])
        #expect(void.attributes.first { $0.key == "abilitycastrange" }?.isGenerated == true)

        // One string instead of a list.
        let blink = try #require(data.ability(id: 5004))
        #expect(blink.key == "antimage_blink")
        #expect(data.ability(key: "antimage_mana_break")?.behavior == ["Passive"])
        #expect(data.ability(key: "antimage_counterspell")?.manaCost == [50])
        #expect(data.ability(key: "antimage_counterspell")?.dispellable == "Yes")
        #expect(data.ability(key: "antimage_persectur")?.isInnate == true)

        // The source says "undefined" here.
        #expect(data.ability(key: "meepo_divided_we_stand")?.cooldown == [])
        #expect(data.ability(key: "rubick_hidden3")?.name == nil)
        #expect(data.ability(key: "rubick_hidden3")?.description == nil)

        // One entry holds two ids.
        #expect(data.abilityKeysByID[3060] == "templar_assassin_hidden_gates")
        #expect(data.abilityKeysByID[1617] == "templar_assassin_hidden_gates")
        #expect(data.ability(id: 1) == nil)
    }

    @Test func decodesHeroKits() throws {
        let data = try fixtureData()
        let kit = try #require(data.heroKit(heroID: 1))
        #expect(kit.abilityKeys == [
            "antimage_mana_break", "antimage_blink", "antimage_counterspell",
            "generic_hidden", "antimage_persectur", "antimage_mana_void",
        ])
        #expect(kit.talents.count == 8)
        #expect([10, 15, 20, 25].allSatisfy { kit.talents(tier: $0).count == 2 })
        #expect(kit.talents(tier: 10).last?.name == data.ability(key: "special_bonus_unique_antimage_mana_break_damage")?.name)
        #expect(kit.scepter?.abilityName == "Blink")
        #expect(kit.scepter?.isNewAbility == false)
        #expect(kit.shard?.description?.isEmpty == false)
        #expect(data.heroKit(heroID: 5) == nil) // not in the fixture
    }

    /// Values of a type nobody expected are treated as missing.
    @Test func toleratesOddValues() throws {
        let data = try GameData(
            manifest: constants("manifest"),
            heroes: Data(#"{"2": {"id": 2, "name": "npc_dota_hero_axe", "localized_name": "Axe", "primary_attr": "str"}}"#.utf8),
            items: Data(#"{"a": {"id": 1, "cost": false, "cd": "x", "attrib": false, "abilities": null, "components": false}, "no_id": {"cost": 5}}"#.utf8),
            abilities: Data(#"{"b": {"dname": false, "behavior": false, "cd": false, "mc": ["1", "undefined"], "bkbpierce": [], "dmg": 5, "attrib": {}}}"#.utf8),
            heroAbilities: Data(#"{"npc_dota_hero_axe": {"abilities": ["b"], "talents": [{"name": "b", "level": 5}, {"name": "gone", "level": 4}]}, "npc_unknown": {}}"#.utf8),
            aghanims: Data(#"[{"hero_id": 2, "has_scepter": false, "scepter_desc": "", "has_shard": true, "shard_desc": ""}]"#.utf8),
            gameModes: constants("game_mode"),
            lobbyTypes: constants("lobby_type"),
            patches: constants("patch")
        )
        let item = try #require(data.item(id: 1))
        #expect(item.cost == nil && item.cooldown == nil && item.attributes.isEmpty && item.components.isEmpty)
        #expect(data.items.count == 1)
        let ability = try #require(data.ability(key: "b"))
        #expect(ability.name == nil && ability.piercesBKB == nil && ability.behavior.isEmpty)
        #expect(ability.cooldown.isEmpty && ability.manaCost.isEmpty && ability.damage == [5])
        let kit = try #require(data.heroKit(heroID: 2))
        #expect(kit.talents.map(\.tier) == [nil, 25])
        #expect(kit.talents.allSatisfy { $0.name == nil })
        #expect(kit.scepter == nil)
        #expect(kit.shard != nil && kit.shard?.description == nil)
    }

    @Test func decodesPatchNotes() throws {
        let data = try fixtureData()
        #expect(data.patchNotes.map(\.version.description) == ["7.42", "7.42a"])
        let letter = try #require(data.patchNotes.last)
        #expect(letter.general.first == "Global Mechanics")
        #expect(letter.items["skadi"] == ["All Attributes bonus decreased from +35 to +32"])
        #expect(letter.heroes["misc"]?["general"]?.count == 2) // a plain list in the source
        #expect(letter.heroes["abaddon"]?["talents"]?.count == 1)
        let antiMage = try #require(data.hero(id: 1))
        #expect(letter.changes(for: antiMage)?["antimage_blink"] == ["one line"])
        #expect(letter.changes(for: try #require(data.hero(id: 2))) == nil)
        #expect(data.patchNotes.first?.changes(for: try #require(data.item(key: "ogre_axe"))) == ["a"])
    }

    @Test func patchVersionsSort() throws {
        let sorted = ["7.9", "7.10", "7.42", "7.42a", "7.42b", "7.43", "8.0"]
        #expect(sorted.shuffled().compactMap { PatchVersion($0) }.sorted().map(\.description) == sorted)
        #expect(PatchVersion("7_42a") == PatchVersion("7.42a"))
        #expect(PatchVersion("7_06d")?.description == "7.06d")
        #expect(PatchVersion("") == nil)
        #expect(PatchVersion("7") == nil)
        #expect(PatchVersion("latest") == nil)
    }

    @Test func emptyAndUnknownItemSlotsAreNil() throws {
        let data = try fixtureData()
        #expect(data.item(id: 0) == nil)
        #expect(data.item(id: 99_999) == nil)
        #expect(data.item(key: "not_an_item") == nil)
    }

    @Test func gameModeAndLobbyNames() throws {
        let data = try fixtureData()
        #expect(data.gameMode(id: 23)?.name == "Turbo")
        #expect(data.gameMode(id: 23)?.isBalanced == false)
        #expect(data.gameMode(id: 22)?.name == "All Pick") // from gameModeNames.json
        #expect(data.gameMode(id: 1)?.name == "All Pick")
        #expect(data.lobbyType(id: 7)?.name == "Ranked")
        #expect(data.lobbyType(id: 0)?.name == "Unranked")
        #expect(data.gameMode(id: 999) == nil)
    }

    @Test func tidiesKeys() {
        #expect(displayName(fromKey: "game_mode_captains_mode", prefix: "game_mode_") == "Captains Mode")
        #expect(displayName(fromKey: "odd", prefix: "game_mode_") == "Odd")
    }

    @Test func patches() throws {
        let data = try fixtureData()
        #expect(data.patch(id: 61)?.name == "7.42")
        #expect(data.patches.map(\.id) == [60, 61])
        let december = Date(timeIntervalSince1970: 1_797_180_091) // 2026-12
        #expect(data.patch(at: december)?.name == "7.42")
        let april = try #require(GameData.parseDate("2026-04-01T00:00:00Z"))
        #expect(data.patch(at: april)?.name == "7.41")
        #expect(data.patch(at: .distantPast) == nil)
    }

    @Test func manifest() throws {
        let data = try fixtureData()
        #expect(data.manifest.version == PatchVersion("7.42a"))
        #expect(data.manifest.patch == "7.42")
        #expect(data.manifest.patchID == 61)
        #expect(data.manifest.constantsVersion == "10.10.0")
        #expect(data.manifest.formatVersion == 3)
    }

    /// Every patch that ships in the app decodes and agrees with its manifest.
    @Test func bundledDataLoads() throws {
        let library = GameDataLibrary.bundled
        for patch in library.patches {
            let snapshot = library.snapshot(forPatchID: patch.patchID)
            #expect(snapshot.isExactPatch)
            let data = snapshot.data
            #expect(data.manifest.version == snapshot.patch.version)
            #expect(data.manifest.patchID == patch.patchID)
            #expect(data.patch(id: patch.patchID)?.name == data.manifest.patch)
            #expect(data.items.count > 300)
            #expect(data.item(key: "black_king_bar")?.abilities.isEmpty == false)
            #expect(data.gameMode(id: 23)?.name == "Turbo")
            #expect(data.heroes.count > 100)
            #expect(data.hero(id: 1)?.localizedName == "Anti-Mage")
            #expect(data.abilities.count > 2000)
            #expect(data.ability(id: 5003)?.key == "antimage_mana_break")
            #expect(data.patchNotes.last?.version == data.manifest.version)

            // Every hero has a kit whose abilities all resolve.
            #expect(Set(data.heroKits.keys) == Set(data.heroes.keys))
            for kit in data.heroKits.values {
                #expect((kit.abilityKeys + kit.talents.map(\.key)).allSatisfy { data.ability(key: $0) != nil }, "hero \(kit.heroID)")
                #expect([10, 15, 20, 25].allSatisfy { kit.talents(tier: $0).count == 2 }, "hero \(kit.heroID)")
            }
        }
        #expect(GameData.current.manifest.version == library.patches.last?.version)
    }

    /// Every hero portrait and icon, and nearly every item icon, is bundled.
    @Test func bundledImages() throws {
        let data = GameData.current
        let bkb = try #require(data.item(key: "black_king_bar"))
        let icon = try #require(bkb.bundledImageURL)
        #expect(icon.lastPathComponent == "black_king_bar.png")
        #expect(FileManager.default.fileExists(atPath: icon.path))

        let antiMage = try #require(data.hero(id: 1))
        #expect(antiMage.bundledImageURL?.lastPathComponent == "antimage.jpg")
        #expect(antiMage.bundledIconURL?.pathComponents.suffix(2) == ["icons", "antimage.png"])

        #expect(data.heroes.values.allSatisfy { $0.bundledImageURL != nil && $0.bundledIconURL != nil })
        let withImages = data.items.values.filter { $0.imagePath != nil }
        let missing = withImages.filter { $0.bundledImageURL == nil }
        // A handful of retired items have no image on the CDN.
        #expect(missing.count < 10, "Missing icons: \(missing.map(\.key))")
        #expect(data.manifest.imageCount ?? 0 > 600)
    }

    @Test func assetPaths() {
        #expect(GameAssets.relativePath(for: "/apps/dota2/images/dota_react/items/bkb.png?t=1") == "items/bkb.png")
        #expect(GameAssets.relativePath(for: "/apps/dota2/images/dota_react/heroes/icons/am.png?") == "heroes/icons/am.png")
        #expect(GameAssets.relativePath(for: "/somewhere/else.png") == nil)
        #expect(GameAssets.bundledURL(forPath: "/apps/dota2/images/dota_react/items/not_real.png") == nil)
    }
}
