# 004: Keep game data per patch (structure and lookup)

- id: 004
- title: Keep game data per patch (structure and lookup)
- status: todo
- depends_on: []
- touches: [HighgroundCore/Sources/HighgroundCore/GameData/, HighgroundCore/Sources/HighgroundCore/Resources/GameData/ (move into patches/<name>/), HighgroundCore/Tests/, scripts/update-game-data.sh, Highground/Features/Matches/, Highground/Features/Heroes/HeroDetailView.swift, docs/UPDATING-GAME-DATA.md]
- created: 2026-12-13

## Goal
Game data is stored and looked up per patch, so a match from an old patch shows
heroes and items as they were then, and tapping a hero in that match opens that
patch's version of the hero.

## Context
- Eduard (2026-12-13): "encapsulate everything into a per patch database. so
  that for example, if we look at an old match from an old patch, and then click
  on one of the heroes, we can see their stats as they were in that patch."
- Design: docs/match-database-design.md §10 (phases P1 and P3); game-data-plan
  decision 3 now says per patch.
- Today: one flat bundle at `Resources/GameData/` (patch 7.42, id 61) with
  `manifest.json`, built by `scripts/update-game-data.sh`.

## Steps (suggested)
1. Move today's bundle into `GameData/patches/7.42/` and add `patches.json`;
   keep shared files (game modes, lobby types, `gameModeNames.json`) and
   `images/` at the top level.
2. Core: `GameData.snapshot(forPatchID:)` and `snapshot(at:)` with the fallback
   "exact, else nearest older bundled, else newest"; `GameData.current` = newest.
   Tests for each fallback.
3. Update the script so a normal run writes the current patch's folder and
   `patches.json`, without touching other patch folders.
4. Screens: the match page resolves through its match's snapshot; the hero page
   accepts a snapshot and shows a "Patch 7.xx" label when it isn't current.
5. Verify with the `xcodebuild` compile and `swift test`. No simulator runs.

## Done when
- The app builds and behaves as today with one bundled patch.
- Core tests prove the lookup and fallback.
- A hero opened from a match page uses that match's patch snapshot.

## Notes
- Task 005 fills in older patches; task 002 (match store) is independent but both
  rely on `patchID` on matches.
