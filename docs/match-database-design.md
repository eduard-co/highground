# Match database design: holding what the trackers hold

Status: plan only, no code (written 2026-12-13). Goal: the app's match/player
database holds everything Eduard's two Google Sheets trackers hold, so the
sheets can eventually be retired.

Sources read (read-only, nothing edited):

- **Dota 2 Turbo Tracker** (`1e2nL0Cb…`): Dashboard, Seasons, Match Log
  (782 games, 8 Oct 2025 to 13 Dec 2026), Review Notes, Hero Lab, Highlights,
  Conduct Hub, Guide, Chart Data.
- **Dota 2 Ranked Tracker** (`1SRUgEFY…`): the same tabs (43 games, 6 Aug to
  9 Dec 2026) plus **MMR**, and seven legacy `Old …` tabs from an earlier
  layout (Old Matches, Old Reviews, Old Heroes, Old Overview, Old Standouts,
  Old Conduct, Old Guide).

Fits the existing decisions: game data is bundled
([game-data-plan.md](game-data-plan.md)); match history lives in its own
SwiftData store synced through the user's private iCloud and kept forever
([caching-plan.md](caching-plan.md), which owns the storage mechanics: fetch
rules, dedup, raw JSON blob, CloudKit setup). This doc owns **what** is
stored and computed. Where the two disagree on storage mechanics, the caching
plan wins.

---

## 1. What the trackers actually are

Both sheets share one design. Per match there are three kinds of data:

1. **OpenDota facts** typed or pasted in (columns A–W of Match Log): date,
   match id, hero, result, side, lobby rank, K/D/A, LH/DN, net worth,
   GPM/XPM, hero/building damage, healing, length.
2. **Formulas** (Match Log X–AL, Hero Lab, Dashboard, Seasons summary,
   Chart Data): win flag, bands, rolling averages, streaks, season, per-hero
   form, insight sentences.
3. **Things only Eduard (or a Claude chat) knows:** a rating out of 10, the
   written review ("What happened", "Next match"), item build text,
   position, exact MMR checkpoints, Valve conduct summaries, hand-picked
   highlights, recurring themes, Dota Plus season dates.

The app keeps the same split: **store** OpenDota facts (raw JSON + a few
indexed fields), **compute** everything in group 2 in `HighgroundCore`
(StatsEngine / Trends), and **store separately** the manual group 3, which
is the only part that can't be re-downloaded.

Two observations that shape the design:

