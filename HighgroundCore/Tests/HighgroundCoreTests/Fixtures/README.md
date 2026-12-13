# Golden fixtures

Real OpenDota match JSON plus the expected stats output, saved as files.
Every StatsEngine calculation gets a fixture here. The same files run against
the Kotlin port later to prove the two produce identical results.

Naming: `<match_id>.match.json` (input) and `<match_id>.expected.json` (output).

Current files (trimmed real responses for account 47868590):
`player.json`, `recentMatches.json` (3 matches), `heroes.json` (6 heroes, one or more per attribute, full fields).
