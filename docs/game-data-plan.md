# Game data plan

Status: partly built. Since 2026-12-24 the app has a per-patch database
starting at 7.42a: heroes, items, abilities, hero kits, patch notes and images
(task 004; see "What exists today"). The rest of this document is the plan as
written on 2026-12-13; where the two differ, "What exists today" is right.
Written 2026-12-13, against dotaconstants 10.10.0 (published 2026-12-10,
current patch 7.42, OpenDota patch id 61). Updated 2026-12-13 with Eduard's
decision: **game data ships inside the app only**, updated by hand each patch.

This is the plan for the reference database inside Highground: the static
and semi-static Dota 2 data (heroes, items, abilities, talents, facets, game
modes, patches and so on) that match screens, the stats engine, benchmarks,
trends and the coach all look things up in. It covers where the data comes
from, how it is modelled in `HighgroundCore`, how it ships with the app, how
it is updated each patch, and in what order to build it.

Per-match and per-player data (matches, player profiles, parsed logs) is a
separate store. It only *references* this data by id or key, see section 5.

---

## 1. Principles

1. **Ids and keys in, names out.** OpenDota match data is full of numeric ids
   (`hero_id`, `item_0`, `game_mode`, ability ids) and string keys
   (`purchase_log` item names). Stored matches keep the raw ids. Names, costs
   and icons are always resolved through the game data at read time, so a
   game data update fixes every screen and no match needs rewriting.
2. **Data, not code.** Nothing Valve can change in a patch is a Swift literal.
   The only hand-written tables are ones Valve hasn't changed in years (rank
   medal names) and Highground's own judgements (e.g. "this item is a support
   item"), and both live in JSON files, not in code.
3. **Core owns the shapes, the app owns the storage.** `HighgroundCore` defines
   plain value types, decoders for the dotaconstants JSON shape, and a single
   immutable `GameData` snapshot with lookup functions. The app loads it from
   the bundled files and hands a `GameData` to the stats engine. The Kotlin port
   reuses the same JSON, the same decoders (translated) and the same fixtures.
4. **One snapshot per calculation.** The stats engine takes a `GameData` value
   as an argument. It never fetches, so every calculation is reproducible from
   fixtures.
5. **Bundled only, no runtime dependency.** Game data ships in the app and is
   never downloaded at runtime (Eduard, 2026-12-13). The app works with
   OpenDota's constants service down. Only match and player data come from
   OpenDota at runtime. Patches land every few weeks, so the update is a
   manual step: run a script, check the summary, commit, ship a build
   (section 7).
6. **One seam for a later server.** Loading goes through a `GameDataSource`
   protocol, so a self-hosted data server (a maybe-later, if the app makes
   money) can replace the bundle without touching anything else (7.4).

---

## 2. What exists today

Built in task 004 (2026-12-24); details in [architecture.md](architecture.md),
"Game data":

- **Bundle:** one folder per patch under `Resources/GameData/patches/`, listed
  in `patches.json`, with shared game modes, lobby types, patch list and images.
- **Core:** `Hero`, full `Item`, `Ability`, `HeroKit` (ability slots, talents
  by tier, Scepter, Shard), `PatchNotes`, and `GameDataLibrary` for the lookup
  by patch. This covers the data side of G1, G2 and the patch notes of G4.
- **App:** `HeroCatalog` reads `GameData.current`; the match page uses its
  match's patch. The daily hero download, `HeroRecord`, `CatalogSyncState` and
  their store are gone.

Not built: regions, permanent buffs, XP table, rank medals, item categories,
benchmarks and hero stats, screens for abilities and talents, decoding a
match's skill build, and a `GameDataSource` protocol (`GameDataLibrary` takes a
load function, which is the seam a server would use).

Different from the sketches below: facets are left out, since the game no
longer has them, and ability ids are a lookup table rather than a field on
`Ability`. Ability icons aren't bundled, because no screen shows them yet and
they'd add an estimated 10 to 20 MB.

---

## 3. Sources

All sources below are read **at update time by the script** (section 7), on
Eduard's Mac, never by the app at runtime.

### 3.1 OpenDota constants (primary)

`GET https://api.opendota.com/api/constants/{resource}` serves the files of the
[`odota/dotaconstants`](https://github.com/odota/dotaconstants) package
(`build/*.json`). No key, counts against the normal rate limit. The same files
are on npm (`dotaconstants`, version 10.10.0 as of 2026-12-10), which is the
fallback if the API is down when updating, and whose version number shows
whether anything changed since the last update.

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

These change continuously rather than per patch. Under the bundled-only
decision they're snapshotted by the same update script each patch (128
benchmark calls, throttled, take a few minutes), so they age by a few weeks
at most between updates. Which of them to use is decision 2.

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

