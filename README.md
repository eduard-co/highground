# Highground

A native iOS app that tracks Dota 2 performance and gives AI coaching on your
matches. See [PLAN.md](PLAN.md) for the plan and [docs/](docs) for specs.

Not affiliated with or endorsed by Valve Corporation.

## Requirements

- Xcode 27, iOS 27 SDK

## Layout

- `Highground/`: the SwiftUI app target
- `HighgroundTests/`: app tests
- `HighgroundCore/`: pure-Swift package with the models, OpenDota client,
  stats engine, trends and the `Coach` protocol
- `docs/`: architecture (incl. the hero database and game data), game data
  plan, coach spec
- `scripts/`: `update-game-data.sh`, run by hand each Dota patch

Tabs: Matches (tap a match for its scoreboard), Heroes (all heroes grouped by
attribute, searchable), Trends, Coach, Settings.

## Game data

Items, game modes, lobby types and patches ship inside the app as trimmed
OpenDota constants JSON (`HighgroundCore/Sources/HighgroundCore/Resources/GameData`).
After a Dota patch, refresh them and commit:

```bash
scripts/update-game-data.sh
```

The script rewrites the files and `manifest.json` (patch, dotaconstants
version, date). `gameModeNames.json` there is hand-edited and left alone.

## Build configurations

| | Debug | Release |
|---|---|---|
| Used by | Run, Test, Analyze | Archive, Profile |
| Bundle ID | `com.eduardco.Highground.debug` | `com.eduardco.Highground` |
| Home screen name | Highground Dev | Highground |
| Optimization | none (`-Onone`), `DEBUG` flag set | optimized, whole module |
| Debug symbols | dwarf | dSYM |

The two bundle IDs let the dev build and the TestFlight/App Store build sit on
the same phone side by side. Use `#if DEBUG` for debug-only code.

### Debug account

Debug builds are pinned to OpenDota account `47868590` (set in
`Highground/App/AppConfig.swift`), so the Matches tab always loads real data
with no setup. Release builds have no account until account entry is built,
and show an "add your account" placeholder.

## Build and test

Open `Highground.xcodeproj` and run the `Highground` scheme, or:

```bash
xcodebuild test -project Highground.xcodeproj -scheme Highground -destination 'platform=iOS Simulator,name=iPhone 15 Pro Max'
```

The iPhone 15 Pro Max simulator is set up with Apple Intelligence; use it
for builds, runs and tests.

Core package tests run on the Mac, no simulator needed:

```bash
swift test --package-path HighgroundCore
```
