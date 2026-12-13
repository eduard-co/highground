# 006: Turn the Heroes tab into a compact list

- id: 006
- title: Turn the Heroes tab into a compact list
- status: todo
- depends_on: []
- touches: [Highground/Features/Heroes/HeroesView.swift, Highground/Theme/GameImages.swift]
- created: 2026-12-13

## Goal
The Heroes tab is an actual list: each row has the hero's small icon, name,
what the hero is (roles, attack type, primary attribute), and a small graph of
the attributes, laid out neatly.

## Context
- Eduard (2026-12-13): "making the hero list an actual list. and on each line,
  a little graph with the attributes, what the hero is, etc. And instead of
  using the big image in the main list, use their small icon nicely arranged."
- Today `HeroesView.swift` shows an adaptive portrait grid (`LazyVGrid`,
  `HeroCard` with the big image) grouped by primary attribute, with search.
  `AttributeBadge` exists and can be reused.
- Small hero icons are already bundled (minimap icons; `bundledIconURL` in
  `GameAssets.swift`). Hero base stats (str/agi/int base and gain, attack type,
  roles) are in the bundled `heroes.json`.
- The hero detail page (`HeroDetailView.swift`) stays as is; rows open it.

## Steps (suggested)
1. Replace the grid with a `List` (keep the grouping by attribute and the search).
2. Row: small icon, name, a line with attack type and roles, and a compact
   attribute graph, for example three small bars for strength, agility and
   intelligence (base plus gain at level 1 or 30, with the primary one
   highlighted), using the theme's attribute colours.
3. Make rows look right on iPhone, iPad and Mac; on wide screens the row can
   show more roles or numbers.
4. Verify with the `xcodebuild` compile. No simulator runs; Eduard checks it.

## Done when
- The Heroes tab is a list with small icons, roles/attack type and an attribute
  graph on every row, search and grouping still work, and rows open the hero page.
- The build passes.

## Notes
- If task 004 has landed, read heroes through `GameData.current`.