- Most of the long "What happened" and "Items" text in Review Notes (gold
  lead at 5/10/15 min, lane efficiency, who killed you and when, deaths
  inside/outside fights, buybacks, ability and item use counts, wards,
  Roshan, leaver flags, item timings, percentiles) is **written from parsed
  OpenDota data**. The app can generate those facts in code from the stored
  JSON instead of storing text. Only the opinion parts (rating, "Next
  match" advice when it's personal) are truly manual.
- Ranked and Turbo are separate files only because sheets are. In the app
  they are **one store**, split by `GameMode` (already in `Match.swift`),
  with every screen filterable by mode, as PLAN.md asks.

---

## 2. Stored models (synced store)

All in the CloudKit-synced `Matches` store. CloudKit rules apply to every
model: no `@Attribute(.unique)`, every property optional or defaulted, no
relationships (models link by `matchID` / `accountID`), add-only schema
after first production deploy. Each SwiftData `@Model` lives in the app
target and mirrors a pure-Swift value type in `HighgroundCore/Models`
(Kotlin port).

### 2.1 `StoredMatch` (one per match; already planned in caching-plan §7)

The OpenDota record. Holds the compressed raw `GET /matches/{id}` JSON plus
indexed match-level fields. Additions this design needs on top of the
caching plan's list:

| Field | From | Why |
|---|---|---|
| `radiantScore`, `direScore` | `/matches` `radiant_score`, `dire_score` | Team kills → kill participation, "Team kills (own–enemy)" |
| `averageRank` | `/players/{id}/matches` `average_rank` (verify it's also on `/matches`) | Turbo "Rank" column (lobby rank) |
| `parseState` | caching plan | "Source"/"Data" provenance |

### 2.2 `PlayerMatch` (one per account × match): the Match Log row

Denormalised so lists, filters and aggregates (Dashboard, Hero Lab,
Seasons) never decode JSON. Written from the recent list / `/players/{id}/matches`
(summary) and overwritten from `/matches` when details arrive. This is the
caching plan's "summary" record, widened to the tracker's columns.

| Field | OpenDota source | Unparsed? |
|---|---|---|
| `accountID`, `matchID` | request / `match_id` | yes |
| `startTime` (UTC) | `start_time` | yes |
| `duration` (s) | `duration` | yes |
| `gameModeID`, `lobbyTypeID` | `game_mode`, `lobby_type` | yes |
| `heroID` | `players[].hero_id` | yes |
| `playerSlot` (→ side) | `player_slot` (<128 Radiant) | yes |
| `didWin` | `radiant_win` + slot | yes |
| `kills`, `deaths`, `assists` | `players[]` | yes |
| `lastHits`, `denies` | `last_hits`, `denies` | yes |
| `netWorth` | `net_worth` | yes |
| `gpm`, `xpm` | `gold_per_min`, `xp_per_min` | yes |
| `heroDamage`, `towerDamage`, `heroHealing` | same names | yes |
| `level` | `level` | yes |
| `teamKills`, `enemyKills` | `radiant_score`/`dire_score` by side | yes (detail only) |
| `leaverStatus` | `leaver_status` | yes |
| `partySize` | `party_size` (summary endpoints) | yes |
| `averageRank` | `average_rank` | when OpenDota has it |
| `laneRole`, `isRoaming` | `lane_role`, `is_roaming` | **parsed only** |
| `isParsed` | parse state | — |
| `fetchedAt` | local | — |

The summary endpoints lack some fields (damage, net worth, team kills); they
stay `nil` until details are fetched. That's why caching-plan question 2
(auto-download details) matters for tracker parity: recommended yes.

### 2.3 `MatchAnnotation` (one per account × match): manual review

Everything Eduard types about a match. The only per-match data that can't be
re-downloaded, so it must never be touched by "re-download match" or cache
clearing.

| Field | Type | Tracker column |
|---|---|---|
| `accountID`, `matchID` | Int64 | link |
| `rating` | Double? (0–10, 0.5 steps) | Review Notes "Rating" (personal) |
| `positionOverride` | Int? (1–5) | Match Log "Position" when the estimate is wrong |
| `summaryNote` | String? | "Highlight" / "What happened" when Eduard writes his own |
| `nextMatchAction` | String? | "Next match" |
| `isHighlight` | Bool = false | pinned to Highlights |
| `highlightReason` | String? | Highlights "Why it stood out" (manual override) |
| `source` | String? (`manual`, `sheet-import`) | provenance |
| `updatedAt` | Date | last-writer-wins on sync |

Rule-based ratings are **not** stored (computed, §4). If a personal rating
exists it wins; otherwise the rule rating shows, marked as such, but only
when all of its inputs exist for that match (decision 3, no guessing).

### 2.4 `MMRCheckpoint`: the MMR tab

OpenDota doesn't expose MMR, so this is manual.

| Field | Type | MMR tab column |
|---|---|---|
| `id` | UUID (default) | — |
| `accountID` | Int64 | — |
| `date` | Date? | Date (one row has none: "Pre-streak baseline") |
| `mmr` | Int | MMR |
| `label` | String? | Checkpoint ("Tilt low", "Clean Warlock win") |
| `medalRankTier` | Int? | Medal (as OpenDota tier, e.g. 15 = Herald V) |
| `triggerMatchID` | Int64? | Trigger match; also feeds Match Log "MMR after" |
| `confidence` | String (`exact`, `reported`, `approximate`) | Evidence ("User-reported exact value", "(\"I think\")") |
| `note` | String? | Notes |
| `isReference` | Bool = false | "Prior reference ≈560", "Historical max ≈650" (kept off the chart) |

Derived: change vs previous, peak so far, low, net change, chart label.

### 2.5 `ProfileSnapshot`: medal over time

One row each time the profile is fetched and something changed:
`accountID`, `fetchedAt`, `rankTier`, `leaderboardRank`, `personaName`.
From `GET /players/{id}` (`rank_tier`, `leaderboard_rank`). Fills the MMR
tab's empty "Medal" cells automatically from install onward.

### 2.6 `ConductSummary`: Conduct Hub

Valve's conduct summary is in-game only; OpenDota doesn't have it. Manual,
account-wide (Ranked and Turbo together; both sheets hold the same table).

Stored: `id`, `accountID`, `summaryDate`, `windowEndMatchID`, `isPeriodic`,
`excessiveReports`, `excessiveAbandons`, `matchCount`, `positiveMatches`,
`reportedMatches`, `abandonedMatches`, `gameplayReports`,
`gameplayReportingParties`, `commsReports`, `commsReportingParties`,
`commends`, `behaviourScore`.

Derived (not stored): score change, positive match rate, total reports,
season, matches since last summary / until next (window of 15), "to
10,000", and the per-match "Conduct window / Behaviour score / Conduct
context" columns in the Ranked Match Log (a match belongs to the first
summary whose `windowEndMatchID` ≥ its id).

### 2.7 `CoachReview`: AI output cache

Per match (and per weekly review): `matchID`/`periodStart`, `kind`,
`generatorVersion`, `model`, `text` (or structured JSON:
strengths/mistakes/3 actions), `createdAt`. Stored and synced because AI
output isn't reproducible and costs time. Not tracker data; listed so the
"Next match" column has a clear home when Eduard doesn't write one.

---

## 3. Not in the database

| Data | Where | Why |
|---|---|---|
| Hero name, attribute, attack type | Bundled game data | Turbo/Ranked "Attribute" column, Chart Data hero table |
| Item names, ability names | Bundled game data | Item timing text, ability use counts |
| **Dota Plus season dates** | **Bundled** `seasons.json` (name, start, end in Europe/Bucharest local dates, like the sheet) | Same for every user; Eduard updates per patch with the rest of game data. Decision 2 |
| Rank medal names (Herald…Immortal) | Bundled (`rankMedals.json`, game-data plan) | Rank tier columns |
| Rolling window (10), length bands (20/30/40), death bands (0/4/7/10), Hero Lab thresholds (min 5 games, proven ≥55%, struggling ≤40%) | `TrackerSettings` value type in Core with these defaults; user overrides in UserDefaults (or iCloud key-value store) | Chart Data / Hero Lab inputs |
| Dashboard filters | View state | Not data |
| Rule rating coefficients | Constants in Core (`RatingRule.v1`) | Versioned code, not data |

---

## 4. Computed in HighgroundCore (StatsEngine / Trends)

Pure functions over `[PlayerMatch]` (+ annotations, checkpoints, conduct,
bundled data). Each gets a golden fixture, and the sheets themselves are the
expected output: Turbo has 782 rows of known answers.

**Per match** (Match Log X–AL and similar):
game number (order by `startTime`), win flag, K+A, K/D (`deaths` 0 →
kills), minutes, length band, month, local date (device time zone; the
sheet uses Bucharest), death band, kill participation `(K+A)/teamKills`,
team kills string, damage/min, healing/min, hero attribute, season, lobby
rank tier + "lobby rank score" (tier + (stars−1)/5), position estimate
(parsed `lane_role`/`is_roaming`, else net-worth rank within team, which is
what the Turbo backfill did; overridden by `positionOverride`), rating
(personal, else rule), MMR after (checkpoint whose `triggerMatchID` is this
match), conduct window.

**Rule rating** (`RatingRule.v1`, from the Turbo Guide): `4.599 + 1.526·win
− 0.766·deaths/10min + 2.787·KP + 0.442·kills/10min`, rounded to 0.5,
clamped 1–9.5; none when you or two teammates have a leaver status.
**No guessing (Eduard, 2026-12-13):** a rule rating is only shown when every
input is real data for that match (result, kills, deaths, duration, team
kills for KP, leaver status). If any is missing it stays blank; inputs are
never estimated or defaulted. Nothing in the code computes a rating yet.

**Rolling / cumulative** (over the filtered, time-ordered list): rolling win
rate and rolling deaths (window 10, empty until 10 games), cumulative win
rate, current streak, longest win/loss streak, last-10 vs window win rate,
form strip of last 20.

**Aggregates** (Dashboard, Seasons, Hero Lab): games/wins/losses/win rate,
average K/D/A, K+A per death, average GPM/XPM, average rating (rated games
only), average KP, average length, first/last match; split by season, hero,
side, attribute, lobby rank tier, length band, death band, weekday, month;
per hero: games, win rate, recent form, averages, form class (Proven /
Mixed / Struggling / Small sample), most played, best/weakest.

**Filters**: window (all / last 75 / 50 / 40), season, hero, side,
attribute, rank tier, plus game mode. Per-game charts use the last 40
matching games.

**Insight sentences and themes** (Dashboard "What the numbers say",
Highlights "Recurring themes"): computed numbers, phrased by templates in
code, optionally reworded by the Coach. The themes currently in the sheets,
all computable from parsed data:
deaths before 10:00 vs win rate; same enemy killing you ≥4 times; gold lead
at 10:00 (±5,000) vs result; lane efficiency bands (<100%, ≥150%); building
damage in wins; best support hero; season-by-season comparison; recent form.

**Highlight candidates**: top-N per metric (hero damage, building damage,
kills, healing, fewest deaths, fastest win, etc.), ranked over the log; the
user pins/unpins via `MatchAnnotation.isHighlight`.

**Match narrative** ("What happened", "Items", "Highlight" text): generated
from parsed JSON, so it updates when formulas change. Inputs, all from
`GET /matches/{id}` once parsed:

| Fact in the sheet text | OpenDota field |
|---|---|
| Gold / XP lead at 5, 10, 15… and largest lead/deficit | `radiant_gold_adv`, `radiant_xp_adv` |
| Lane efficiency, LH and gold at 10:00 | `players[].lane_efficiency_pct`, `lh_t`, `gold_t` |
| Lane won/lost by N | `gold_t`/`xp_t` at 10:00 vs lane opponents (`lane`, `lane_role`) |
| Who killed you, how often, when | enemies' `kills_log` (time + victim), `killed_by` |
| Deaths before 10:00 | same |
| Deaths inside/outside detected fights; died in N of M fights; 0 damage in N fights | `teamfights[]` (start/end, `players[].deaths`, `damage`) |
| Buybacks | `buyback_log` |
| Ability casts, item uses | `ability_uses`, `item_uses` |
| Spell damage ("Fatal Bonds did 21.5k") | `damage_inflictor` |
| Wards placed, how long one was up, wards dewarded | `obs_log`, `sen_log`, `obs_left_log`, `obs_placed`, `sen_placed` |
| Roshan kills; who killed the Ancient | `objectives` (`CHAT_MESSAGE_ROSHAN_KILL`, `building_kill`) |
| Triple kill, kill streaks | `multi_kills`, `kill_streaks` |
| Percentiles ("211 GPM, 3rd percentile") | `players[].benchmarks` |
| Rank among team / all ten (damage, net worth) | compare `players[]` |
| Leaver / disconnected flags | `players[].leaver_status`, `abandons` |
| Item timings ("Magic Wand 1:01 → …") | `purchase_log` (first purchase per item, components filtered by bundled item data) |
| "No item data (replay not parsed)" | unparsed: final inventory only (`item_0…5`, already in `MatchPlayer`) |

---

## 5. Column-by-column mapping

Legend: **OD** = OpenDota (stored), **OD-P** = OpenDota, parsed matches
only, **C** = computed in Core, **B** = bundled game data, **M** = manual.

### Match Log (both trackers; Ranked adds AM–AQ)

| Column | Kind | Home |
|---|---|---|
| Date | OD + C | `startTime`, shown in local time zone |
| Match | OD | `matchID` |
| Hero | OD + B | `heroID` → hero name |
| Result | OD | `didWin` |
| Side | OD | `playerSlot` |
| Rank (lobby) | OD | `averageRank`; blank for Ranked in the sheet because OpenDota doesn't return it there; stays unknown (gap 3) |
| Position | OD-P + C, M | estimate + `positionOverride` |
| Length | OD | `duration` |
| Kills, Deaths, Assists | OD | `PlayerMatch` |
| Kills + assists, K/D | C | |
| Last hits, Denies, Net worth, GPM, XPM | OD | `PlayerMatch` |
| Hero damage, Building damage, Healing | OD | `PlayerMatch` (exact; Ranked sheet rounds to 0.1k) |
| Highlight | C, M | narrative one-liner, or `summaryNote` |
| Source | C | parse state + `fetchedAt` |
| Game, Win, Rank tier, Tier, Minutes, Length band, Month | C | |
| Rating | M / C | `MatchAnnotation.rating`, else rule |
| Kill participation | C | needs `teamKills` |
| Death band, Rolling win rate, Rolling deaths, Cumulative win rate | C | |
| Attribute | B | hero data |
| Season | B + C | bundled seasons |
| Lobby rank score | C | from `averageRank` |
| MMR after (Ranked) | M | `MMRCheckpoint.triggerMatchID` |
| Team kills (Ranked) | OD + C | `teamKills`–`enemyKills` |
| Conduct window, Behaviour score, Conduct context (Ranked) | M + C | join to `ConductSummary` |

### Review Notes (both)

| Column | Kind | Home |
|---|---|---|
| Date, Match, Hero, Result | OD | as above |
| Rating | M / C | annotation, else rule |
| Kill participation | C | |
| What happened | C (OD-P), M | generated narrative; `summaryNote` if written |
| Items | OD-P + B | `purchase_log` timings |
| Next match | M, Coach | `nextMatchAction`, else `CoachReview` |
| Data | C | provenance (parsed / unparsed / imported, rule vs personal rating) |
| Season | B + C | |

### Other tabs

| Tab | Kind | Home |
|---|---|---|
| Dashboard | C | Trends + aggregates + filters; MMR chart from `MMRCheckpoint` |
| Seasons: dates | B | `seasons.json` |
| Seasons: per-season summary, hero record by season | C | |
| Hero Lab: table, rankings | C | thresholds in `TrackerSettings` |
| Highlights: standout matches | C + M | candidates + `isHighlight` / `highlightReason` |
| Highlights: recurring themes | C (+ Coach wording) | |
| Conduct Hub: summary history | M | `ConductSummary` |
| Conduct Hub: headline cards, sentences, charts | C | |
| MMR | M + OD | `MMRCheckpoint`, medal from `ProfileSnapshot` |
| Chart Data | C / settings | band boundaries, rolling window → `TrackerSettings`; rest is computation |
| Guide | — | app help text, not data |
| Old Matches / Old Reviews (Ranked) | same as above | extra columns: Damage/min, Healing/min (C), Data confidence (C provenance + `source`), K/D/A text (C) |
| Old Heroes / Old Overview / Old Standouts / Old Conduct / Old Guide | C / M | superseded by the current tabs; nothing unique once the current tabs are covered (Old Conduct = Conduct Hub) |

---

## 6. Gaps and differences

1. **History before install.** The trackers start 8 Oct 2025 (Turbo) and
   6 Aug 2026 (Ranked); the app keeps history "from install". Parity needs a
   backfill of all those matches (one `/players/{id}/matches` call gives
   summaries for all; details are one call each, ~825 calls, paced over a
   day or two without a key) **plus a one-time import** of the manual
   fields. Decision 1.
2. **Parsed data for old matches is gone.** Replays older than ~2 weeks
   can't be parsed. Matches OpenDota already parsed keep their data (it
   still serves it); for the rest (most of Turbo Oct 2025–Aug 2026, per the
   Guide) the app has no item timings or graphs, exactly as the sheet says
   "No item data (replay not parsed)". The sheet's existing written reviews
   for those games are only recoverable by import.
