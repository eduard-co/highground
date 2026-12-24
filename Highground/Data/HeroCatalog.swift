import Foundation
import HighgroundCore
import Observation

/// The heroes of the newest bundled patch, for screens that aren't about one
/// match (the Heroes tab, the match list). Nothing is downloaded; a new patch
/// arrives with an app update. A match page uses its own patch's heroes
/// instead (`GameData.snapshot(for:)`).
@Observable
final class HeroCatalog {
    let heroes: [Int: Hero]
    /// The patch the heroes are from, e.g. "7.42a".
    let patchVersion: PatchVersion

    init(gameData: GameData = .current) {
        heroes = gameData.heroes
        patchVersion = gameData.manifest.version
    }

    func hero(id: Int) -> Hero? { heroes[id] }

    /// Heroes grouped by primary attribute, each group sorted by name.
    var byAttribute: [Hero.Attribute: [Hero]] { Hero.groupedByAttribute(heroes.values) }
}