Each catalog can be missing (e.g. abilities before phase G2 bundles them). Lookups
return `nil` and callers show a placeholder ("Hero #138") rather than failing.

Decoders for each dotaconstants file live in Core (`GameData/Decoding/`),
taking `Data` and returning entities. The app never calls `/constants` at
runtime. Keeping the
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

These are reviewed in each per-patch update (section 7.2, step 4).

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
- Resolve a match's ids against **the game data of its own patch** (by
  `patchID`), falling back to the nearest older bundled patch, then to the
  oldest bundled one. See docs/match-database-design.md §10 (decision 3, per-patch data).
- When a match references an id the bundled data doesn't have (a new hero or
  item between a patch and the next app build), show a placeholder ("Hero
  #138") and, when the match's patch is newer than the bundled one, a small
  "game data is out of date" note. It's a reminder to run the update, not an
  error.

---

## 6. Where the data lives

**In the repo, as JSON.** The bundled files go in `HighgroundCore` as package
resources (`Sources/HighgroundCore/Resources/GameData/`), loaded with
`Bundle.module`, which is Foundation-only and fine for the Kotlin rule. One
copy then serves the app, the Core tests and, by copying the folder, the
Android port.

Planned layout as first sketched (flat). The built one has a folder per patch,
see docs/match-database-design.md §10.

```
Resources/GameData/
  manifest.json          source versions, patch, generated date, format version
  heroes.json  items.json  item_ids.json  hero_abilities.json
  abilities.json  ability_ids.json  aghs_desc.json
  game_mode.json  lobby_type.json  region.json  cluster.json
  patch.json  permanent_buffs.json  xp_level.json
  benchmarks.json  hero_stats.json       (G3, per decision 2)
  patchnotes.json                        (G4, recent patches only)
  rankMedals.json  gameModeNames.json  itemCategories.json   (ours, hand-edited)
  images/items/*.png              item icons (88×64)
  images/heroes/*.jpg             hero portraits (256×144, stored as JPEG)
  images/heroes/icons/*.png       hero minimap icons (32×32)
```

**Images are bundled too** (Eduard, 2026-12-13), so every screen works
offline. The script downloads each image path named in `heroes.json` and
`items.json` from Valve's CDN and stores it under `images/` with the CDN path
after `/apps/dota2/images/dota_react/`. `GameAssets` in Core maps an
`img`/`icon` path to the bundled file; the app falls back to the CDN only for
an image that isn't bundled. About 690 images, roughly 9 MB on disk. Player
avatars are per-user, so they aren't bundled; the app keeps the last
downloaded copy in its Caches folder. Shipping Valve's art publicly needs the
rules check in PLAN.md section 7.

The script trims what we never read (ability lore, item lore, old patch
notes), so `abilities.json` drops well under its 2 MB raw size. The files keep
dotaconstants' shape apart from removed fields, so the decoders and the
fixtures don't care whether a file came from the bundle or the API.

**In memory at runtime.** `GameDataLibrary` decodes each patch once, when it's
first needed, into the immutable snapshot (section 4.3). `HeroCatalog` is a
thin view over the newest one (heroes grouped by attribute). The data
is read-only and a few MB, so there's no reason to copy it into SwiftData.

**SwiftData is for match and player data only.** Since 2026-12-24 the store
holds only data that can't be re-created for free (fetched matches, parse
results). It has a real SwiftData migration plan and is never deleted to
recover from an error.

---

## 7. Versioning and updating

### 7.1 Versions

1. **Game data version**: `manifest.json` records the dotaconstants version,
   the newest patch including letter patches (e.g. `7.42a`, read from the
   newest `patchnotes` key), the date the script ran, and a `formatVersion`
   that's bumped when our trimming or file layout changes. Settings shows it
   ("Game data: 7.42a, 13 Dec 2026").
2. **Patch id on each match**, so stats and trends split per patch and the
   app can tell when a match is newer than the bundled data (section 5).

### 7.2 The per-patch update (manual, every few weeks)

Step-by-step guide: [UPDATING-GAME-DATA.md](UPDATING-GAME-DATA.md).

**Rule: every update refreshes everything about the current patch** (Eduard,
2026-12-13; per patch since 2026-12-24). One run of the script re-downloads
all of that patch's data files and all images and writes that patch's folder.
Nothing is updated piecemeal, and other patches' folders are never changed. The run stages everything in a temporary folder and
swaps it in only when all data files downloaded, so a failed run changes
nothing. The hand-edited files (`gameModeNames.json`, later `rankMedals.json`
and `itemCategories.json`) are carried over untouched.

One script, `scripts/update-game-data.sh`, run on the Mac when a patch drops:

