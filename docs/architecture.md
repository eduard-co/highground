# Architecture

```
Highground (app target)            SwiftUI views, theming, SwiftData, Foundation Models
└── HighgroundCore (Swift package)  pure logic, no SwiftUI / Apple-only APIs
    ├── Models                      Match, Player, Hero, Item
    ├── OpenDotaClient              OpenDota API access
    ├── StatsEngine                 per-match stats and gaps vs benchmarks
    ├── Trends                      form over recent games, by role and mode
    └── Coach                       `Coach` protocol: analyse(match) -> Review
```

## Rules

- `HighgroundCore` imports Foundation only. No SwiftUI, SwiftData,
  FoundationModels or other Apple-only frameworks, so it can be translated to
  Kotlin. Its tests run on macOS with `swift test`, which helps keep it honest.
- The AI sits behind the `Coach` protocol. The iOS implementation (in the app
  target) uses Foundation Models.
- Code computes the stats; the model only explains them.
- Game data is never a Swift literal. Heroes, items, game modes, lobby types,
  patches and their images are OpenDota constants and CDN images bundled in
  `HighgroundCore`, one folder per patch (see "Game data" below). The app
  never downloads them.
- Every StatsEngine calculation gets a golden fixture in
  `HighgroundCore/Tests/HighgroundCoreTests/Fixtures`.

## Data flow (current)

`MatchesModel` (app) asks `OpenDotaClient` (core) for the player profile and
the last 20 matches, and the Matches tab lists them. Hero details come from
the newest bundled patch (`HeroCatalog`). The list shows the newest 20 stored matches; "Load
More" adds 20 at a time from the device, with no network call.

Tapping a match opens `MatchDetailView`. `MatchDetailModel` fetches
`GET /matches/{id}` through `OpenDotaClient.match(id:)`, decoded into
`MatchDetail` (result, score, duration, mode, lobby, patch) with ten
`MatchPlayer`s (hero, name, level, K/D/A, net worth, GPM/XPM, LH/DN, damage,
six item slots, backpack, neutral item and enchantment). Raw ids stay raw;
the view resolves heroes, items, modes and patch through the game data of the
match's own patch (`GameData.snapshot(for:)`). The Debug account's player is highlighted in gold with a
"You" tag, and the result reads Victory/Defeat from that player's side
(otherwise "Radiant/Dire Victory"). Not fetched or shown yet: skill builds,
purchase logs, graphs (these need parsed matches) and the backpack.

