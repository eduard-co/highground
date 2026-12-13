# 012: MMR and conduct entry forms (tentative)

- id: 012
- title: MMR and conduct entry forms (tentative)
- status: blocked
- depends_on: [002]
- touches: [Highground/Features/Settings/, Highground/Features/ (new Account screen, if used)]
- created: 2026-12-13

## Goal
Small in-app forms to add and edit MMR checkpoints and Valve conduct
summaries, so they no longer need the tracker sheets.

## Context
- Eduard (2026-12-13): "That maybe yes." Tentative, so this task is
  **blocked until Eduard confirms** he wants it. Recorded in
  docs/match-database-design.md §9 decision 4.
- Models exist (`MMRCheckpoint`, `ConductSummary`, task 002); the Debug
  tracker import fills them (task 003). Entries made here get
  `source = .manual`, which the import never overwrites.
- Fields: design §2.4 (MMR) and §2.6 (conduct).

## Steps (suggested)
1. MMR: date, MMR, optional label, medal, trigger match (pick from recent
   matches), confidence, note.
2. Conduct: summary date, window-end match, the counts and the behaviour
   score.
3. Lists to view, edit and delete both, under Settings or an Account screen.
4. Compile for iOS and macOS.

## Done when
- Both can be added, edited and deleted in the app and survive relaunch.

## Notes
- Blocked: waiting on Eduard's yes ("maybe yes" on 2026-12-13).