3. **Lobby rank for Ranked** is missing from OpenDota (the Ranked sheet's
   Rank column is empty for that reason). No fix; the app shows the
   player's own medal (`ProfileSnapshot`) and MMR instead.
4. **Exact MMR and conduct summaries** have no API. Manual entry (forms in
   Settings or a small "Account" screen) or import. Decision 4.
5. **Position** isn't an OpenDota field. `lane_role` is a lane (1–4), not a
   position 1–5, and needs parsing. The estimate (net-worth rank, then
   lane/roaming) will sometimes be wrong; the override fixes it.
6. **Rating** is subjective. The rule rating covers unrated games but its
   coefficients were fitted to Turbo (mean error 0.43 over 60 ratings); the
   Ranked Guide says its ratings are personal only. Decision 3.
7. **Season dates** aren't in OpenDota's constants. Bundled by hand.
8. **Time zone.** The sheets use Bucharest local dates; the app stores UTC
   and shows device-local dates, which agree as long as Eduard is in
   Romania. Season boundaries compare local dates, like the sheet.
9. **Precision improves.** Ranked sheet rounds damage, healing and net worth
   to 0.1k; the app stores exact values, so imported Ranked numbers will
   differ slightly from the sheet (expected, not a bug).
10. **Other game modes.** Decided: the app keeps only All Pick (unranked),
    Ranked and Turbo matches; other modes are dropped (§9 decision 7,
    task 008). Unranked All Pick isn't in either tracker but is kept.

