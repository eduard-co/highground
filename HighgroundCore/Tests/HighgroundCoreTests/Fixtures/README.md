# Golden fixtures

Real OpenDota match JSON plus the expected stats output, saved as files.
Every StatsEngine calculation gets a fixture here. The same files run against
the Kotlin port later to prove the two produce identical results.

Naming: `<match_id>.match.json` (input) and `<match_id>.expected.json` (output).

Current files (trimmed real responses for account 47868590):
`player.json`, `recentMatches.json` (3 matches), `heroes.json` (6 heroes, one or more per attribute, full fields),
`9141245212.match.json` (a Turbo match from `/matches/{id}`, unparsed; `od_data`, `metadata`, `picks_bans`, per-player `benchmarks` and `ability_upgrades_arr` removed).

`constants/`: trimmed copies of the bundled game data files (a few items
incl. BKB with its recipe and components, a neutral item and enchantment;
four game modes; two lobby types; the last two patches; `gameModeNames.json` and a
manifest), in the same shape `scripts/update-game-data.sh` writes.