**Parsing.** OpenDota only has the basic scoreboard until it parses a
match's replay. `MatchDetail.isParsed` is true when the match has a parser
`version` or `od_data.has_parsed`. The match page shows Parsed / Not parsed
with a Parse button. `MatchParser` (core) runs the request:
`POST /request/{match_id}` returns a job id; `GET /request/{job_id}` returns
the job while it's queued or running and `null` once done; then the match is
re-fetched (up to 3 times) until it reports parsed. It polls every 5 seconds
(well inside OpenDota's ~60 requests/minute) and gives up after 5 minutes.
If the job ends and the match still isn't parsed, the replay has usually
expired (Valve keeps them about two weeks). Leaving the screen stops the
polling; the request stays queued at OpenDota. Nothing is cached yet.

The client takes an injectable transport, so core tests decode saved
OpenDota responses from `Fixtures/` instead of hitting the network.

## Heroes

Heroes come from the bundled game data and are the base later features
(benchmarks, coaching, hero pages) build on.

- **Core model:** `HighgroundCore.Hero`: id, internal and display name,
  primary attribute (strength / agility / intelligence / universal), attack
  type, roles, aliases, portrait and icon paths, and base `Stats` (health,
  mana, armor, damage, attributes and gains, range, move speed, vision…).
  `Hero.groupedByAttribute` sorts heroes into the four categories.
- **Catalog:** `HeroCatalog` (`Highground/Data`) hands screens the heroes of
  `GameData.current`. There is no hero store and no download. Installs from
  before 2026-12-24 still have the old hero store file (`default.store`) on
  disk; nothing opens it. The match store is a separate file.
- **Colours:** `Hero.Attribute.color` in `Theme.swift` is the single source:
  strength red, agility green, intelligence blue, universal purple. Show a
  hero with `HeroName`, which applies it; `AttributeBadge` is the small
  coloured S/A/I/U circle.
- **Heroes tab:** `HeroesView` is a portrait grid per attribute (adaptive
  columns, so iPad and Mac show more per row), searchable by name, alias or
  role, with a Melee/Ranged filter. Tapping a hero opens `HeroDetailView`:
  portrait header with name, attribute and attack type, roles, attributes
  with gain per level, defence, attack, mobility and vision. Stats are
  OpenDota's base values (before attribute bonuses), shown as given rather
  than recomputed, since the formulas change between patches.

## Game data

`HighgroundCore.GameData` is an immutable, in-memory copy of one patch's
reference data: heroes, items, abilities, hero kits (ability slots, talents,
Aghanim's Scepter and Shard), patch notes, and the shared game modes, lobby
types and patch list. The database started at 7.42a and gains a folder with
each new patch, letter patches included. The full plan is in
[game-data-plan.md](game-data-plan.md).

- **Files:** `HighgroundCore/Sources/HighgroundCore/Resources/GameData/`,
  shipped as a package resource and read with `Bundle.module`.
  - `patches.json` lists the bundled patches: folder, version with its letter,
    OpenDota patch id and the main patch's release date (OpenDota has no dates
    for letter patches).
  - `patches/<version>/` holds that patch's `heroes`, `items`, `abilities`,
    `hero_abilities`, `aghs_desc`, `ability_ids` and `patchnotes`, in
    OpenDota's shape minus lore and unused fields, plus a `manifest.json`
    (version, dotaconstants version, update date, format version).
  - `game_mode.json`, `lobby_type.json`, `patch.json` and `images/` are shared
    by all patches. So is `gameModeNames.json`, our own table for keys that
    don't tidy into a good name (e.g. `game_mode_all_draft` → "All Pick");
    other keys are tidied (`game_mode_turbo` → "Turbo").
- **Lookup:** `GameData.current` is the newest patch, for screens that aren't
  about one match. `GameData.snapshot(forPatchID:)`, `snapshot(at:)` and
  `snapshot(for: match)` pick a match's patch: the newest bundled version with
  that patch id, else the nearest older one, else (match older than everything
  bundled) the oldest. The snapshot's `isExactPatch` / `fit` say which it was.
  No screen shows that yet. "Exact" means the main patch: OpenDota doesn't
  record which letter a match was played on.
- **Loading:** `GameDataLibrary` decodes a patch the first time it's needed,
  once. Nothing fetches. Lookups for unknown ids return `nil` and screens show
  a placeholder ("#123" on an item icon, "Mode #45"). Item slot id 0 means
  empty.
- **Missing values stay missing.** The source mixes types (a string or a list,
  a number or `false`), so the decoders (`ConstantsDecoding.swift`) read every
  such field optionally and never fill one in. Facets are skipped: the game
  no longer has them.
- **Updating:** `scripts/update-game-data.sh`, run by hand each patch. See
  [UPDATING-GAME-DATA.md](UPDATING-GAME-DATA.md).
- **Tests:** `GameDataTests` decodes samples in `Fixtures/constants/` and
  checks that every bundled patch loads; `GameDataLibraryTests` covers each
  lookup rule.
- **Images:** item icons, hero portraits (JPEG) and hero minimap icons are
  bundled under `images/`, mirroring the CDN path. `GameAssets.bundledURL`
  maps an OpenDota `img`/`icon` path to the file; `Item.bundledImageURL`,
  `Hero.bundledImageURL` and `Hero.bundledIconURL` wrap it. In the app,
  `GameImage` / `HeroPortrait` (`Theme/GameImages.swift`) show the bundled
  file and fall back to the CDN URL only if it's missing.
- **Avatars:** `CachedRemoteImage` keeps each downloaded Steam avatar in
  Caches/RemoteImages and shows that copy first (also offline).

## Folders

| Path | What |
|---|---|
| `Highground/App` | App entry point and root tab view |
| `Highground/Features/<Feature>` | One folder per tab / feature |
| `Highground/Data` | Match store (SwiftData) and the hero catalog |
| `Highground/Theme` | Colours and shared styling (incl. attribute colours, `HeroName`) |
| `HighgroundTests` | App-level tests (Swift Testing) |
| `HighgroundCore` | The pure-Swift package and its tests |
| `HighgroundCore/Sources/HighgroundCore/Resources/GameData` | Bundled game data, one folder per patch |
| `scripts` | `update-game-data.sh` |
| `docs` | Specs shared with the Android port |
