# Game data plan

Status: plan, not implemented (except heroes, see "What exists today").
Written 2026-12-13, against dotaconstants 10.10.0 (published 2026-12-10,
current patch 7.42, OpenDota patch id 61).

This is the plan for the reference database inside Highground: the static
and semi-static Dota 2 data (heroes, items, abilities, talents, facets, game
modes, patches and so on) that match screens, the stats engine, benchmarks,
trends and the coach all look things up in. It covers where the data comes
from, how it is modelled in `HighgroundCore`, how the app stores it, how it is
versioned and refreshed, and in what order to build it.

Per-match and per-player data (matches, player profiles, parsed logs) is a
separate store. It only *references* this data by id or key, see section 5.

---

## 1. Principles

1. **Ids and keys in, names out.** OpenDota match data is full of numeric ids
   (`hero_id`, `item_0`, `game_mode`, ability ids) and string keys
   (`purchase_log` item names). Stored matches keep the raw ids. Names, costs
   and icons are always resolved through the game data at read time, so a
   refresh fixes every screen and no match needs rewriting.
2. **Data, not code.** Nothing Valve can change in a patch is a Swift literal.
   The only hand-written tables are ones Valve hasn't changed in years (rank
   medal names) and Highground's own judgements (e.g. "this item is a support
   item"), and both live in JSON files, not in code.
3. **Core owns the shapes, the app owns the storage.** `HighgroundCore` defines
   plain value types, decoders for the dotaconstants JSON shape, and a single
   immutable `GameData` snapshot with lookup functions. The app stores it in
   SwiftData and hands a `GameData` to the stats engine. The Kotlin port
   reuses the same JSON, the same decoders (translated) and the same fixtures.
4. **One snapshot per calculation.** The stats engine takes a `GameData` value
   as an argument. It never fetches, so every calculation is reproducible from
   fixtures.
5. **Never lose working data.** A failed or partial refresh keeps the previous
   data. The new snapshot replaces the old one only once every catalog it
   needs has decoded.

---

## 2. What exists today

Built by the hero-database work (2026-12-13), and this plan builds on it:

- `HighgroundCore/Models/Hero.swift`: `Hero` value type with `Attribute`
  (`str/agi/int/all`), `AttackType`, roles, aliases, image paths, base `Stats`.
  `Hero.groupedByAttribute(_:)`.
- `OpenDotaClient.heroes()`: `GET /constants/heroes`, decoded via `HeroDTO`.
- `Highground/Data/HeroRecord.swift`: SwiftData `HeroRecord` (unique `id`,
  indexed `primaryAttributeRaw`, nested stats stored as a JSON blob) and
  `CatalogSyncState` (one row per catalog: `syncedAt`, `formatVersion`).
- `Highground/Data/HeroCatalog.swift`: `@Observable` catalog that loads from
  the store, refreshes when empty, older than 24 h or on a format bump,
  upserts by id and deletes heroes OpenDota stopped listing.
- `Item` exists in Core as a stub (`id`, `name`).

The pattern (Core value type → DTO in `OpenDotaClient` → `@Model` record with
scalar indexed fields + JSON blob for nested data → `@Observable` catalog →
`CatalogSyncState` row) is the template for every other catalog below.

---

## 3. Sources

### 3.1 OpenDota constants (primary)

