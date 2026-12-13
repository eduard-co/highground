# 002: Build the match store (SwiftData, iCloud-ready)

- id: 002
- title: Build the match store (SwiftData, iCloud-ready)
- status: done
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

### Done 2026-12-13 (commit a52d7ef)

- **Core** (`HighgroundCore/Sources/HighgroundCore/MatchStore/`): value types
  `StoredMatch`, `PlayerMatch`, `MatchAnnotation`, `MMRCheckpoint`,
  `ProfileSnapshot`, `ConductSummary`; `MatchStore` protocol plus
  `InMemoryMatchStore`; `CachePolicy` (best copy, no unparsed-over-parsed
  replace, refresh only while a match can change, row merge); and
  `MatchRepository` (store → OpenDota → store). The client gained
  `matchResponse(id:)` (keeps the raw JSON), `recentPlayerMatches`, and
  decodes `leaderboard_rank`, `lane_role`, `is_roaming`, `leaver_status`,
  `party_size`, `average_rank`. `patchID` comes from the match, else the
  bundled patch live at `startTime` (design §10). 12 new tests; 40 pass.
- **App** (`Highground/Data/`): `MatchesSchemaV1` (`VersionedSchema`) with the
  six `…Record` models, CloudKit-safe; raw JSON LZFSE-compressed in
  `.externalStorage`; `SwiftDataMatchStore`; `MatchStoreContainer` opens
  `Matches.store` and never deletes it (falls back to memory if it can't
  open). Dedup runs at launch. Matches list and match screen read through the
  repository: stored first, network after, stored copy kept when offline; a
  parsed match with a result isn't refetched. The hero store is now
  explicitly `cloudKitDatabase: .none`.
- **Verified:** iOS Simulator and macOS builds, `build-for-testing` (app tests
  added in `HighgroundTests/SwiftDataMatchStoreTests.swift`, compiled, not
  run: no simulator), `swift test`. A throwaway macOS check in the scratchpad
  ran the real SwiftData models against an on-disk store: save, reopen
  offline, annotation/MMR/conduct/profile read back, dedup. A 7.8 KB match
  compressed to 1.7 KB.
- Not done (later phases): CoachReview (§2.7), entry screens (D4), C2
  freshness/gap fill, C4, C5, and the dedup pass on remote-change
  notifications (comes with C3).

### iCloud sync (C3): off, waiting on Eduard

Sync is built and off (`MatchStoreSync.isEnabled = false` in
`Highground/Data/MatchStoreContainer.swift`). To switch it on:

1. In Xcode, target Highground → Signing & Capabilities → **+ Capability →
   iCloud**. Tick **CloudKit** and add the container
   `iCloud.com.eduardco.Highground` (Xcode creates it in the developer
   account, team V3P6CWCMJJ).
2. **+ Capability → Background Modes** → tick **Remote notifications**
   (iOS/iPadOS).
3. Set `MatchStoreSync.isEnabled = true`, build, and run a Debug build once
   while signed in to iCloud: that creates the schema in CloudKit's
   development environment.
4. Before the first TestFlight: CloudKit Console → the container → **Deploy
   Schema Changes** to production. After that, model fields can only be added.

Then a follow-up task adds the remote-change dedup and the iCloud status line
in Settings.