1. Download each constants resource from OpenDota (`/constants/{name}`). (If
   the API is down, the `dotaconstants` npm package has the same files; the
   script doesn't fall back to it by itself.)
2. From G3: download benchmarks for every hero and `heroStats`, throttled to
   stay under ~60 requests/minute.
3. Trim unused fields, download every image named in the data, write the
   files and `manifest.json`.
4. Print what changed against the previous bundled patch: new or removed
   heroes, items and abilities, item cost changes, and how many descriptions
   changed. Later: new items missing from `itemCategories.json`.
5. Run `swift test --package-path HighgroundCore`. Golden fixtures that use
   their own trimmed copies keep passing; a test that decodes the full
   bundle catches shape changes from dotaconstants.

Then: review the summary, update `itemCategories.json` if needed, commit,
and ship a build (TestFlight for now). Letter patches (7.42a) are worth an
update too, since they change item and ability numbers; the patch list
doesn't show them but `patchnotes` and the npm version do.

### 7.3 Between updates

Nothing fetches. New heroes or items from a patch that isn't bundled yet show
as placeholders (section 5). Stats that depend on costs or benchmarks use the
bundled numbers until the next update, which is acceptable for a few weeks.

### 7.4 Later: our own data server

If the app makes money and manual builds per patch become a burden, a small
server can host the same folder (same files, same `manifest.json`). The app
then gets a `RemoteGameDataSource` that checks the server's manifest, downloads
newer files, and falls back to the bundle. Because the format and the
`GameDataSource` seam are already there, that's an addition, not a redesign.
The same server would also be where API keys live if the app goes public
(PLAN.md decision gate).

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

**G0: Heroes** (done 2026-12-13). Hero model and Heroes tab. Bundled data since 2026-12-24.

What's built of G1, G2 and G4 is listed in section 2.

**G1: Match essentials** (PLAN weeks 2–3, with the match store)
- Core: full `Item`, `GameModeInfo`, `LobbyTypeInfo`, `Region`, `Patch`,
  `PermanentBuff`, `RankMedal`; decoders; `GameData` snapshot with the G1
  catalogs; `rankMedals.json`, `gameModeNames.json`.
- Bundled data folder, `manifest.json`, `GameDataSource` + `GameData.bundled()`,
  and the update script (steps 1, 3–5).
- App: `GameDataStore`; `HeroCatalog` reads from the bundle instead of
  downloading daily; remove `HeroRecord`/`CatalogSyncState`; `ItemCatalog`.
  SwiftData migration plan arrives with the match store.
- Fixtures: trimmed copies of each constants file.

**G2: Builds** (PLAN weeks 2–3, match detail)
- Core: `Ability`, `HeroKit` (abilities, talents, facets, aghs).
- Decode `ability_upgrades_arr`, `hero_variant`, `permanent_buffs` in match
  detail.
- Hero page: abilities, talents by tier, facets.

**G3: Stats inputs** (PLAN weeks 4–5)
- `itemCategories.json`; `buildCost`, `level(forXP:)`, item timing helpers.
- Benchmarks and `heroStats` added to the update script and bundle (step 2).
- Golden fixtures for every calculation that touches game data.

**G4: Coach context** (PLAN weeks 6–7)
- Patch notes: bundle the last few patches' notes, and feed the lines for the
  heroes and items in the reviewed matches to weekly reviews ("Lion's Finger damage was reduced
  in 7.42a").

**Not planned:** chat wheel, lore, countries, order types, player colours,
skillshots, neutral creep abilities. Easy to add later through
the update script if a feature wants them.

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

## 11. Decisions

1. **Bundle or fetch? Decided 2026-12-13:** bundle only, update by hand each
   patch; maybe our own data server later if the app makes money.
2. **Benchmark source for the stats engine. Decided 2026-12-13 (Eduard):
   both** OpenDota's rank averages (`/benchmarks`) and Eduard's own history,
   with own history first for Turbo; STRATZ only if that proves too coarse.
3. **Historical accuracy. Decided 2026-12-13 (Eduard):** game data is kept
   **per patch**. A match from an old patch shows heroes, items and abilities
   as they were in that patch (tapping a hero in an old match opens that
   patch's stats). This replaces the earlier "show current names on old
   matches" recommendation. Design: docs/match-database-design.md §10;
   built in task 004. On 2026-12-24 Eduard chose to start with the latest
   patch (7.42a) and add each new one, so older patches aren't bundled
   (task 005).

## 12. Risks

- Game data is only as fresh as the last build. Forgetting an update leaves
  placeholders for new heroes and items and stale costs; the "out of date"
  note on newer matches is the reminder.
- OpenDota constants occasionally lag a patch by a day or two, so run the
  update a couple of days after a patch, or again after a letter patch.
- dotaconstants shapes drift (the neutral item `tier` field is already gone).
  Decoders treat every field as optional and the fixtures catch changes.
- Valve asset terms for item and ability icons, same as hero portraits
  (PLAN.md section 7): check before going public.
