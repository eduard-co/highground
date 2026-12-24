# 005: Bundle game data for the last 5 patches

- id: 005
- title: Bundle game data for the last 5 patches
- status: blocked
- depends_on: [004]
- touches: [scripts/update-game-data.sh, HighgroundCore/Sources/HighgroundCore/Resources/GameData/, docs/UPDATING-GAME-DATA.md, docs/game-data-plan.md]
- created: 2026-12-13

## Goal
The bundled game database holds the current patch and the four before it, with
the data and images each one needs.

## Context
- Eduard (2026-12-13): "add a task for populating the database with the last
  5 patches."
- OpenDota `/constants` only serves the current patch. Old patches come from
  past versions of the `dotaconstants` package, one version per patch, picked
  by release date (docs/match-database-design.md §10, "Where old data comes from").
- The patch list (`patch.json`) gives the main patch ids and dates; letter
  patches aren't listed, so use the last version before the next main patch.

- **2026-12-24: Eduard chose to start the database with the latest patch
  (7.42a) and add each new patch from there** (task 004), so older patches are
  not being bundled. The steps below are kept in case that changes.

## Steps (suggested)
1. Check the source: find which `dotaconstants` versions line up with each of
   the last 5 main patches (npm release dates against `patch.json` dates).
   Write the mapping into the script as a pinned table.
2. Add `scripts/update-game-data.sh --patch <name>` (or a sibling script) that
   builds one `patches/<name>/` folder from that pinned version, using the same
   trimming as the current run.
3. Images: share them across patches and only store a second copy when a
   picture changed (compare content hashes). Report the bundle size before and
   after.
4. Run it for the 4 older patches, then a normal run for the current one.
5. Spot-check: a hero or item known to have changed across those patches shows
   the old value in the old snapshot (note which one you checked).
6. Verify with the `xcodebuild` compile and `swift test`. No simulator runs.

## Done when
- `patches.json` also lists the older patches, each with a folder of data files.
- The app size increase is reported and reasonable (images mostly shared).
- The spot-check passes and is written in Notes.

## Notes
- Blocked on a decision: only do this if Eduard asks for older patches. Until
  then, matches from before 7.42 use 7.42a's data, marked as not exact
  (`GameDataSnapshot.isExactPatch`).
- The app already supports more folders: adding one plus its `patches.json`
  entry is enough. The script's comparison and image clean-up handle it too.
- If old `dotaconstants` versions turn out to be missing or wrong for a patch,
  set this task to blocked for that patch and say which one.
- Per-patch hero win rates can't be rebuilt for old patches; only base data.
