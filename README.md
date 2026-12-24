# Highground

A native iOS app that tracks Dota 2 performance and gives AI coaching on your
matches. See [PLAN.md](PLAN.md) for the plan and [docs/](docs) for specs.
New here? [README-ELI5.md](README-ELI5.md) explains the app and the plan in
plain language.

Not affiliated with or endorsed by Valve Corporation.

## Requirements

- Xcode 27, iOS 27 SDK

## Layout

- `Highground/`: the SwiftUI app target
- `HighgroundTests/`: app tests
- `HighgroundCore/`: pure-Swift package with the models, OpenDota client,
  match store rules (`MatchStore`, `CachePolicy`, `MatchRepository`), stats
  engine, trends and the `Coach` protocol
- `docs/`: architecture (incl. game data), game data plan, updating guide,
  coach spec
- `scripts/`: `update-game-data.sh`, run by hand each Dota patch

Xcode's navigator shows every top-level file and folder (non-code folders are
synchronized with no target, so they never ship in the app). New files inside a
folder appear by themselves; a new top-level folder needs
`xcodeproj group add <name> --filesystem-path <name>`, and
`scripts/check-xcode-navigator.sh` lists anything missing.

Tabs: Matches (tap a match for its scoreboard), Heroes (portrait grid grouped
by attribute, searchable and filterable; tap a hero for its page), Trends,
Coach, Settings.

## Game data

Heroes, items, abilities, talents, Aghanim's upgrades and patch notes ship
inside the app as trimmed OpenDota constants JSON, one folder per Dota patch
starting at 7.42a, together with every hero portrait, hero icon and item icon
(`HighgroundCore/Sources/HighgroundCore/Resources/GameData`). The app never
downloads game data, so its game screens work offline, and a match uses the
data of its own patch when that patch is bundled. Player avatars aren't
bundled; the app keeps the last downloaded copy on the device.

**Each patch, letter patches included,** add it to the database:

```bash
scripts/update-game-data.sh
```

One run writes the current patch's folder and the shared files, leaves other
patches alone and prints what changed. If the data can't be downloaded,
nothing changes. Then follow the rest of
[docs/UPDATING-GAME-DATA.md](docs/UPDATING-GAME-DATA.md). Shipping Valve's art publicly
needs a rules check first (PLAN.md section 7).

## Match store

Everything downloaded from OpenDota is kept forever in its own SwiftData
store (`Matches.store`, models in `Highground/Data/MatchStoreSchema.swift`),
separate from the read-only game data. Screens read through `MatchRepository`:
stored copy first, then OpenDota, then the store. The same store holds the
player's own records (match notes and ratings, MMR checkpoints, conduct
summaries) and profile snapshots. Models follow CloudKit's rules (no unique
constraints, everything optional or defaulted, no relationships) and sit in a
`VersionedSchema`: once synced to production, only add fields. iCloud sync is
built but off: `MatchStoreSync.isEnabled` in
`Highground/Data/MatchStoreContainer.swift` (setup steps in
`tasks/002-match-store.md`).

## Platforms

One multiplatform target runs on iPhone, iPad and Mac (native macOS, not
Catalyst), all at version 27.0 or later. iPhone shows a tab bar; iPad and Mac
show a sidebar. Guard iOS-only SwiftUI modifiers with `#if os(iOS)`. The Mac
app is sandboxed with outgoing network access only.

## Build configurations

| | Debug | Release |
|---|---|---|
| Used by | Run, Test, Analyze | Archive, Profile |
| Bundle ID | `com.eduardco.Highground.debug` | `com.eduardco.Highground` |
| Home screen name | Highground Dev | Highground |
| App icon | `AppIcon-Dev` (black, "DEV") | `AppIcon` (red) |
| Optimization | none (`-Onone`), `DEBUG` flag set | optimized, whole module |
| Debug symbols | dwarf | dSYM |

The two bundle IDs let the dev build and the TestFlight/App Store build sit on
the same phone side by side. Use `#if DEBUG` for debug-only code.

### Debug account

Debug builds are pinned to OpenDota account `47868590` (set in
`Highground/App/AppConfig.swift`), so the Matches tab always loads real data
with no setup. Release builds have no account until account entry is built,
and show an "add your account" placeholder.

## App icon

Liquid Glass icons made for Icon Composer (open them there to tweak):
`Highground/AppIcon.icon` for Release and `Highground/AppIcon-Dev.icon`
(black background, "DEV" label) for Debug, picked by
`ASSETCATALOG_COMPILER_APPICON_NAME` per configuration. Each is a folder with
`icon.json` plus SVG layers in `Assets/`. Render a preview without opening the
app with `ictool` (inside Icon Composer.app/Contents/Executables).

**Placeholder only:** the shapes are redrawn from the Dota 2 logo, which is
Valve's trademark. Replace it with an original mark before any public or App
Store release (see PLAN.md, naming/trademark rules).

## Build and test

Open `Highground.xcodeproj` and run the `Highground` scheme, or:

```bash
xcodebuild build -project Highground.xcodeproj -scheme Highground -destination 'generic/platform=iOS Simulator'
xcodebuild build -project Highground.xcodeproj -scheme Highground -destination 'generic/platform=macOS'
```

The iPhone 15 Pro Max simulator is set up with Apple Intelligence.

Core package tests run on the Mac, no simulator needed:

```bash
swift test --package-path HighgroundCore
```
