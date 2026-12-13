# Caching plan: OpenDota player and match data

Status: plan only, nothing built yet (written 2026-12-13).
Goal: the app asks OpenDota for something once and keeps it, so screens open
instantly, work offline and don't use up OpenDota's free limits.

Out of scope: game reference data (heroes, items, modes, images). It's
bundled and updated by hand per patch ([game-data-plan.md](game-data-plan.md)).
The one leftover is `HeroCatalog`'s daily `/constants/heroes` download, which
phase G1 removes. Until then it is the only background OpenDota call besides
the ones below.

---

## 1. What we fetch today, and why it repeats

| Call | Used by | Today |
|---|---|---|
| `GET /players/{id}` | Matches tab header | Every time the tab loads or is pulled |
| `GET /players/{id}/recentMatches` | Matches list | Same |
| `GET /matches/{id}` | Match screen | **Every time a match is opened**, nothing kept |
| `GET /constants/heroes` | `HeroCatalog` | Once a day (goes away in G1) |
| Steam avatars | Header, scoreboard | Already cached on disk (`CachedRemoteImage`) |

`MatchesModel` and `MatchDetailModel` call `OpenDotaClient` directly and only
hold results in memory, so leaving and reopening a match fetches it again,
and every app launch starts from nothing.

## 2. OpenDota's limits

OpenDota doesn't publish the free numbers clearly; current third-party docs
say **about 60 calls a minute and 2,000 a day without a key** (older official
wording was 50,000 a month). A free or paid API key raises them. Either way,
the daily cap is what we'd hit: opening 20 matches, pulling to refresh a few
times and requesting parses is maybe 50 calls, which is fine, but a history
backfill (section 8) or a bug that loops would not be.

So the client should:

- **Never fetch what the cache can answer** (the main point of this plan).
- **Share in-flight requests:** two views asking for the same match at once
  get one network call (an actor keyed by URL).
- **Pace itself:** at most ~1 call a second on average, bursts allowed.
- **Back off on HTTP 429** (honour `Retry-After` if sent, else 2 s, 4 s,
  8 s…, max 60 s) and show cached data meanwhile, never a hard error when a
  copy exists.
- **Read the rate-limit headers** OpenDota sends, if present, and log them in
  Debug builds so we can see real usage.
- Keep a **daily call counter** (UserDefaults) visible in Settings in Debug.

## 3. Match details: cache on first fetch, then (almost) never again

A finished match never changes, with one exception: **parsing**. A match is
first available "unparsed" (scoreboard, items, KDA). After someone asks
OpenDota to parse the replay, the same `GET /matches/{id}` returns much more
(purchase log, skill build, gold/xp graphs, lane data, wards). The coach and
stats engine need the parsed version. Valve keeps replays only for a limited
time (roughly one to two weeks), so a match that isn't parsed by then
generally never will be.

So every cached match has one of three states:

| State | How we know | Refetch? |
|---|---|---|
| **Parsed** | `version` is non-null in the response (OpenDota's parse marker) | Never. Final. |
| **Unparsed, recent** (under ~14 days old) | `version` null, `start_time` recent | Yes, but only when it matters: after we requested a parse and the job finishes, or on pull-to-refresh, at most every 15 min |
| **Unparsed, old** (over ~14 days) | `version` null, `start_time` old | Never. Treat as final; the screen says "detailed stats unavailable" |

Rules:

- **Cache instantly:** the moment `GET /matches/{id}` succeeds, write it to
  the store, before the screen even renders it.
- **Open from the store first.** If a final copy exists, no network call at
  all. If a non-final copy exists, show it immediately and refresh in the
  background only under the rules above.
- **Parse requests** (roadmap weeks 2–3): when a match of yours appears in
  the recent list unparsed, `POST /request/{id}` once, remember the job and
  that we asked, check `GET /request/{jobId}` with growing gaps (30 s, 1 min,
  2 min… for at most ~15 min), then refetch the match once. Never ask twice
  for the same match.

### Keep matches 30 days, or longer?

**Recommendation: keep your own matches forever, and expire only matches you
merely looked at.** Reasons:

- Finished matches never change, so a 30-day age limit throws away data
  that's still correct, only to download it again later.
- Trends, benchmarks against your own history and weekly coach reviews need
  your past matches. After a 30-day purge the app would have to refetch them
  from OpenDota, the exact thing we're trying to avoid, and unparsed-then
  parsed data may no longer be recoverable once the replay expired.
- Size is small. An unparsed match is roughly 30–60 KB of JSON; a parsed one
  is around 0.5–2 MB raw. Trimmed of fields we never use and compressed, a
  parsed match is ~100–300 KB. A thousand of your own matches is well under
  half a GB at worst, and far less if we trim aggressively.

Where 30 days *does* fit: **"visited" matches** that aren't yours (opened from
someone else's profile later, a pro match, a friend's game). Those go after
**30 days without being opened**, and also when the cache passes a size cap
(section 6).

## 4. Things that change: profile and recent matches

These are cached too, but with a freshness time (shown immediately, refreshed
in the background when stale):

| Data | Fresh for | Notes |
|---|---|---|
| Recent matches list | **5 minutes** | Each new entry is also written as a lightweight match summary, so the list builds up history over time |
| Player profile (name, avatar, rank) | **24 hours** | Rank changes slowly; name/avatar rarely |
| Parse job status | while a job is running | Section 3 |
| Steam avatar images | until the URL changes | Already done |

