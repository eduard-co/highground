# 011: Don't keep other people's matches forever

- id: 011
- title: Don't keep other people's matches forever
- status: todo
- depends_on: [002]
- touches: [HighgroundCore/Sources/HighgroundCore/MatchStore/, Highground/Data/, HighgroundCore/Tests/]
- created: 2026-12-13

## Goal
"Keep forever" applies only to the user's own matches. Matches that belong
only to other players (opened from someone else's profile or a link) are a
cache that the app can evict and the user can delete.

## Context
- Eduard (2026-12-13), asked whether friends' matches should be kept
  forever: "no, these can be deleted." Recorded in docs/caching-plan.md
  decision 5.
- Today every fetched `StoredMatch` is kept, synced and never removed
  (`MatchRepository.keep`). A match is "own" when the user's account has a
  `PlayerMatch` row for it (or a `MatchAnnotation`).
- There is no "other player" screen yet, so today almost every stored match
  is own; this task sets the rule before that screen exists.

## Steps (suggested)
1. Core: a rule for "own" vs "other" matches, and an eviction policy for
   others (e.g. not opened for 30 days, or over N matches; pick one and note
   it in caching-plan).
2. Decide where others live: same synced store marked as cache, or a local
   (non-iCloud) cache store so they never use the user's iCloud space.
   Recommended: local cache store.
3. Eviction at launch; a "Delete other players' matches" action for C5
   (Settings → Storage).
4. Never evict a match that has an annotation or an own row.
5. Tests; compile; `swift test`.

## Done when
- Other people's matches can be evicted and deleted; own matches never are.
- Build and core tests pass.
