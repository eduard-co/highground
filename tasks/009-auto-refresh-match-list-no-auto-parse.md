# 009: Refresh the match list on app open; never auto-parse

- id: 009
- title: Refresh the match list on app open; never auto-parse
- status: todo
- depends_on: [002]
- touches: [Highground/App/HighgroundApp.swift, Highground/Features/Matches/MatchesView.swift, Highground/Features/Matches/MatchesModel.swift]
- created: 2026-12-13

## Goal
Opening the app, or coming back to it, refreshes the match list from
OpenDota without a pull-to-refresh. The app never sends a parse request on
its own.

## Context
- Eduard (2026-12-13): "Yeah, refresh the match list. Don't send auto parse
  requests." Recorded in docs/caching-plan.md decision 3.
- Today `MatchesView` loads in `.task`, which runs when the Matches tab first
  appears, not when the app returns to the foreground, and not if the app
  opens on another tab.
- Parse requests today only come from the Parse button
  (`MatchDetailModel.requestParse`); keep it that way.

## Steps (suggested)
1. Refresh the recent list when the scene becomes active (`scenePhase`),
   whichever tab is showing, with a short minimum interval (e.g. a few
   minutes) so switching apps doesn't spam OpenDota.
2. Share one in-flight refresh between app open and the Matches screen.
3. Leave a comment where parse requests are made saying they're user-only.
4. Compile; `swift test`.

## Done when
- Coming back to the app refreshes the list (seen in code; Eduard checks it
  manually).
- No code path calls `requestParse` except the Parse button.

## Notes
- Downloading full details of new matches without opening them is still
  not confirmed (caching-plan §11 item 2); not part of this task.
