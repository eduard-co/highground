# 008: Track only All Pick, Ranked and Turbo matches

- id: 008
- title: Track only All Pick, Ranked and Turbo matches
- status: todo
- depends_on: [002, 003]
- touches: [HighgroundCore/Sources/HighgroundCore/Models/Match.swift, HighgroundCore/Sources/HighgroundCore/MatchStore/, HighgroundCore/Sources/HighgroundCore/OpenDotaClient/OpenDotaClient.swift, HighgroundCore/Sources/HighgroundCore/TrackerImport/, HighgroundCore/Tests/, Highground/Features/Matches/]
- created: 2026-12-13

## Goal
The app keeps and shows only All Pick (unranked), Ranked and Turbo matches.
Every other mode (bot games, custom games, Ability Draft, events, practice
lobbies, …) is ignored at fetch, import and store.

## Context
- Eduard (2026-12-13): "the app should track only all pick, ranked and
  turbo matches. nothing else." Recorded in docs/match-database-design.md §9
  decision 7 and docs/caching-plan.md decision 4.
- `GameMode` (Core `Models/Match.swift`) today has `ranked`, `turbo`, `other`
  (Turbo = game_mode 23; Ranked = lobby_type 7; everything else `other`).
  Unranked All Pick falls into `other`.
- Where matches enter the app: `MatchRepository.fetchRecentMatches`,
  `fetchMatch`/`parseMatch` (opening a match), `OpenDotaClient.playerMatches`
  (history), `TrackerBackfill` (Debug import).

## Steps (suggested)
1. Core: a single `GameMode.isTracked`-style rule. Confirm the exact OpenDota
   ids on real matches first: Turbo is game_mode 23; Ranked is lobby_type 7
   (game_mode 22 Ranked All Pick); unranked All Pick is lobby_type 0 with
   game_mode 22 (current client) or 1 (older). Add an `allPick` case or
   equivalent so the list can label it.
2. Filter in the repository: rows from the recent list and history calls
   that aren't tracked are not saved and not shown. `/players/{id}/matches`
   can also filter server-side with `game_mode`/`lobby_type` params.
3. Opening an untracked match someone links to: decide with task 011 (it
   isn't the user's own tracked history; show it, don't keep it).
4. Existing stored rows of other modes: remove them at launch once (they
   can be re-downloaded), never touching annotations.
5. Tests with fixtures for each mode; compile; `swift test`.

## Done when
- Only All Pick, Ranked and Turbo appear in the match list and the store.
- The history call and the tracker backfill skip other modes.
- Build and core tests pass.

## Notes
- Mode filters in Trends (PLAN.md) then have three values: All Pick, Ranked,
  Turbo.