`GET https://api.opendota.com/api/constants/{resource}` serves the files of the
[`odota/dotaconstants`](https://github.com/odota/dotaconstants) package
(`build/*.json`). No key, counts against the normal rate limit. The package is
also on npm (`dotaconstants`), which is a handy way to pull a full snapshot
for bundling and fixtures, and its version number is a cheap "did anything
change" signal (see 7.2).

Resources and their shape as of 10.10.0:

| Resource | Size | Keyed by | What's in it |
|---|---|---|---|
| `heroes` | 130 KB | hero id (string) | 128 heroes: name, localized name, primary attr, attack type, roles, aliases, img/icon, base stats, `cm_enabled` |
| `hero_abilities` | 250 KB | hero internal name | per hero: ability names in slot order, 8 talents `{name, level 1–4}` (level 1 = the level-10 talent tier … 4 = level 25), facets `{id, name, title, description, icon, color, gradient_id, deprecated}` |
| `abilities` | 2.0 MB | ability internal name | ~3,190 abilities incl. talents (`special_bonus_*`) and item abilities: `dname`, `desc`, `behavior`, `dmg_type`, `bkbpierce`, `dispellable`, `cd`, `mc`, `attrib[]`, `is_innate`, `img`, `lore` |
| `ability_ids` | 140 KB | ability id | id → internal name (needed for `ability_upgrades_arr`) |
| `aghs_desc` | 80 KB | (array by hero) | Aghanim's Scepter and Shard upgrade text per hero |
| `items` | 500 KB | item internal name | 522 entries incl. recipes: `id`, `dname`, `cost`, `qual` (component/common/rare/epic/artifact/consumable/secret_shop), `components` (names), `created`, `cd`, `mc`, `hc`, `charges`, `attrib[]`, `abilities[]`, `behavior`, `img`, `lore` |
| `item_ids` | 17 KB | item id | id → internal name (match item slots use ids, purchase logs use names) |
| `item_colors` | tiny | quality | display colour per `qual` |
| `game_mode` | 2 KB | id | `{id, name: "game_mode_turbo", balanced}` |
| `lobby_type` | 1 KB | id | `{id, name: "lobby_type_ranked", balanced}` |
| `region` | tiny | region id | region id → name ("EUROPE") |
| `cluster` | 1 KB | cluster id | match `cluster` → region id |
| `patch` | 5 KB | array | `{name: "7.42", date, id: 61}`, 62 entries. Letter patches (7.42a) are **not** listed |
| `patchnotes` | 2.8 MB | "7_42a" | general / items / heroes change lines per patch, letter patches included |
| `permanent_buffs` | tiny | id | Moon Shard, Scepter, Shard, Tome, Flesh Heap, Duel… (match `permanent_buffs`) |
| `xp_level` | tiny | array | cumulative XP for levels 1–30 |
| `ancients` | tiny | unit name | which neutral camps are ancients |
| others | | | `chat_wheel`, `hero_lore`, `countries`, `order_types`, `player_colors`, `skillshots`, `neutral_abilities`: not needed (section 9) |

Not in dotaconstants, so handled elsewhere:

- **Rank medals.** Matches and profiles carry `rank_tier` (tens digit = medal
  1 Herald … 8 Immortal, ones digit = stars) and `leaderboard_rank`. Medal
  names and icons are a tiny Highground table (section 4.4).
- **Neutral item tiers.** 10.10.0's `items.json` has no `tier` field (the
  neutral system has changed shape over recent patches). Neutral items still
  resolve by id; tiers are left out until a source is confirmed.
- **Roles/positions.** Position 1–5 is computed per match (OpenDota
  `lane_role`, `is_roaming`, farm share), not a constant. The rules belong to
  the stats engine, not here.

### 3.2 OpenDota aggregates (semi-static)

These change continuously rather than per patch, so they're cached with a
shorter lifetime and kept apart from constants:

| Endpoint | What | Use |
|---|---|---|
| `GET /benchmarks?hero_id=` | percentile values per hero for GPM, XPM, kills/min, last hits/min, hero damage/min, hero healing/min, tower damage | first benchmark source for the stats engine |
| `GET /heroStats` | per hero, picks and wins per rank bracket (1–8), Turbo, pro | hero win-rate context, "meta" notes |
| `GET /heroes/{id}/itemPopularity` | popular items by game phase | later: item build comparisons |
| `GET /scenarios/itemTimings`, `/scenarios/laneRoles` | win rate by item timing / lane | later: timing benchmarks |

