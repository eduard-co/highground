# Golden fixtures

Real OpenDota match JSON plus the expected stats output, saved as files.
Every StatsEngine calculation gets a fixture here. The same files run against
the Kotlin port later to prove the two produce identical results.

Naming: `<match_id>.match.json` (input) and `<match_id>.expected.json` (output).

Current files (trimmed real responses for account 47868590):
`player.json`, `recentMatches.json` (3 matches), `heroes.json` (6 heroes, one or more per attribute, full fields),
`9141245212.match.json` (an unparsed Turbo match from `/matches/{id}`, unparsed; `od_data`, `metadata`, `picks_bans`, per-player `benchmarks` and `ability_upgrades_arr` removed).

`constants/`: samples of OpenDota's constants files (patch 7.42a): a few items
incl. BKB with its recipe and components, a neutral item and enchantment;
Anti-Mage's abilities, talents and kit plus some odd entries; four game modes;
two lobby types; the last two patches; `gameModeNames.json` and a manifest.
Items and abilities keep OpenDota's untrimmed values (`false`, "undefined"),
minus lore, so the decoders are tested on them. In `patchnotes.json` the
Ogre Axe and Anti-Mage lines are made up.

`9140669722.match.json`: a parsed match (`version` 22, `od_data.has_parsed`),
trimmed to the fields the match decoder reads (parsed timelines and logs
removed; the full response is ~350 KB).

