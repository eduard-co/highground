import Foundation
import HighgroundCore
import SwiftData

/// A hero as stored in the app's database. Mirrors `HighgroundCore.Hero`;
/// convert with `init(_:)` / `hero`. The primary attribute is stored as its
/// raw OpenDota value so heroes can be queried by category.
@Model
final class HeroRecord {
    #Index<HeroRecord>([\.primaryAttributeRaw])

    @Attribute(.unique) var id: Int
    var name: String
    var localizedName: String
    /// `str`, `agi`, `int` or `all`.
    var primaryAttributeRaw: String
    var attackTypeRaw: String?
    var roles: [String]
    var aliases: [String]
    var imagePath: String?
    var iconPath: String?
    /// `Hero.Stats` as JSON. Stored encoded rather than as a SwiftData
    /// composite attribute, which fails to read back when every field is nil.
    var statsData: Data
    /// When this record was last written from OpenDota.
    var updatedAt: Date

    init(_ hero: Hero, updatedAt: Date = .now) {
        self.id = hero.id
        self.name = hero.name
        self.localizedName = hero.localizedName
        self.primaryAttributeRaw = hero.primaryAttribute.rawValue
        self.attackTypeRaw = hero.attackType?.rawValue
        self.roles = hero.roles
        self.aliases = hero.aliases
        self.imagePath = hero.imagePath
        self.iconPath = hero.iconPath
        self.statsData = Self.encode(hero.stats)
        self.updatedAt = updatedAt
    }

    func update(from hero: Hero, at date: Date) {
        name = hero.name
        localizedName = hero.localizedName
        primaryAttributeRaw = hero.primaryAttribute.rawValue
        attackTypeRaw = hero.attackType?.rawValue
        roles = hero.roles
        aliases = hero.aliases
        imagePath = hero.imagePath
        iconPath = hero.iconPath
        statsData = Self.encode(hero.stats)
        updatedAt = date
    }

    var primaryAttribute: Hero.Attribute {
        Hero.Attribute(rawValue: primaryAttributeRaw) ?? .universal
    }

    var hero: Hero {
        Hero(
            id: id,
            name: name,
            localizedName: localizedName,
            primaryAttribute: primaryAttribute,
            attackType: attackTypeRaw.flatMap(Hero.AttackType.init(rawValue:)),
            roles: roles,
            aliases: aliases,
            imagePath: imagePath,
            iconPath: iconPath,
            stats: stats
        )
    }

    var stats: Hero.Stats {
        (try? JSONDecoder().decode(Hero.Stats.self, from: statsData)) ?? Hero.Stats()
    }

    private static func encode(_ stats: Hero.Stats) -> Data {
        (try? JSONEncoder().encode(stats)) ?? Data("{}".utf8)
    }
}

/// Tracks when a catalog (heroes now; items later) was last synced, and with
/// which format version, so a model change can force a fresh download.
@Model
final class CatalogSyncState {
    @Attribute(.unique) var catalog: String
    var syncedAt: Date
    var formatVersion: Int

    init(catalog: String, syncedAt: Date, formatVersion: Int) {
        self.catalog = catalog
        self.syncedAt = syncedAt
        self.formatVersion = formatVersion
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [HeroRecord.self, CatalogSyncState.self]
}