Shapes need checking against a live response when each is built (the
OpenDota host wasn't reachable from the planning session). OpenDota
benchmarks are **not** split by rank bracket, role or game mode, which matters
for Turbo (section 8).

### 3.3 STRATZ (optional, later)

GraphQL, needs a token. Useful only for what OpenDota lacks: rank-bracketed
and position-split hero stats, and richer per-match data. Not needed for any
phase below; revisit if OpenDota benchmarks prove too coarse.

---

## 4. Core model (`HighgroundCore`)

New folder `HighgroundCore/Sources/HighgroundCore/GameData/`. All types are
`Sendable, Hashable, Codable`, Foundation only. Sketches, not final APIs:

### 4.1 Entities

```swift
// Existing, unchanged.
struct Hero { id, name, localizedName, primaryAttribute, attackType, roles, aliases, imagePath, iconPath, stats }

// Replaces the current Item stub.
struct Item {
    let id: Int
    let key: String              // "black_king_bar" (purchase logs use this)
    let name: String             // "Black King Bar"
    let cost: Int                // 0 for wards etc.
    let quality: Quality?        // component, common, rare, epic, artifact, consumable, secretShop
    let components: [String]     // item keys; empty for basics
    let isRecipe: Bool           // key starts with "recipe_"
    let cooldown: Double?; let manaCost: Double?
    let imagePath: String?
}

struct Ability {
    let id: Int?                 // from ability_ids
    let key: String              // "antimage_mana_break"
    let name: String             // "Mana Break"
    let description: String?
    let behavior: [String]; let damageType: String?
    let piercesSpellImmunity: Bool?; let isInnate: Bool
    let imagePath: String?
    // attrib[] kept as raw key/value pairs, only decoded when a screen needs it
}

struct HeroKit {                 // from hero_abilities, keyed by hero id
    let heroID: Int
    let abilityKeys: [String]    // slot order
    let talents: [Talent]        // Talent { abilityKey, tier: 10/15/20/25 }
    let facets: [Facet]          // Facet { index, key, title, description, icon, color, isDeprecated }
    let scepter: String?; let shard: String?   // from aghs_desc
}
```

### 4.2 Lookup tables

```swift
struct GameModeInfo  { id, key ("game_mode_turbo"), name ("Turbo"), isBalanced }
struct LobbyTypeInfo { id, key, name, isBalanced }
struct Region        { id, name }               // + cluster → region map
struct Patch         { id: 61, name: "7.42", releasedAt: Date }
struct PermanentBuff { id, key, name }
struct RankMedal     { tier 1...8, name, starsMax }   // Highground table
// xp_level as [Int]
```

Display names for game modes and lobby types ("Turbo", "Ranked") aren't in
the constants (only keys), so a small `gameModeNames.json` with English names
sits beside the rank table. Unknown keys fall back to a tidied key.

The existing `GameMode` enum (`ranked / turbo / other`) stays: it's the
*analysis bucket*, derived from game mode + lobby type ids. `GameModeInfo` is
the full catalog used for display.

### 4.3 The snapshot

```swift
public struct GameData: Sendable {
    public let heroes: [Int: Hero]
    public let items: [Int: Item]          // + itemsByKey: [String: Item]
    public let abilities: [String: Ability] // + abilityKeysByID: [Int: String]
    public let heroKits: [Int: HeroKit]
    public let gameModes: [Int: GameModeInfo]
    public let lobbyTypes: [Int: LobbyTypeInfo]
    public let regions: [Int: Region]; public let clusterRegions: [Int: Int]
    public let patches: [Patch]            // sorted by date
    public let permanentBuffs: [Int: PermanentBuff]
    public let xpPerLevel: [Int]
    public let annotations: Annotations    // section 4.4
    public let versions: [Catalog: CatalogVersion]

    func hero(_ id: Int) -> Hero?
    func item(id: Int) -> Item?;  func item(key: String) -> Item?
    func ability(id: Int) -> Ability?
    func patch(at date: Date) -> Patch?    // matches without a patch field
    func level(forXP xp: Int) -> Int
    func buildCost(of item: Item) -> Int   // cost incl. recipe; sanity check
    func medal(rankTier: Int?) -> (RankMedal, stars: Int)?
}
```

Each catalog can be missing (e.g. abilities not downloaded yet). Lookups
return `nil` and callers show a placeholder ("Hero #138") rather than failing.

Decoders for each dotaconstants file live in Core (`GameData/Decoding/`),
taking `Data` and returning entities. `OpenDotaClient` gains one generic
`constants(_ resource: String) -> Data` call plus typed wrappers. Keeping the
decoders in Core means the app, the tests and the Kotlin port all read the
same raw JSON the same way.

### 4.4 Highground annotations

Highground's own judgements, as JSON resources in Core, keyed by item/hero
keys so they survive id changes:

- `rankMedals.json`: tier → name (Herald, Guardian, Crusader, Archon, Legend,
  Ancient, Divine, Immortal).
- `gameModeNames.json`: display names.
- `itemCategories.json`: which items count as **support** (wards, sentries,
  smoke, dust, gem, Glimmer, Force, etc.), **core**, **consumable**,
  **boots**. Needed for "gold spent on support items" and "core item timings".
  `qual` and cost get most of the way; the file holds the exceptions.

These are reviewed each major patch (a checklist item, see 7.4).

---

## 5. How match and player data refer to it

| Match/player field (OpenDota) | Resolves via |
|---|---|
| `hero_id` | `heroes` |
| `item_0…5`, `backpack_0…2`, `item_neutral` | `items` by id |
| `purchase_log[].key`, `first_purchase_time`, `item_uses` | `items` by key |
| `ability_upgrades_arr` (ids, in level order) | `ability_ids` → `abilities`; talents are abilities named `special_bonus_*`, tier from `hero_abilities` |
| `hero_variant` (facet, verify field name and 1-based index) | `hero_abilities[hero].facets` |
| `permanent_buffs[].permanent_buff` | `permanent_buffs` |
| `game_mode`, `lobby_type` | `game_mode`, `lobby_type`; also bucket into `GameMode` |
| `region` / `cluster` | `region`, `cluster` |
| `patch` (match detail only) or `start_time` | `patch` (by id, else by date) |
| `xp_t[]`, `level` | `xp_level` |
| `rank_tier`, `average_rank` | `rankMedals.json` |

Rules for the match store (built in the data phase, weeks 2–3):

- Store the raw ids and keys exactly as OpenDota sends them. Never store
  resolved names, costs or images on a match.
- Store `patchID` on every match (from `patch`, or derived from `start_time`
  when only the summary is available). Trends and benchmarks split on it.
- When a match references an id the game data doesn't have (new hero or item
  the day a patch lands), trigger a forced refresh of that catalog and show a
  placeholder meanwhile.

