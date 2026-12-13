# 003: Import the Google Sheets tracker history (Debug builds only)

- id: 003
- title: Import the Google Sheets tracker history (Debug builds only)
- status: done
- depends_on: [002]
- touches: [HighgroundCore/Sources/HighgroundCore/ (importer), HighgroundCore/Tests/ (fixtures), Highground/Features/Settings/ (Debug-only button), scripts/ (export helper, if used)]
- created: 2026-12-13

## Goal
In Debug builds only, the app can import everything Eduard's two trackers hold
that OpenDota doesn't (ratings, written reviews, MMR checkpoints, conduct
summaries) plus the list of tracked match ids, then fetch OpenDota data for
those matches back to October 2025.

## Context
- Eduard (2026-12-13): "since we already have all that data in the trackers,
  let's import it as debug only into the app." This answers decision 1 in
  docs/match-database-design.md §9.
- Sources: "Dota 2 Turbo Tracker" (782 games, from 8 Oct 2025) and
  "Dota 2 Ranked Tracker" (43 games, from 6 Aug 2026, plus the MMR tab).
- Import rules: docs/match-database-design.md §7 and the mapping in §5.
  Rating only where the sheet marks it personal, not "rating from scoring
  rule"; skip auto-generated text; `source = "sheet-import"`; re-runs update by
  `(accountID, matchID)` or summary date instead of duplicating. OpenDota facts
  are not taken from the sheet; they are refetched.
- Gaps to expect: §6 (old replays can't be parsed, Ranked numbers were rounded
  in the sheet).

## Steps (suggested)
1. Get the data as CSV: Eduard exports Review Notes, MMR and Conduct Hub from
   both files (or a script reads them read-only via the Sheets API). Keep the
   CSVs out of the release bundle; store a small anonymised sample as test fixtures.
2. Core importer: pure parsing and mapping to the value types from task 002,
   with unit tests on the fixtures.
3. App: a Debug-only Settings button (`#if DEBUG`) that picks the CSV files,
   runs the import into the match store and lists the match ids to backfill.
4. Backfill: queue OpenDota fetches for every imported match id, paced (about
   825 calls; use the pacing from caching-plan C4 if it exists, otherwise a
   simple slow queue that can resume).
5. Check parity: games, wins and win rate per season from the app's data match
   the sheets' Seasons tab.
6. Verify with the `xcodebuild` compile (Debug and Release; the import must not
   exist in Release) and `swift test`.

## Done when
- A Debug build imports both trackers without duplicates on a second run.
- Every tracked match id is stored or queued for OpenDota fetch.
- Season totals match the sheets.
- A Release build contains no import code or data.

## Notes
- Needs task 002's models. If the OpenDota pacing (caching-plan C4) isn't built,
  the backfill can be its own follow-up task.

### Done 2026-12-13 (reworked three times the same day)

1. First version (75f8591): a Debug Settings screen that imported CSVs you
   picked. Eduard: no button; the data should be files in the project folder,
   compiled into Debug only.
2. Second version (485ce05): bundled JSON records plus a background OpenDota
   download of match details. Eduard: never download anything; bundle all
   the data, "full to the brim", and do the sheet conversion yourself (no
   CSV exports from him).
3. A third attempt bundled OpenDota JSON per match, fetched once. Eduard: the
   Debug data comes only from the sheets; nothing touches OpenDota. The
   fetched files and the fetch script were deleted and never committed.

Final shape:

- **Sheets only, nothing is downloaded.** All files are in
  `Highground/DebugData/TrackerHistory/` (visible in Xcode, Debug only):
  - `tracker-sheet-<turbo|ranked>-<tab>.json`: every tab of both trackers
    (Match Log, Review Notes, Seasons, Hero Lab, Highlights, Conduct Hub,
    MMR, Dashboard, Chart Data, Guide and the Ranked "Old …" tabs), every
    cell as displayed.
  - `tracker-tracked-matches.json`: every Match Log row of both trackers
    (825), typed: date, hero, result, side, position, length, K/D/A, last
    hits, denies, net worth, GPM, XPM, hero and building damage, healing,
    Turbo lobby medal, Ranked team kills, season.
  - `tracker-reviews.json`, `tracker-mmr.json`, `tracker-conduct.json`,
    `tracker-seasons.json`, `tracker-manifest.json`: the other records.
- **Release excludes it:** `EXCLUDED_SOURCE_FILE_NAMES` = `DebugData
  tracker-*.json` for Release on the Highground target. The Release app has no
  tracker files or tracker code.
- **App:** `Highground/Data/DebugTrackerSeed.swift` (`#if DEBUG`). At launch,
  when the bundle changed, it writes the Match Log games as the account's
  match-list rows (Turbo = mode 23/lobby 0, Ranked = 22/7; hero by name from
  the bundled game data; start time = the sheet's day at noon Bucharest plus
  a minute per earlier game that day) and the reviews, MMR and conduct.
  Idempotent; app edits are kept and a match row already stored is never
  replaced. No UI, no network. Opening a match screen still loads its full
  scoreboard the normal way, which is ordinary app behaviour, not seeding.
- **Core** (`TrackerImport/`, `#if DEBUG`): `TrackerHistory` (reads the
  files, stable record ids), `TrackerImport.playerMatches`,
  `TrackerImporter`. Removed: the CSV reader, the import screen,
  `TrackerBackfill`, `TrackerParity` (OpenDota comparison), and the
  `/players/{id}/matches` client call.
- **Regenerating (no exports needed):** Claude reads both sheets read-only
  with the Google Sheets connector (`get_spreadsheet`, includeGridData,
  fields `sheets.properties.title` + `sheets.data.rowData.values.formattedValue`)
  and runs `scripts/update-tracker-data.py --turbo <dump> --ranked <dump>`
  (or with no arguments to rebuild from the bundled tab files).
- **Keep rules for reviews:** personal ratings only (not "scoring rule"); no
  generated text ("Won/Lost N–M" summaries, "Item review:" tips, the backfill
  placeholder, any text on rule-rated rows, the Match Log "Highlight" text).
  The raw tab files keep everything.
- **Parity, sheets only:** the script stops if the Match Log and Review
  Notes tabs disagree on games, heroes or results; test
  `matchLogMatchesTheSeasonsTab` checks games and wins per tracker and season
  against both Seasons tabs and that every game becomes a match-list row.
  Commit 03f6713. 47 core tests pass; Debug (iOS, macOS) and Release compile; the Release
  app has 0 tracker files.
- **Not used yet:** the sheet's Position column is in the typed file but
  not stored (the store's position field is for edits made in the app).
