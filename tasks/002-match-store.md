# 002: Build the match store (SwiftData, iCloud-ready)

- id: 002
- title: Build the match store (SwiftData, iCloud-ready)
- status: todo
- depends_on: []
- touches: [Highground/Data/, Highground/App/HighgroundApp.swift, Highground/Features/Matches/, HighgroundCore/Sources/HighgroundCore/ (MatchStore protocol, CachePolicy), HighgroundCore/Tests/, Highground.xcodeproj/project.xcproj (capabilities, only if C3 is in scope)]
- created: 2026-12-13

## Goal
Matches fetched from OpenDota are stored in their own SwiftData store that is
kept forever and can sync through the user's private iCloud, with the models
designed in docs/match-database-design.md.

## Context
- Storage mechanics: docs/caching-plan.md §7, §9, §10 (phases C1 to C3).
  It wins over the design doc on storage questions.
- What gets stored: docs/match-database-design.md §2 (`StoredMatch`,
  `PlayerMatch`, `MatchAnnotation`, `MMRCheckpoint`, `ProfileSnapshot`,
  `ConductSummary`) and build order §8 (D1, D4 models).
- Today only the local hero store exists (`Highground/Data/HeroRecord.swift`,
  `HighgroundApp.swift`).
- CloudKit rules: no `.unique`, every property optional or defaulted, no
  relationships (link by `matchID`/`accountID`), `VersionedSchema` from day one.

## Steps (suggested)
1. Core: `MatchStore` protocol and `CachePolicy` (best-copy pick: parsed over
   unparsed, then newest `fetchedAt`), with value types mirroring the models.
   Unit tests with fixtures.
2. App: `@Model`s for the six models in a `Matches` `ModelConfiguration`,
   second to the existing local one, in a `VersionedSchema`.
3. `SwiftDataMatchStore` and a `MatchRepository` (store first, then network,
   then store); the Matches screens read through it. Raw match JSON kept
   compressed in an `.externalStorage` property.
4. Dedup pass at launch.
5. iCloud (C3): only if the Apple Developer account and the container
   `iCloud.com.eduardco.Highground` exist; otherwise leave
   `cloudKitDatabase: .none` behind one switch and set this task's note to say so.
6. Verify with the `xcodebuild` compile and `swift test --package-path HighgroundCore`.

## Done when
- Opening a match stores it; reopening it works with no network.
- `MatchAnnotation`, `MMRCheckpoint` and `ConductSummary` can be saved and read
  back (a test or a Debug-only check is enough; no edit screens required).
- Build and core tests pass.

## Notes
- This is a large task; split C3 (iCloud) into its own task if it gets long.
- Task 003 (tracker import) depends on this.
