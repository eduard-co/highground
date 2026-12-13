# Caching plan: OpenDota player and match data

Status (2026-12-13): **C1 built** (task 002): the `Matches` store with all
six models from match-database-design.md §2, `MatchRepository`, store on
fetch, open from the store, best-copy lookup and a dedup pass at launch.
C3's code is in place behind `MatchStoreSync.isEnabled` (off) until the
iCloud container exists. Differences from the text below: the match store
is a second `ModelContainer` rather than a second configuration of one
container (its migration plan then covers only its own models), and
`MatchRepository` lives in HighgroundCore so it's unit-tested and ports to
Android. C2, C4, C5 and the rest of C3 are not built.

Goal: the app asks OpenDota for something once and keeps it, so screens open
instantly, work offline and don't use up OpenDota's free limits. Match
history is kept forever and synced through the user's own iCloud.

Out of scope: game reference data (heroes, items, modes, images). It's
bundled and updated by hand per patch ([game-data-plan.md](game-data-plan.md)).
The one leftover is `HeroCatalog`'s daily `/constants/heroes` download, which
phase G1 removes. Until then it is the only background OpenDota call besides
the ones below.

## Decided (Eduard, 2026-12-13)

1. **Keep all history forever, from when the app is installed.** No age
   limit. Every match the app fetches stays until the user deletes it.
2. **Store it in the user's own iCloud.** The match store is a SwiftData
   store synced through CloudKit's *private* database, so iPhone, iPad and
   Mac share one history. Only the user can read it, it counts against their
   iCloud storage (not ours), and we run no server.
3. **Refresh the match list automatically, never parse automatically.**
   Opening the app (and coming back to it) refreshes the match list. Parse
   requests are only ever sent when the user taps Parse; the app never asks
   OpenDota to parse on its own (task 009). This replaces the auto-parse part
   of C4.
4. **Only All Pick, Ranked and Turbo matches are tracked.** Other modes are
   dropped at fetch, import and store (task 008).
5. **Other people's matches are not kept forever.** "Keep forever" (1) covers
   the user's own matches only. Matches opened from someone else's profile
   are a cache that can be evicted or deleted (task 011).
6. **While a parse is running, the match screen can't be left with Back**
   (later; task 010), so a parse isn't abandoned halfway.

---

## 1. What we fetch today, and why it repeats

| Call | Used by | Today |
|---|---|---|
| `GET /players/{id}` | Matches tab header | Every time the tab loads or is pulled |
| `GET /players/{id}/recentMatches` | Matches list | Same |
| `GET /matches/{id}` | Match screen | **Every time a match is opened**, nothing kept |
| `POST /request/{id}`, `GET /request/{job}` | Parse button | Only when tapped |
| `GET /constants/heroes` | `HeroCatalog` | Once a day (goes away in G1) |
| Steam avatars | Header, scoreboard | Already cached on disk (`CachedRemoteImage`) |

`MatchesModel` and `MatchDetailModel` call `OpenDotaClient` directly and only
hold results in memory, so leaving and reopening a match fetches it again,
and every app launch starts from nothing.

## 2. OpenDota's limits

OpenDota doesn't publish the free numbers clearly; current third-party docs
say **about 60 calls a minute and 2,000 a day without a key** (older official
wording was 50,000 a month). A free or paid API key raises them. The daily
cap is the one we'd hit: opening 20 matches, a few pulls and some parse
requests is maybe 50 calls, which is fine, but a history backfill or a bug
that loops would not be.

So the client should:

- **Never fetch what the store can answer** (the main point of this plan).
- **Share in-flight requests:** two views asking for the same match at once
  get one network call (an actor keyed by URL).
- **Pace itself:** at most ~1 call a second on average, bursts allowed.
- **Back off on HTTP 429** (honour `Retry-After` if sent, else 2 s, 4 s,
  8 s…, max 60 s) and show stored data meanwhile, never a hard error when a
  copy exists.
- **Read the rate-limit headers** OpenDota sends, if present, and log them in
  Debug builds so we can see real usage.
- Keep a **daily call counter** (UserDefaults) visible in Settings in Debug.

## 3. Match details: store on first fetch, then (almost) never again

A finished match never changes, with one exception: **parsing**. A match is
first available unparsed (scoreboard, items, KDA). After OpenDota parses the
replay, the same `GET /matches/{id}` returns much more (purchase log, skill
build, gold/xp graphs, lanes, wards). The coach and stats engine need the
parsed version. Valve keeps replays for only about two weeks, so a match
that isn't parsed by then generally never will be.

`MatchDetail.isParsed` (parser `version` or `od_data.has_parsed`) already
tells the two apart. Every stored match has one of three states:

