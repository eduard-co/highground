import Foundation

// The shapes of OpenDota's constants files (dotaconstants), full or trimmed by
// scripts/update-game-data.sh. The source mixes types: a value can be a
// string or a list, a number or `false`. So these decoders treat a value of
// an unexpected type as missing instead of failing the whole file.

extension KeyedDecodingContainer {
    /// The value if it's there and has this type, else `nil`.
    fileprivate func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        try? decodeIfPresent(type, forKey: key)
    }

    /// Text that isn't empty.
    fileprivate func text(_ key: Key) -> String? {
        lenient(String.self, key).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `"a"`, `["a", "b"]`, or a number; empty for anything else.
    fileprivate func texts(_ key: Key) -> [String] {
        lenient(TextList.self, key)?.values ?? []
    }

    /// Numbers written as `"5"`, `5` or a list of either. Empty if any of them
    /// isn't a number, since dropping one would shift the levels.
    fileprivate func numbers(_ key: Key) -> [Double] {
        let texts = texts(key)
        let numbers = texts.compactMap(Double.init)
        return numbers.count == texts.count ? numbers : []
    }
}

private struct TextList: Decodable {
    let values: [String]

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let one = try? container.decode(Text.self) {
            values = one.value.isEmpty ? [] : [one.value]
        } else {
            values = try container.decode([Text].self).map(\.value)
        }
    }

    private struct Text: Decodable {
        let value: String

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let string = try? container.decode(String.self) {
                value = string
            } else {
                let number = try container.decode(Double.self)
                value = Int(exactly: number).map(String.init) ?? String(number)
            }
        }
    }
}

struct ItemDTO: Decodable {
    private let id: Int?
    private let make: @Sendable (Int, String) -> Item

    private enum CodingKeys: String, CodingKey {
        case id, dname, desc, cost, qual, img, components, abilities, attrib, notes, cd, mc, hc, charges
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenient(Int.self, .id)
        let name = c.text(.dname)
        let description = c.text(.desc)
        let cost = c.lenient(Int.self, .cost)
        let quality = c.text(.qual).flatMap(Item.Quality.init(rawValue:))
        let components = c.texts(.components)
        let abilities = c.lenient([AbilityDTO].self, .abilities) ?? []
        let attributes = c.lenient([AttributeDTO].self, .attrib) ?? []
        let notes = c.text(.notes)
        let cooldown = c.lenient(Double.self, .cd)
        let manaCost = c.lenient(Double.self, .mc)
        let healthCost = c.lenient(Double.self, .hc)
        let charges = c.lenient(Int.self, .charges)
        let image = c.text(.img)
        make = { id, key in
            Item(
                id: id,
                key: key,
                name: name ?? displayName(fromKey: key, prefix: "item_"),
                cost: cost,
                quality: quality,
                components: components,
                description: description,
                abilities: abilities.map { Item.Ability(kind: $0.type, name: $0.title, description: $0.description) },
                attributes: attributes.map(\.attribute),
                notes: notes,
                cooldown: cooldown,
                manaCost: manaCost,
                healthCost: healthCost,
                charges: charges,
                imagePath: image
            )
        }
    }

    func item(key: String) -> Item? { id.map { make($0, key) } }

    private struct AbilityDTO: Decodable {
        let type: String?
        let title: String?
        let description: String?
    }

    private struct AttributeDTO: Decodable {
        let attribute: Item.Attribute

        private enum CodingKeys: String, CodingKey { case key, display, value }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            attribute = Item.Attribute(
                key: try c.decode(String.self, forKey: .key),
                display: c.text(.display),
                values: c.texts(.value)
            )
        }
    }
}

struct AbilityDTO: Decodable {
    private let make: @Sendable (String) -> Ability

