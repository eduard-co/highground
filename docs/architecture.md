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
- Hero and item data come from OpenDota constants at runtime, never hard-coded.
- Every StatsEngine calculation gets a golden fixture in
  `HighgroundCore/Tests/HighgroundCoreTests/Fixtures`.

## Data flow (current)

`MatchesModel` (app) asks `OpenDotaClient` (core) for the player profile and
the last 20 matches, and the Matches tab lists them. Hero details come from
the hero database below. The client takes an injectable transport, so core
tests decode saved OpenDota responses from `Fixtures/` instead of hitting the
network.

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
  hero with `HeroName`, which applies it.

## Folders

| Path | What |
|---|---|
| `Highground/App` | App entry point and root tab view |
| `Highground/Features/<Feature>` | One folder per tab / feature |
| `Highground/Data` | SwiftData models and the hero catalog |
| `Highground/Theme` | Colours and shared styling (incl. attribute colours, `HeroName`) |
| `HighgroundTests` | App-level tests (Swift Testing) |
| `HighgroundCore` | The pure-Swift package and its tests |
| `docs` | Specs shared with the Android port |
