# 001: Show every repo file and folder in Xcode's navigator

- id: 001
- title: Show every repo file and folder in Xcode's navigator
- status: done
- depends_on: []
- touches: [Highground.xcodeproj/project.xcproj, scripts/, README.md (one line on the convention)]
- created: 2026-12-13

## Goal
Everything Eduard sees in Finder at the repo root also shows in Xcode's Project
Navigator, and new files show up on their own without anyone adding them by hand.

## Context
Eduard: "not every file and folder shows up in xcode, so there's a difference
between it and finder. can you fix that for all files and going forward?"

What the project references today (`Highground.xcodeproj/project.xcproj`,
Xcode 27 JSON format; `xcodeproj group ls` confirms):

| Repo item | In Xcode? | How |
|---|---|---|
| `Highground/` | yes | filesystem-synchronized folder, member of target Highground |
| `HighgroundTests/` | yes | filesystem-synchronized folder, member of target HighgroundTests |
| `HighgroundCore/` | yes, as a package | `packages: [{kind: local, path: HighgroundCore}]`; Xcode shows the package's own tree |
| `docs/` (README, architecture, caching-plan, coach-spec, game-data-plan, match-database-design) | **no** | not referenced |
| `scripts/` (`update-game-data.sh`) | **no** | not referenced |
| `tasks/` (this folder) | **no** | not referenced |
| `README.md`, `README-ELI5.md`, `PLAN.md` | **no** | not referenced |
| `.gitignore` | no | hidden in Finder too; optional |

So the gap is everything that is not app, test or package code. Synchronized
folders are already used for the two targets, which is why new Swift files
there appear by themselves.

## Steps (suggested)
1. Add synchronized folders **with no target membership** for `docs/`,
   `scripts/` and `tasks/`, so Xcode lists their contents (including future
   files) but never compiles or bundles them:
   `xcodeproj group add docs --filesystem-path docs` (same for `scripts`, `tasks`).
   Check the resulting JSON has `{ "kind": "folder", "path": "docs" }` with no
   `target-membership`. Use the `xcodeproj` tool and `xcprojformatter --update`,
   not hand edits.
2. Add the loose root files (`README.md`, `README-ELI5.md`, `PLAN.md`) as plain
   file references at the project root (`xcodeproj group add-file README.md --group /`
   or similar), again with no target membership. A synchronized group cannot
   point at the repo root itself, since it would swallow the targets and `.build/`.
3. Confirm `HighgroundCore` shows in the navigator as the local package with
   `Sources/`, `Tests/` and `Package.swift` visible. If it doesn't, note why;
   don't add a second, duplicate folder reference for it.
4. Going forward: new files inside any synchronized folder appear by themselves.
   Only new **top-level** files or folders still need a step. Add
   `scripts/check-xcode-navigator.sh` that lists every non-hidden top-level repo
   entry not referenced in `project.xcproj` (ignoring `Highground.xcodeproj`,
   `.build`, `DerivedData`) and exits non-zero if any are missing. Mention it in
   one line in `README.md` and in project memory: "new top-level folder → add it
   as a synchronized folder with no target".
5. Verify: `xcodebuild build -project Highground.xcodeproj -scheme Highground -destination 'generic/platform=iOS Simulator'`
   still passes, and the built app contains no `.md` or `.sh` files. Run the new
   check script and see it pass. No simulator runs.
6. Commit locally with only the project file, the script, the README line and
   this task file.

## Done when
- `xcodeproj group ls` lists `docs`, `scripts`, `tasks` (synchronized, no
  target) and the three root Markdown files, plus the existing items.
- The build passes and no docs or scripts end up in the app bundle.
- `scripts/check-xcode-navigator.sh` exists, passes now, and fails if a new
  top-level folder is added without a reference.
- Eduard opens the project and the navigator matches Finder (his manual check).

## Notes
- Another thread editing `project.xcproj` at the same time would conflict, so
  this task runs alone on that file. Xcode reloads the project when it changes.
- iCloud has created `" 2"` duplicates before (seen under `HighgroundCore/.build/`,
  which is gitignored and hidden). If any appear in the newly shown folders,
  delete the duplicates rather than referencing them.
- Done 2026-12-13. `docs/`, `scripts/`, `tasks/` are synchronized folders with
  no target; `README.md`, `README-ELI5.md`, `PLAN.md` are plain file refs at
  the root. iOS Simulator build passes and the built app has no `.md`/`.sh`.
  `scripts/check-xcode-navigator.sh` passes, and fails with a probe folder.
  `HighgroundCore` stays as the local package only (no duplicate folder ref);
  the check script counts its `packages` path as shown. Checking the navigator
  in the Xcode window is left to Eduard. No `" 2"` duplicates found. Commit: aa6e8be.
