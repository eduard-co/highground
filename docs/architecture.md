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
  `HighgroundCore` (see "Game data" below). Heroes are also still downloaded
  daily into SwiftData for now; the bundled copy covers the first launch and
  offline use.
- Every StatsEngine calculation gets a golden fixture in
  `HighgroundCore/Tests/HighgroundCoreTests/Fixtures`.

## Data flow (current)

`MatchesModel` (app) asks `OpenDotaClient` (core) for the player profile and
the last 20 matches, and the Matches tab lists them. Hero details come from
the hero database below. The list shows the newest 20 stored matches; "Load
More" adds 20 at a time from the device, with no network call.

Tapping a match opens `MatchDetailView`. `MatchDetailModel` fetches
`GET /matches/{id}` through `OpenDotaClient.match(id:)`, decoded into
`MatchDetail` (result, score, duration, mode, lobby, patch) with ten
`MatchPlayer`s (hero, name, level, K/D/A, net worth, GPM/XPM, LH/DN, damage,
six item slots, backpack, neutral item and enchantment). Raw ids stay raw;
the view resolves heroes through `HeroCatalog` and items, modes and patch
through `GameData`. The Debug account's player is highlighted in gold with a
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

## Hero database

Heroes live in the app's SwiftData store and are the base later features
(benchmarks, coaching, hero pages) build on.

- **Core model:** `HighgroundCore.Hero`: id, internal and display name,
  primary attribute (strength / agility / intelligence / universal), attack
  type, roles, aliases, portrait and icon paths, and base `Stats` (health,
  mana, armor, damage, attributes and gains, range, move speed, vision…).
  `Hero.groupedByAttribute` sorts heroes into the four categories.
- **Stored model:** `HeroRecord` (`Highground/Data`) mirrors `Hero`, with the
  attribute stored as its OpenDota value (`str`/`agi`/`int`/`all`) and indexed
  so heroes can be queried by category. Stats are stored as JSON.
- **Sync:** `HeroCatalog` loads stored heroes at launch and downloads
  `/constants/heroes` when the store is empty, older than 24 hours, or was
  written by an older `HeroCatalog.formatVersion` (bump it when the stored
  model changes). It upserts by id, removes heroes OpenDota drops, and keeps
  the old data if a download fails. `CatalogSyncState` records when each
  catalog was synced; items will use the same mechanism.
- **Schema changes:** the store only holds re-downloadable data today, so if
  it can't be opened after a schema change the app deletes and rebuilds it.
  Switch to a SwiftData migration plan once it holds user data.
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

`HighgroundCore.GameData` is an immutable, in-memory snapshot of the
reference data screens look things up in. Today it holds heroes, items
(`Item`: id, key, name, cost, quality, components, icon path), game modes,
lobby types and patches. The full plan, including what moves here next (heroes, abilities,
rank medals), is in [game-data-plan.md](game-data-plan.md).

- **Files:** `HighgroundCore/Sources/HighgroundCore/Resources/GameData/`,
  shipped as a package resource and read with `Bundle.module`.
  `items.json`, `game_mode.json`, `lobby_type.json` and `patch.json` keep
  OpenDota's shape minus unused fields. `manifest.json` records the patch,
  dotaconstants version, update date and format version.
  `gameModeNames.json` is our own table for keys that don't tidy into a good
  name (e.g. `game_mode_all_draft` → "All Pick"); other keys are tidied
  (`game_mode_turbo` → "Turbo").
- **Loading:** `GameData.bundled` decodes the files once, on first use.
  Nothing fetches. Lookups for unknown ids return `nil` and screens show a
  placeholder ("#123" on an item icon, "Mode #45"). Item slot id 0 means empty.
- **Updating:** `scripts/update-game-data.sh` (curl + jq) downloads the
  constants, trims them and writes the manifest. Run it after each patch,
  run `swift test`, commit.
- **Tests:** `GameDataTests` decodes trimmed copies in
  `Fixtures/constants/` and checks that the real bundle loads.
- **Images:** item icons, hero portraits (JPEG) and hero minimap icons are
  bundled under `images/`, mirroring the CDN path. `GameAssets.bundledURL`
  maps an OpenDota `img`/`icon` path to the file; `Item.bundledImageURL`,
  `Hero.bundledImageURL` and `Hero.bundledIconURL` wrap it. In the app,
  `GameImage` / `HeroPortrait` (`Theme/GameImages.swift`) show the bundled
  file and fall back to the CDN URL only if it's missing.
- **Avatars:** `CachedRemoteImage` keeps each downloaded Steam avatar in
  Caches/RemoteImages and shows that copy first (also offline).
- **Updating is all or nothing:** one script run refreshes every data file
  and image together (see the README).

## Folders

| Path | What |
|---|---|
| `Highground/App` | App entry point and root tab view |
| `Highground/Features/<Feature>` | One folder per tab / feature |
| `Highground/Data` | SwiftData models and the hero catalog |
| `Highground/Theme` | Colours and shared styling (incl. attribute colours, `HeroName`) |
| `HighgroundTests` | App-level tests (Swift Testing) |
| `HighgroundCore` | The pure-Swift package and its tests |
| `HighgroundCore/Sources/HighgroundCore/Resources/GameData` | Bundled game data JSON |
| `scripts` | `update-game-data.sh` |
| `docs` | Specs shared with the Android port |