---

## 6. App storage (SwiftData)

Two kinds of storage, following the hero pattern where it pays off:

**Records for catalogs the UI browses and searches.** `HeroRecord` (exists)
and a new `ItemRecord` (unique `id`, unique `key`, indexed `qualityRaw`,
`name`, `cost`, `components` as `[String]`, nested details as a JSON blob).
Abilities could follow later if an ability browser is wanted.

**Raw payloads for everything else.** One generic model:

```swift
@Model final class CatalogPayload {
    @Attribute(.unique) var catalog: String   // "abilities", "hero_abilities", "game_mode"…
    @Attribute(.externalStorage) var json: Data   // the response body as received
}
```

Abilities (2 MB), hero kits, patches and the small lookup tables are only
ever needed whole, in memory, by the snapshot. Storing the body as received
means no per-field schema to migrate, and Core's decoders do the work. This
also makes "format version" bumps for these catalogs free: the stored JSON is
re-decoded rather than re-downloaded.

**Sync state.** Generalise the existing `CatalogSyncState` (one row per
catalog) with two fields: `sourceVersion` (dotaconstants version or patch
name the data came from) and `etag` (if OpenDota sends one). Adding optional
fields is a lightweight SwiftData migration.

**One entry point.** A `GameDataStore` (`@Observable`, app target) owns the
catalogs (`HeroCatalog` stays as is and becomes one of them), runs refreshes,
and publishes the current `GameData` snapshot. Views keep using
`HeroCatalog` / an `ItemCatalog` from the environment; the stats engine and
coach take `gameDataStore.snapshot`.

