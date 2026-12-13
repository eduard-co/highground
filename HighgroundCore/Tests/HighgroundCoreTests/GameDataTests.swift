import Foundation
import Testing
@testable import HighgroundCore

/// Decodes trimmed constants from Fixtures/constants and checks the bundled data.
@Suite struct GameDataTests {
    private func constants(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/constants"))
        return try Data(contentsOf: url)
    }

    private func fixtureData() throws -> GameData {
        try GameData(
            manifest: constants("manifest"),
            items: constants("items"),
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
        #expect(data.manifest.patch == "7.42")
        #expect(data.manifest.patchID == 61)
        #expect(data.manifest.constantsVersion == "10.10.0")
        #expect(data.manifest.formatVersion == 1)
    }

    /// The files that ship in the app decode and agree with their manifest.
    @Test func bundledDataLoads() {
        let data = GameData.bundled
        #expect(data.items.count > 300)
        #expect(data.item(key: "black_king_bar") != nil)
        #expect(data.gameMode(id: 23)?.name == "Turbo")
        #expect(data.patch(id: data.manifest.patchID)?.name == data.manifest.patch)
        #expect(data.heroes.count > 100)
        #expect(data.hero(id: 1)?.localizedName == "Anti-Mage")
    }

    /// Every hero portrait and icon, and nearly every item icon, is bundled.
    @Test func bundledImages() throws {
        let data = GameData.bundled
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