    private enum CodingKeys: String, CodingKey {
        case dname, desc, behavior, dmg_type, bkbpierce, dispellable, cd, mc, dmg, attrib, is_innate
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = c.text(.dname)
        let description = c.text(.desc)
        let behavior = c.texts(.behavior)
        let damageType = c.text(.dmg_type)
        let piercesBKB: Bool? = switch c.text(.bkbpierce) {
        case "Yes": true
        case "No": false
        default: nil
        }
        let dispellable = c.text(.dispellable)
        let cooldown = c.numbers(.cd)
        let manaCost = c.numbers(.mc)
        let damage = c.numbers(.dmg)
        let attributes = (c.lenient([AttributeDTO].self, .attrib) ?? []).map(\.attribute)
        let isInnate = c.lenient(Bool.self, .is_innate) ?? false
        make = { key in
            Ability(
                key: key, name: name, description: description, behavior: behavior,
                damageType: damageType, piercesBKB: piercesBKB, dispellable: dispellable,
                cooldown: cooldown, manaCost: manaCost, damage: damage,
                attributes: attributes, isInnate: isInnate
            )
        }
    }

    func ability(key: String) -> Ability { make(key) }

    private struct AttributeDTO: Decodable {
        let attribute: Ability.Attribute

        private enum CodingKeys: String, CodingKey { case key, header, value, generated }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            attribute = Ability.Attribute(
                key: try c.decode(String.self, forKey: .key),
                header: c.text(.header),
                values: c.texts(.value),
                isGenerated: c.lenient(Bool.self, .generated) ?? false
            )
        }
    }
}

/// An entry of `hero_abilities.json`, keyed by the hero's internal name.
/// Its facets are ignored: the game no longer has them.
struct HeroAbilitiesDTO: Decodable {
    let abilities: [String]
    let talents: [Talent]

    struct Talent: Decodable {
        let name: String
        /// 1–4 for the 10/15/20/25 tiers.
        let level: Int?

        var tier: Int? {
            guard let level, (1...4).contains(level) else { return nil }
            return 5 + level * 5
        }
    }

    private enum CodingKeys: String, CodingKey { case abilities, talents }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        abilities = c.texts(.abilities)
        talents = c.lenient([Talent].self, .talents) ?? []
    }
}

/// An entry of `aghs_desc.json`.
struct AghanimDTO: Decodable {
    let hero_id: Int
    let scepter: HeroKit.AghanimUpgrade?
    let shard: HeroKit.AghanimUpgrade?

    private enum CodingKeys: String, CodingKey {
        case hero_id
        case has_scepter, scepter_desc, scepter_skill_name, scepter_new_skill
        case has_shard, shard_desc, shard_skill_name, shard_new_skill
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hero_id = try c.decode(Int.self, forKey: .hero_id)
        func upgrade(_ has: CodingKeys, _ text: CodingKeys, _ skill: CodingKeys, _ new: CodingKeys) -> HeroKit.AghanimUpgrade? {
            guard c.lenient(Bool.self, has) == true else { return nil }
            return HeroKit.AghanimUpgrade(
                description: c.text(text), abilityName: c.text(skill), isNewAbility: c.lenient(Bool.self, new) ?? false
            )
        }
        scepter = upgrade(.has_scepter, .scepter_desc, .scepter_skill_name, .scepter_new_skill)
        shard = upgrade(.has_shard, .shard_desc, .shard_skill_name, .shard_new_skill)
    }
}

/// An entry of `patchnotes.json`, keyed by version ("7_42a").
struct PatchNotesDTO: Decodable {
    let general: [String]
    let items: [String: [String]]
    let heroes: [String: [String: [String]]]

    private enum CodingKeys: String, CodingKey { case general, items, heroes }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        general = c.texts(.general)
        items = (c.lenient([String: TextList].self, .items) ?? [:]).mapValues(\.values)
        heroes = (c.lenient([String: Sections].self, .heroes) ?? [:]).mapValues(\.lines)
    }

    /// Lines by section, or a plain list of lines (`misc`).
    private struct Sections: Decodable {
        let lines: [String: [String]]

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let sections = try? container.decode([String: TextList].self) {
                lines = sections.mapValues(\.values)
            } else {
                lines = ["general": try container.decode(TextList.self).values]
            }
        }
    }
}

struct ModeDTO: Decodable {
    let id: Int
    let name: String
    let balanced: Bool?
}

extension Patch {
    struct DTO: Decodable {
        let id: Int
        let name: String
        let date: Date
    }
}