**Separate store files.** Put game data in its own SwiftData configuration
(`GameData.store`) and match/player data in another (`Highground.store`).
Game data can always be re-downloaded, so its store keeps today's "delete and
rebuild if it won't open" behaviour from `HighgroundApp.makeContainer()`.
Match data can't always be re-fetched cheaply (parse requests, rate limits),
so its store gets a real migration plan. This resolves the comment in
`makeContainer()` before the match store exists.

---

## 7. Versioning and refresh

### 7.1 Three kinds of version

1. **Format version** (per catalog, ours): bumped when our model or decoder
   changes. Exists today in `CatalogSyncState`.
2. **Source version**: which patch / dotaconstants release the data reflects.
   Shown in Settings ("Game data: 7.42a, updated 2 days ago").
3. **Patch id on each match**, so results can be grouped per patch.

### 7.2 When to refresh

| Catalog group | Trigger |
|---|---|
| Heroes, items, item ids, game modes, lobby types, regions, buffs, xp | daily check, as `HeroCatalog` does today (all small) |
| Abilities, ability ids, hero kits, aghs | when the patch changes, plus a weekly re-download to catch letter patches |
| Patch list | daily (5 KB); a new entry triggers a refresh of everything |
| Patch notes | when the patch changes, and only once phase G4 exists |
| Benchmarks, heroStats | per hero on first use, then weekly |
| Any catalog | immediately when a match references an unknown id |
| All | pull-to-refresh in Settings → Game data |

Letter patches (7.42a, 7.42b) change items and abilities but don't appear in
`/constants/patch`. Options for spotting them, cheapest first: the weekly
re-download above (recommended to start); conditional requests if OpenDota
returns `ETag`s (check when building); or the npm registry's
`dotaconstants/latest` version as the change signal (one more host).

### 7.3 Order and atomicity

Refresh catalogs independently and in parallel (rate limit: ~60/min, so
one call each is fine). Each catalog saves only when its payload decodes.
The `GameData` snapshot is rebuilt after a refresh round, from whatever is
stored. Hero kit / ability mismatches across catalogs (one refreshed, one
failed) degrade to `nil` lookups, never crashes.

### 7.4 Each major patch (manual checklist)