---

## 7. Import from the sheets (decided yes, built in task 003)

One-time, idempotent, Debug-only:

1. Eduard exports Review Notes, MMR and Conduct Hub (both files) as CSV, or
   a script reads them via the Sheets API.
2. A Core importer maps rows to `MatchAnnotation` (rating only where the
   Data column says personal, not "rating from scoring rule"; written text
   into `summaryNote`/`nextMatchAction` only where it isn't the
   auto-generated text the app will regenerate anyway),
   `MMRCheckpoint` and `ConductSummary`, with `source = "sheet-import"`.
3. Re-running finds existing rows by `(accountID, matchID)` / summary date
   and updates instead of duplicating.
4. OpenDota facts are **not** imported from the sheet; the backfill
   refetches them (exact values, consistent with new matches).
5. Check: run the Core aggregates over the imported data and compare with
   the sheets' Seasons tab (games, wins, win rate per season). Same answer
   = parity proven, and the sheets become golden fixtures.

---

**Built (task 003, Debug only):** everything is bundled in
`Highground/DebugData/TrackerHistory/` (Release excludes it) and comes from
the two sheets alone: every tab as displayed, every Match Log game as a
typed row (stored as the account's match-list rows: hero, result, side,
length, K/D/A, economy, damage, Turbo lobby medal, Ranked team kills), and
the derived records. Debug builds seed the store from it on launch with no
UI; nothing in the tracker data, its tests or the seeding contacts OpenDota
(`Highground/Data/DebugTrackerSeed.swift`; Core `TrackerImport/`). The
sheets have dates only, so a game's start time is noon Bucharest time plus
a minute per earlier game that day. A match row already in the store is
never replaced. Claude regenerates the files from the sheets through the
Google Sheets connector with `scripts/update-tracker-data.py`; nobody
exports anything. Review keep rules: a rating is personal unless the Data
column says "scoring rule"; no text from rule-rated rows; "What happened"
dropped when it opens with the generated "Won/Lost N–M" line; "Next match"
dropped when it is the backfill placeholder or the generated "Item review:"
text (§9 decision 5); app edits are never overwritten. Parity is checked on
the sheets themselves: the script stops if Match Log and Review Notes
disagree, and a test checks Match Log games and wins per season against the
Seasons tabs (`matchLogMatchesTheSeasonsTab`).

