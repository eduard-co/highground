#!/bin/bash
# Refreshes the game data bundled in HighgroundCore from OpenDota constants.
# gameModeNames.json in the same folder is Highground's own and isn't touched.
# Run it by hand after each Dota patch (see docs/game-data-plan.md), check the
# diff, run the tests, and commit.
#
# Usage: scripts/update-game-data.sh
# Needs: curl, jq (both ship with macOS).

set -euo pipefail

# Bump when the trimming or file layout changes; recorded in manifest.json.
FORMAT_VERSION=1

API="https://api.opendota.com/api/constants"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/HighgroundCore/Sources/HighgroundCore/Resources/GameData"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$OUT"

fetch() {
    curl --fail --silent --show-error --retry 3 "$API/$1" -o "$TMP/$1.json"
}

fetch items
fetch game_mode
fetch lobby_type
fetch patch

# Items: keep only what screens and stats need. Same shape as OpenDota
# (keyed by internal name), so the decoder reads full and trimmed files alike.
jq -S 'with_entries(.value |= {
        id,
        dname,
        cost,
        qual,
        img: (.img // null | if . then sub("\\?.*$"; "") else . end),
        components
    })' "$TMP/items.json" > "$OUT/items.json"

jq -S '.' "$TMP/game_mode.json" > "$OUT/game_mode.json"
jq -S '.' "$TMP/lobby_type.json" > "$OUT/lobby_type.json"
jq '[.[] | {id, name, date}]' "$TMP/patch.json" > "$OUT/patch.json"

# The npm version of dotaconstants is the best "which data is this" signal.
CONSTANTS_VERSION="$(curl --fail --silent https://registry.npmjs.org/dotaconstants/latest | jq -r '.version' || echo unknown)"
LATEST_PATCH="$(jq -r 'max_by(.id).name' "$OUT/patch.json")"
LATEST_PATCH_ID="$(jq -r 'max_by(.id).id' "$OUT/patch.json")"

jq -n -S \
    --arg patch "$LATEST_PATCH" \
    --argjson patchID "$LATEST_PATCH_ID" \
    --arg constantsVersion "$CONSTANTS_VERSION" \
    --argjson formatVersion "$FORMAT_VERSION" \
    --arg updatedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{patch: $patch, patchID: $patchID, constantsVersion: $constantsVersion, updatedAt: $updatedAt, formatVersion: $formatVersion,
      files: ["items.json", "game_mode.json", "lobby_type.json", "patch.json"]}' \
    > "$OUT/manifest.json"

echo "Game data updated to patch $LATEST_PATCH (dotaconstants $CONSTANTS_VERSION) in $OUT"