| State | Refetch? |
|---|---|
| **Parsed** | Never. Final. |
| **Unparsed, recent** (under ~14 days old) | Only when it matters: after a parse finishes (`MatchParser` already refetches), or on pull-to-refresh, at most every 15 min |
| **Unparsed, old** (over ~14 days) | Never. Final; the page says detailed stats are unavailable |

Rules:

- **Store instantly:** the moment `GET /matches/{id}` succeeds (including
  `MatchParser`'s refetch), write it to the store, before the screen renders.
- **Open from the store first.** A final copy means no network call at all.
  A non-final copy shows immediately and refreshes only under the rules above.
- **Parse requests:** only from the Parse button. Decided 2026-12-13: the
  app never requests parses automatically (decision 3 above).

## 4. Keeping the history complete from install

"All history from install" needs more than storing what you happen to open,
because the recent list only holds your last 20 matches:

- Every match in the recent list is stored as a **summary** (hero, result,
  KDA, mode, time; what `Match` already has) the first time it's seen. That
  is the history record, whether or not you ever open it.
- The first launch records an **install date** for the account (synced).
- If, on refresh, none of the 20 recent matches is one we already have (you
  played more than 20 games since you last opened the app), fill the gap
  with `GET /players/{id}/matches?date=<days since the newest stored match>`,
  which returns all matches in that window in one call.
- Full details (scoreboard, parsed data) are fetched when you open a match,
  or ahead of time if auto-download is chosen (open question 2).

## 5. Things that change: profile and recent matches

Stored too, but with a freshness time (shown immediately, refreshed in the
background when stale):

| Data | Fresh for | Notes |
|---|---|---|
| Recent matches list | **5 minutes** | New entries become stored summaries (section 4) |
| Player profile (name, avatar, rank) | **24 hours** | Rank changes slowly; name/avatar rarely |
| Steam avatar images | until the URL changes | Already done; local Caches only, not synced |

"Fresh" means the screen opens with the stored copy and no network call. When
stale, the stored copy still shows at once and refreshes behind it. The list
shows "Updated 3 min ago" under the header. Profile and list timestamps are
per device (local), so each device decides its own refreshes.

## 6. Pull to refresh and manual refresh

- **Matches list:** pull always refetches profile and recent matches, ignoring
  freshness, with a 30-second floor so repeated pulls don't each cost two
  calls.
- **Match screen:** pull refetches only if the match isn't final. On a final
  match it ends with no network call. A "Re-download match" menu item covers
  the rare broken-data case.
- **Settings → Storage:** match count, size on this device, iCloud sync
  status, and "Delete all match history" (warns that it deletes it from
  iCloud and every device).

## 7. Storage: one synced store, one local store

The app ends up with two kinds of data, kept apart as the game data plan says:

| Data | Where | Synced |
|---|---|---|
| Game data (heroes, items, modes, images) | Bundled in the app, read-only | No; every device has it |
| Hero records + `CatalogSyncState` (until G1 removes them) | Local SwiftData store, as today | No |
| **Match history** (summaries, details, profile, parse flags) | **New SwiftData store, CloudKit private database** | **Yes** |
| Freshness timestamps, call counter, avatars | UserDefaults / Caches | No |

One `ModelContainer` with two `ModelConfiguration`s: the existing local one
(`cloudKitDatabase: .none`) and a `Matches` one with
`cloudKitDatabase: .private("iCloud.com.eduardco.Highground")`. Only the
match store syncs. The local hero store keeps its "delete and rebuild" rule
until G1 removes it; the match store never gets that treatment.

### What a stored match holds

- Fields we query or sort on: match id, start time, duration, patch id, game
  mode, lobby type, the account's hero and result, parse state, `fetchedAt`,
  `parseRequestedAt`.
- **The raw OpenDota JSON**, trimmed of fields we never use and compressed
  (LZFSE), in an `@Attribute(.externalStorage)` property (CloudKit stores it
  as an asset). Keeping the raw response means later screens (skill builds,
  graphs, wards) and changed stats formulas work on old matches **without
  refetching**.

Size: a summary is under 1 KB; a compressed unparsed match ~10–20 KB; a
parsed one ~100–300 KB. A heavy year (~1,500 matches, all opened and parsed)
is roughly 0.2–0.5 GB of the user's iCloud. Free iCloud is 5 GB, shared
with photos and backups, so it fits but isn't nothing (see open question 1).

### CloudKit rules the models must follow

SwiftData only syncs models that CloudKit can represent:

- **No `@Attribute(.unique)`.** Match id can't be enforced unique, so
  duplicates are possible (next section).
- **Every property optional or with a default value.**
- **Every relationship optional**, with an inverse, and no `.deny` delete
  rule. Simplest: no relationships at all; summary, detail and profile are
  separate models linked by match id / account id.
- **Schema changes are add-only once shipped.** After the schema is deployed
  to CloudKit's production environment, fields and models can be added but
  never renamed, retyped or removed. So: a `VersionedSchema` from day one,
  only additive (lightweight) migrations, and think twice before shipping a
  field. Anything likely to change shape lives inside the raw JSON blob.
- **Setup:** iCloud capability with CloudKit and the container above,
  Background Modes → Remote notifications on iOS/iPadOS (for push-driven
  sync), the same container on the native Mac target. Debug builds sync to
  CloudKit's development environment, App Store and TestFlight builds to
  production, so test data never mixes with real data. Deploy the schema to
  production in the CloudKit Console before the first TestFlight.

### Duplicates and conflicts

Two devices can fetch the same match before syncing, which gives two records
with the same match id. That's harmless because OpenDota sends the same data:

- Every lookup fetches by match id and picks the **best** copy: parsed over
  unparsed, then newest `fetchedAt`.
- A **dedup pass** runs after remote changes arrive (the store's remote change
  notification) and at launch: for each match id with more than one record,
  keep the best and delete the rest.
- Field conflicts (both devices edit one record) resolve last-writer-wins,
  which is fine here: the only fields that change are parse state and
  `parseRequestedAt`, and both only move forward.

### When iCloud is off, full, or the account changes

- **Not signed in, or iCloud Drive/the app turned off for iCloud:** the store
  works locally exactly the same; nothing syncs. Settings shows "History is
  only on this device". When iCloud is turned on later, existing local
  matches upload.
- **iCloud full:** uploads stop with a quota error; the app keeps working and
  storing locally, and Settings shows "iCloud is full; new matches stay on
  this device".
- **Signed out / switched account:** Core Data's CloudKit mirroring removes
  the previous account's synced data from the device; it comes back when
  that account signs in again. Worst case the app re-downloads from OpenDota,
  except parsed data for matches whose replays have since expired.
- **No app-level sync toggle at first;** it follows the system iCloud
  setting. Can be added later.

## 8. Offline behaviour

- Everything stored opens offline: list, profile, every stored match
  (including ones fetched on another device and synced), avatars, and all
  game data (bundled).
- When a refresh fails because there's no connection, the stored copy stays
  on screen with a small "Offline · updated 2 h ago" note, not an error.
- A match never fetched shows "Not downloaded yet; connect to load it".

## 9. Where the code goes

`HighgroundCore` stays Foundation-only (Android port; CloudKit is Apple-only):

- **Core:** `CachePolicy` (pure functions: is this match final, is this list
  fresh, is there a history gap, which duplicate wins), the request
  limiter/deduplicator around `OpenDotaClient`, `client.matchData(id:)`
  returning raw `Data` with the decoded `MatchDetail`, and
  `client.matches(accountID:sinceDays:)`. Unit-tested with fixtures and a
  fake clock.
- **Core protocol:** `MatchStore` (get/put summaries, matches, profile; mark
  parse requested). Android backs it with a local Room database (and later
  its own sync, if any).
- **App:** `SwiftDataMatchStore` (CloudKit-synced models, dedup pass) and a
  `MatchRepository` the models call instead of the client: store first, then
  network per policy, then store. `MatchParser` writes through it.

## 10. Build order

- **C1 Match store, local.** The new `Matches` store with a `VersionedSchema`
  and CloudKit-compatible models (built to the rules above from the start),
  `MatchRepository`, store on fetch, open from the store, best-copy lookup.
- **C2 History and freshness.** Summaries from the recent list, install date,
  gap fill, profile/list TTLs, "Updated … ago", 30 s pull floor, offline notes.
- **C3 iCloud sync.** Turn on the private CloudKit database, capabilities and
  entitlements, dedup pass, iCloud status in Settings. Needs the Apple
  Developer account and the CloudKit container created.
- **C4 Client hygiene.** Request sharing, pacing, 429 back-off, daily
  counter. (No automatic parse requests: decided 2026-12-13.)
- **C5 Settings → Storage** and "Delete all match history".

## 11. Still open for Eduard

1. **Size cap:** with "keep forever" and iCloud, is there any cap or
   trimming? Proposed: none for now; Settings shows the size, and if it ever
   matters, old matches can drop their raw JSON and keep the summary.
2. **Auto-download details:** decided in part (2026-12-13): the match *list*
   refreshes automatically and parses are never requested automatically.
   Whether full details of each new match are also downloaded without
   opening it is not confirmed; until then details are fetched when a match
   is opened.
3. **History from before install:** for Eduard's own tracked games, the
   Debug-only tracker import backfills back to Oct 2025 (task 003). For
   other users: summaries for everything (one call), details only on demand;
   decide when trends are built.
4. ~~Other people's matches~~: decided, not kept forever (decision 5).