## 8. Build order (fits caching-plan C1–C5)

- **D1 (with C1):** `PlayerMatch` and `StoredMatch` extra fields; `averageRank`
  and team scores decoded; fixtures from 3–5 real Turbo/Ranked matches.
- **D2:** Core per-match derived values, rule rating, bands, season lookup
  with bundled `seasons.json`; golden fixtures from the sheet rows.
- **D3:** Aggregates, rolling values, streaks, Hero Lab, filters (Trends).
- **D4:** `MatchAnnotation`, `MMRCheckpoint`, `ConductSummary`,
  `ProfileSnapshot` models + simple entry/edit screens.
- **D5:** Parsed-data narrative and item timings; highlight candidates and
  themes.
- **D6:** Sheet import + backfill (needs C4's pacing).

Settings → Storage note for C5: "Delete all match history" should keep
manual data (annotations, MMR, conduct) unless the user also ticks "Delete
my notes and ratings", since only those can't be re-downloaded.

---

## 9. Decisions (Eduard, 2026-12-13)

1. **Import the trackers' history** and backfill OpenDota data back to
   Oct 2025: **yes**, Debug-only (task 003, built).
2. **Season dates** bundled with game data vs editable in the app: still
   open. Recommended: bundled.
3. **Rating: no guessing without the required data.** Personal 0–10 rating
   stays an optional field and always wins. A rule rating is shown only
   when every input exists for that match; otherwise the rating is blank
   (§4).
4. **MMR and conduct entry forms:** "maybe yes". Queued as a tentative task
   (012, blocked until Eduard confirms); import-only until then.
5. **Auto-written sheet text is dropped.** The generated "What happened"
   paragraphs and "Item review" tips are not imported; the app writes its own
   narrative from parsed data (§4), and the AI coach only writes advice.
6. **Benchmarks: both** OpenDota's rank averages and Eduard's own history
   (game-data-plan §11 decision 2).
7. **Tracked modes: only All Pick, Ranked and Turbo.** Everything else
   (bots, custom, Ability Draft, events, …) is neither fetched into history
   nor stored (task 008). This replaces gap 10 in §6.

---

## 10. Per-patch game data (decided 2026-12-13)

**Built 2026-12-24 (task 004), starting at 7.42a.** Eduard chose to begin with
the latest patch and add each new one, letter patches included, instead of
filling in older ones.

Eduard: everything is versioned per patch, so looking at an old match from
an old patch and tapping one of its heroes shows that hero **as it was in
that patch**. This supersedes game-data-plan decision 3 (which recommended
showing current names and costs on old matches).

### What changes

- **Matches already carry their patch.** `StoredMatch.patchID` (from
  `patch`, or derived from `start_time` via the bundled patch list) is the
  key. Nothing in the synced match store changes.
- **Game data becomes a set of snapshots, one per patch**, instead of one
  current snapshot. `GameData` (Core) gains a lookup:
  `GameData.snapshot(forPatchID:)` and `snapshot(at date:)`, with the rule
  "exact patch (its newest bundled letter), else the nearest older bundled
  patch, else the oldest bundled one". The last case is a match older than the
  whole database, and the oldest patch is the closest to it. The snapshot says
  whether it's an exact match (`isExactPatch`), so a screen can be honest
  about it.
  `GameData.current` stays as the newest snapshot for screens with no match
  context (Heroes tab, Settings).
- **Screens pass the patch down.** A match screen resolves heroes, items,
  abilities and facets through its match's snapshot; tapping a hero there
  opens the hero page with that snapshot (and a small "Patch 7.39" label
  when it isn't the current one). Lists and trends that span patches resolve
  each match through its own patch.
- **Stats engine:** item costs, components, XP table and hero attributes
  used for a match come from that match's patch, so old numbers stay right.
- **Letter patches** (7.42a): OpenDota's `patch` list only has the main
  patch ids and gives no dates for letters. Each letter gets its own folder,
  but a match only knows its main patch, so it uses the newest bundled letter
  of that patch.

### Bundle layout

```
GameData/
  patches.json            bundled patches: folder, version, patchID, main patch date
  patches/7.42a/          heroes, items, abilities, hero_abilities, aghs_desc,
                          ability_ids, patchnotes, manifest (.json)
  patches/<next>/ …
  images/                 shared by all patches
  game_mode.json  lobby_type.json  patch.json  gameModeNames.json    shared
```

Images are shared, one copy each. An image is kept as long as any bundled
patch uses it. If a picture changes, the new one is shown for every patch and
the update script lists it; keeping both versions wasn't worth the extra
lookup.

### Where old data comes from

Not planned for now (task 005 is blocked). Kept in case it's wanted later:

OpenDota's `/constants` only serves the current patch. Old patches come
from past versions of the `dotaconstants` package (the source of those
constants), one version per patch, picked by release date; the update
script gains a `--patch <name>` mode that builds one patch folder from a
pinned version. Hero win rates and benchmarks per patch, if wanted, come
from OpenDota's aggregates at the time and can't be rebuilt for old patches;
they stay current-only unless captured when a patch is live.

### Build order

- **P1** Core: per-patch snapshot loading and lookup, `patchID` on every
  match resolve, tests. Done (task 004).
- **P2** Script and bundle: one folder per patch from 7.42a on. Done (task
  004). Older patches: not planned (task 005).
- **P3** Screens pass the match's snapshot through (match page, hero page
  from a match, stats engine). Match page done (task 004). A hero can't be
  opened from a match yet, and the stats engine isn't built.

