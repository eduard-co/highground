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

`MatchesModel` (app) asks `OpenDotaClient` (core) for the player profile,
the last 20 matches and the hero constants, and the Matches tab lists them.
The client takes an injectable transport, so core tests decode saved OpenDota
responses from `Fixtures/` instead of hitting the network. Nothing is stored
yet; SwiftData caching comes with the data phase.

## Folders

| Path | What |
|---|---|
| `Highground/App` | App entry point and root tab view |
| `Highground/Features/<Feature>` | One folder per tab / feature |
| `Highground/Theme` | Colours and shared styling |
| `HighgroundTests` | App-level tests (Swift Testing) |
| `HighgroundCore` | The pure-Swift package and its tests |
| `docs` | Specs shared with the Android port |