"Fresh" means: open the screen with the cached copy and no network call. When
stale, still show the cached copy at once and refresh behind it
(stale-while-revalidate). The list shows "Updated 3 min ago" under the header.

## 5. Pull to refresh and manual refresh

- **Matches list:** pull always refetches profile and recent matches, ignoring
  freshness, but with a 30-second floor so repeated pulls don't each cost two
  calls. Any new matches get their summaries stored; details are not
  prefetched (that's decision 4).
- **Match screen:** pull refetches only if the match isn't final (an unparsed
  recent match, to check for a parse). On a final match, pull does nothing
  network-wise; it just ends. A "Re-download match" item in a menu covers the
  rare broken-data case.
- **Settings → Storage:** shows cache size and match count, with "Clear viewed
  matches" and "Clear all cached data" (the second warns that your history
  will be downloaded again).

## 6. Storage, size and eviction

**Where:** a separate SwiftData store for match and player data, as the game
data plan already suggests, in Application Support (not Caches: iOS may wipe
Caches at any time, and this becomes your match history). Separate from the
current hero store so it can get a proper `VersionedSchema` +
`SchemaMigrationPlan` from day one, instead of today's "delete and rebuild on
schema change" container.

**What a cached match holds:**

- Decoded fields we query or sort on: match id (unique), start time, duration,
  patch id, game mode, lobby type, hero id and result for the account it
  belongs to, parse state, `fetchedAt`, `lastOpenedAt`, `isMine`.
- **The raw OpenDota JSON**, trimmed and compressed (LZFSE via
  `NSData.compressed`), in an `@Attribute(.externalStorage)` blob. Keeping the
  raw response means new screens (skill builds, graphs, wards) can decode
  fields we don't read today **without refetching**, and the stats engine can
  re-run on old matches after we change a formula.

**Eviction** (runs at launch, at most once a day):

1. Visited (not-mine) matches not opened for 30 days → deleted.
2. If the store is still over the cap (proposed **500 MB** on iPhone/iPad,
   higher or none on Mac), delete visited matches by oldest `lastOpenedAt`
   first, then trim the raw JSON of your oldest *unparsed* matches down to
   the summary fields. Your parsed matches are never evicted automatically.
3. On a low-storage warning, do step 2 down to 80% of the cap.

## 7. Offline behaviour

- Everything cached opens offline: list, profile, every stored match, avatars,
  and all game data (bundled).
- When a refresh fails because there's no connection, keep the cached copy on
  screen with a small "Offline · updated 2 h ago" note instead of an error.
- A match never opened before shows "Not downloaded yet; connect to load
  it" when offline.
- Parse requests queue and go out on the next launch or pull with a
  connection.

## 8. Where the code goes

Keeping `HighgroundCore` Foundation-only (Android port):

- **Core:** `CachePolicy` (pure functions: is this match final, is this list
  fresh, what to evict, given dates and sizes), the parse-state detection,
  a request limiter/deduplicator around `OpenDotaClient`, and a
  `client.matchData(id:)` that returns raw `Data` alongside the decoded
  `MatchDetail`. All unit-tested with fixtures and a fake clock.
- **Core protocol:** `MatchStore` (get/put match, summaries, profile,
  `lastOpenedAt`), so the Kotlin port can back it with Room.
- **App:** `SwiftDataMatchStore` implementing it, and a `MatchRepository`
  that the two models call instead of the client: "give me match X" → store,
  then network per policy, then store.

The same store works on iPhone, iPad and Mac; each device keeps its own
copy (see decision 3).

## 9. Build order

- **C1 Match store + cache-first match screen.** Separate SwiftData store
  with migration plan, `MatchRepository`, write on fetch, open from the store,
  parse-state detection. Biggest win, smallest change.
- **C2 List and profile freshness.** Cached recent list and profile with the
  TTLs above, "Updated … ago", 30 s pull floor, offline notes.
- **C3 Client hygiene.** Request sharing, pacing, 429 back-off, daily counter.
- **C4 Parse requests.** Request and poll parses, refetch once when done
  (this is the roadmap's weeks 2–3 parse item).
- **C5 Storage screen + eviction.** Settings → Storage, the eviction pass.

## 10. Decisions for Eduard

1. **30 days or forever?** Recommended: your own matches forever; only
   matches you merely viewed expire after 30 days unopened. (Your
   suggestion was 30 days for everything.)
2. **Size cap** for the cache: 500 MB on iPhone/iPad proposed; Mac uncapped?
3. **iCloud sync** of the match cache between iPhone, iPad and Mac
   (SwiftData + CloudKit), or each device downloads its own? Recommended:
   each device on its own for now; revisit at the product decision gate.
4. **Prefetch details** for new matches in the recent list (20 calls when 20
   new games appear), so the coach can run without you opening each match?
   Recommended: yes, but only for your own matches and only once C3 pacing
   exists.
5. **History backfill:** download your older matches (`/players/{id}/matches`
   gives the whole list in one call, details one call each) for trends?
   At 2,000 calls/day without a key that's days of trickle; a free OpenDota
   API key would help. Recommended: decide when trends are built.
