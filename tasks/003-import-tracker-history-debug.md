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

### Done 2026-12-13 (commit 75f8591)

- **Core** (`HighgroundCore/Sources/HighgroundCore/TrackerImport/`, all
  `#if DEBUG`): `CSV` reader (quotes, commas, line breaks), `TrackerImport`
  (finds each table by its header row, so the title rows Google exports above
  it don't matter; reads Review Notes, MMR + reference values, Conduct Hub,
  Seasons; Turbo/Ranked from the file name), `TrackerImporter` (idempotent:
  annotations by account × match, MMR by date + label, conduct by window end
  + date; `.manual` records never overwritten), `TrackerBackfill` (one
  `/players/{id}/matches` call for summaries, then details one at a time every
  1.5 s, back-off 60/120/300 s on HTTP 429, resumable from the store),
  `TrackerParity` (games/wins per tracker and season vs the sheet rows and
  Seasons tab, plus per-match result/hero differences).
  `OpenDotaClient.playerMatches(accountID:days:)` added (not Debug-only;
  C2's gap fill can use it).
- **App:** `Highground/Features/Settings/TrackerImportView.swift`
  (`#if DEBUG`), linked from Settings → Debug. Picks the CSVs, imports,
  keeps a copy of the parsed files in Application Support/TrackerImport so
  the backfill and parity survive relaunches.
- **Sheet layout checked** read-only via the Sheets connector: Turbo Review
  Notes has 782 rows; 178 carry a personal rating, 480 + 122 are rule-rated
  backfills, 171 parsed rows have generated text, 10 "Prior parsed review"
  rows have written text. All 43 Ranked rows have written text.
- **Tests:** 13 new on anonymised fixtures (`Fixtures/tracker/`); 53 pass.
  Built Debug (iOS Simulator, macOS) and Release; the Release app has no
  TrackerImport/TrackerBackfill/TrackerParity symbols or strings.
- **Not run:** the real import and backfill (needs Eduard's CSV exports and a
  Debug run, which threads don't do). Season parity is therefore only proven
  on fixtures until Eduard runs it.
- **To run it:** in each tracker, File → Download → Comma-separated values
  for Review Notes, Conduct Hub and Seasons (plus MMR in Ranked); keep the
  file names Google gives. Settings → Debug → Import tracker history →
  choose all files → Fetch match list → Fetch match details (~20 min).
- Highlights tab (pinned matches, "why it stood out") is not imported; the
  design lists it as computed + optional manual pins.
