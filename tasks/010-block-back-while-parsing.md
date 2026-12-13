# 010: Block Back on the match screen while a parse runs

- id: 010
- title: Block Back on the match screen while a parse runs
- status: todo
- depends_on: []
- touches: [Highground/Features/Matches/MatchDetailView.swift, Highground/Features/Matches/MatchDetailModel.swift]
- created: 2026-12-13

## Goal
While a match is being parsed (after tapping Parse), the user can't leave
the single match screen with Back, so the parse isn't abandoned halfway.

## Context
- Eduard (2026-12-13): "at one point we have to prevent the 'Back' action
  while on a single match screen and while it is parsing." Not urgent ("at
  one point"). Recorded in docs/caching-plan.md decision 6.
- Today leaving the screen calls `MatchDetailModel.cancelParse()`, which
  stops waiting (OpenDota keeps parsing on its side).

## Steps (suggested)
1. While `parseRequest == .parsing`: hide the back button
   (`navigationBarBackButtonHidden`), turn off the swipe-back gesture, and on
   macOS/iPad disable the sidebar/back navigation for that screen if
   possible; show why ("Parsing… this takes up to a few minutes").
2. Offer an explicit Cancel that stops waiting and re-enables Back, so the
   user is never stuck if OpenDota hangs (the parser already times out).
3. Tab switches: decide whether switching tabs is allowed (it keeps the
   screen alive, so probably yes).
4. Compile for iOS and macOS.

## Done when
- Back is unavailable during a parse and returns when it ends, fails or is
  cancelled.
- Build passes on iOS and macOS.