- Glance at the item categories file for new support items.
- Re-run the golden fixtures with fresh constants; refresh fixtures if a
  calculation legitimately changed (e.g. an item's cost).
- Update the bundled snapshot (7.5).

### 7.5 Bundled vs fetched

Recommended: **bundle a snapshot, then fetch.** Ship the dotaconstants files
the app uses (heroes, items, item ids, hero kits, ability ids, abilities,
game modes, lobby types, regions, clusters, patches, buffs, xp; about 3 MB
uncompressed) as app resources. On first launch they seed the store, so match
screens work offline and before the first download. Fetched data always
replaces them. A script (`scripts/update-game-data.sh`) pulls the latest
dotaconstants from npm into the bundle and the test fixtures in one go.

This sits fine with "never hard-coded": the snapshot is data that gets
replaced, not literals the code depends on. The alternative, fetch-only, is
what exists today for heroes; it's simpler but shows "No heroes yet" until the
first download succeeds.

---

## 8. Which features need what

| Feature | Needs | Phase |
|---|---|---|
| Matches list | heroes, game modes / lobby types, patch | G0–G1 |
| Match detail | items (final build, backpack, neutral), permanent buffs, rank medals, region, facets, abilities + talents (skill build), xp levels | G1–G2 |
| Heroes tab | heroes (done), hero kits (abilities, talents, facets) for a hero page | G0, G2 |
| StatsEngine per match | heroes (attribute, roles), items (cost, components, categories) for item timings and support gold, xp levels for level-at-minute, game mode bucket, patch | G1–G3 |
| Benchmarks | OpenDota `/benchmarks` per hero; Eduard's own history per hero/role/mode as the second benchmark; rank medal for bracket context; `heroStats` for hero win rate per bracket | G3 |
| Trends | patch (split by patch), game mode bucket, hero attribute/roles for grouping | G1, G3 |
| Coach | short display names only (hero, items, facet title, talent names), patch notes lines for the hero and its core items | G1–G2, G4 |

Two things the coach and benchmarks depend on that the data can't give:

- **Turbo benchmarks.** OpenDota's percentiles mix all modes. Turbo GPM/XPM
  are much higher, so for Turbo matches the stats engine should benchmark
  against Eduard's own Turbo history first and label global benchmarks as
  "all modes".
- **Role-aware benchmarks.** Percentiles are per hero, not per position. A
  position-5 Lion and a mid Lion get the same benchmark. Own-history split by
  computed position fixes this for Eduard; STRATZ is the fallback.

Token budget: the coach gets names, not descriptions. A per-match prompt
needs roughly hero + facet + 6 items + 4 talents + benchmark gaps, well
inside the 4K on-device budget. Ability descriptions and patch notes only go
to the cloud model for weekly reviews.

---

## 9. Phases

Phase numbers are for this plan; they slot into PLAN.md's roadmap as noted.

**G0: Heroes** (in progress, separate thread). Hero model, store, Heroes tab.

**G1: Match essentials** (PLAN weeks 2–3, with the match store)
- Core: full `Item`, `GameModeInfo`, `LobbyTypeInfo`, `Region`, `Patch`,
  `PermanentBuff`, `RankMedal`; decoders; `GameData` snapshot with the G1
  catalogs; `rankMedals.json`, `gameModeNames.json`.
- App: `ItemRecord` + `ItemCatalog`; `CatalogPayload`; extended
  `CatalogSyncState`; `GameDataStore`; split store files.
- Bundled snapshot + update script (if decision 1 is "bundle").
- Fixtures: trimmed copies of each constants file.

**G2: Builds** (PLAN weeks 2–3, match detail)
- Core: `Ability`, `HeroKit` (abilities, talents, facets, aghs).
- Decode `ability_upgrades_arr`, `hero_variant`, `permanent_buffs` in match
  detail.
- Hero page: abilities, talents by tier, facets.

**G3: Stats inputs** (PLAN weeks 4–5)
- `itemCategories.json`; `buildCost`, `level(forXP:)`, item timing helpers.
- Benchmarks client + cache (`BenchmarkRecord` per hero, weekly), `heroStats`.
- Golden fixtures for every calculation that touches game data.

**G4: Coach context** (PLAN weeks 6–7)
- Patch notes: download once per patch, keep only lines for heroes and items
  Eduard plays, feed to weekly reviews ("Lion's Finger damage was reduced
  in 7.42a").

**Not planned:** chat wheel, lore, countries, order types, player colours,
skillshots, neutral creep abilities. Easy to add later through
`CatalogPayload` if a feature wants them.

---

## 10. Testing and the Kotlin port

- Fixtures: a trimmed copy of each constants file (a few heroes, a BKB with
  its components, Anti-Mage's kit, all game modes) in
  `HighgroundCore/Tests/HighgroundCoreTests/Fixtures/constants/`.
- Decoder tests per file, including missing optional fields and unknown enum
  values (new `qual`, new attribute).
- `GameData` lookup tests: id ↔ key, patch by date, level by XP, medal by
  `rank_tier`, unknown ids return `nil`.
- Stats engine tests always build `GameData` from fixtures, never from the
  network or the live store.
- The Kotlin port reuses the fixtures and this document's shapes; the JSON
  annotation files are shared as-is.

---

## 11. Decisions needed

1. **Bundle a snapshot or fetch only?** Recommended: bundle (section 7.5).
2. **Benchmark source for the stats engine.** Recommended: OpenDota
   `/benchmarks` plus Eduard's own history (and own history first for Turbo),
   with STRATZ only if that proves too coarse.
3. **Historical accuracy.** Old matches will show current-patch item names
   and costs. Recommended: accept it, and split stats by patch instead of
   keeping old constants.

## 12. Risks

- OpenDota constants occasionally lag a patch by a day or two. The
  unknown-id refresh and placeholders cover it.
- dotaconstants shapes drift (the neutral item `tier` field is already gone).
  Decoders treat every field as optional and the fixtures catch changes.
- Valve asset terms for item and ability icons, same as hero portraits
  (PLAN.md section 7): check before going public.
