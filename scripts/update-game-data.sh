#!/bin/bash
# Refreshes ALL game data bundled in HighgroundCore from OpenDota: the data
# files and every image (item icons, hero portraits and minimap icons).
# Plain-language guide: docs/UPDATING-GAME-DATA.md
#
# Every run is a full refresh, never incremental: after a patch, data and
# images are replaced together so they always match one patch. Everything is
# downloaded into a staging folder first; the bundled folder is only synced
# to it once the data files have all downloaded, so a failed run changes nothing.
# gameModeNames.json is Highground's own (hand-edited) and is kept as is.
#
# Usage: scripts/update-game-data.sh
# Needs: curl, jq, sips, rsync (all ship with macOS).

set -euo pipefail

# Bump when the trimming or file layout changes; recorded in manifest.json.
FORMAT_VERSION=2

API="https://api.opendota.com/api/constants"
CDN="https://cdn.cloudflare.steamstatic.com"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/HighgroundCore/Sources/HighgroundCore/Resources/GameData"
OWN_FILES=(gameModeNames.json)   # hand-edited, carried over untouched
TMP="$(mktemp -d)"
STAGE="$TMP/GameData"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$STAGE" "$TMP/raw"

# --- Data -------------------------------------------------------------------

fetch() {
    curl --fail --silent --show-error --retry 3 "$API/$1" -o "$TMP/raw/$1.json"
}

echo "Downloading data…"
for resource in heroes items game_mode lobby_type patch; do
    fetch "$resource"
done

# Strip OpenDota's "?t=…" / trailing "?" cache-busters from image paths.
CLEAN='if . then sub("\\?.*$"; "") else . end'

# Items: keep only what screens and stats need. Same shape as OpenDota
# (keyed by internal name), so the decoder reads full and trimmed files alike.
jq -S "with_entries(.value |= {id, dname, cost, qual, img: (.img // null | $CLEAN), components})" \
    "$TMP/raw/items.json" > "$STAGE/items.json"

# Heroes: full entries (base stats are used by the Heroes tab), paths cleaned.
jq -S "map_values(.img |= ($CLEAN) | .icon |= ($CLEAN))" \
    "$TMP/raw/heroes.json" > "$STAGE/heroes.json"

jq -S '.' "$TMP/raw/game_mode.json" > "$STAGE/game_mode.json"
jq -S '.' "$TMP/raw/lobby_type.json" > "$STAGE/lobby_type.json"
jq '[.[] | {id, name, date}]' "$TMP/raw/patch.json" > "$STAGE/patch.json"

# --- Images -----------------------------------------------------------------
# Stored under images/ with the CDN path after /apps/dota2/images/dota_react/,
# e.g. images/items/black_king_bar.png. Hero portraits are opaque and large,
# so they're converted to JPEG; icons keep PNG (transparency).

IMAGE_PREFIX="/apps/dota2/images/dota_react/"

{
    jq -r '.[] | .img // empty' "$STAGE/items.json"
    jq -r '.[] | .img // empty, .icon // empty' "$STAGE/heroes.json"
} | grep "^$IMAGE_PREFIX" | sort -u > "$TMP/images.txt"

echo "Downloading $(wc -l < "$TMP/images.txt" | tr -d ' ') images…"
export CDN IMAGE_PREFIX STAGE
# Prints the path of each image that failed to download.
xargs -P 8 -I{} sh -c '
    rel="${1#$IMAGE_PREFIX}"
    dest="$STAGE/images/$rel"
    mkdir -p "$(dirname "$dest")"
    # Check the file too: curl can exit 0 on a 404 without writing anything.
    if curl --fail --silent --retry 3 "$CDN$1" -o "$dest" && [ -s "$dest" ]; then :; else rm -f "$dest"; echo "$1"; fi
' _ {} < "$TMP/images.txt" > "$TMP/missing.txt"

# Hero portraits (images/heroes/*.png, not icons/) → JPEG.
find "$STAGE/images/heroes" -maxdepth 1 -name '*.png' | while read -r png; do
    sips -s format jpeg -s formatOptions 80 "$png" --out "${png%.png}.jpg" > /dev/null
    rm "$png"
done
# Re-encode the remaining PNGs: some CDN icons carry ~2 MB of embedded
# metadata for an 88×64 image; re-saving drops it.
find "$STAGE/images" -name '*.png' -size +100k | while read -r png; do
    sips -s format png "$png" --out "$png" > /dev/null
done

# --- Manifest ---------------------------------------------------------------

# The npm version of dotaconstants is the best "which data is this" signal.
CONSTANTS_VERSION="$(curl --fail --silent https://registry.npmjs.org/dotaconstants/latest | jq -r '.version' || echo unknown)"
LATEST_PATCH="$(jq -r 'max_by(.id).name' "$STAGE/patch.json")"
LATEST_PATCH_ID="$(jq -r 'max_by(.id).id' "$STAGE/patch.json")"
IMAGE_COUNT="$(find "$STAGE/images" -type f | wc -l | tr -d ' ')"

jq -n -S \
    --arg patch "$LATEST_PATCH" \
    --argjson patchID "$LATEST_PATCH_ID" \
    --arg constantsVersion "$CONSTANTS_VERSION" \
    --argjson formatVersion "$FORMAT_VERSION" \
    --argjson imageCount "$IMAGE_COUNT" \
    --arg updatedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{patch: $patch, patchID: $patchID, constantsVersion: $constantsVersion,
      updatedAt: $updatedAt, formatVersion: $formatVersion, imageCount: $imageCount,
      files: ["heroes.json", "items.json", "game_mode.json", "lobby_type.json", "patch.json"]}' \
    > "$STAGE/manifest.json"

# --- Swap in ----------------------------------------------------------------

mkdir -p "$OUT"
for own in "${OWN_FILES[@]}"; do
    if [ -f "$OUT/$own" ]; then cp "$OUT/$own" "$STAGE/$own"; fi
done
# Sync rather than delete-and-move: unchanged files stay untouched and files
# no longer in the data are removed. (Deleting and recreating the whole folder
# makes iCloud Drive, which syncs ~/Documents, leave "name 2.png" copies.)
rsync -a --checksum --delete "$STAGE/" "$OUT/"

echo "Game data updated to patch $LATEST_PATCH (dotaconstants $CONSTANTS_VERSION):"
echo "  $(jq length "$OUT/heroes.json") heroes, $(jq length "$OUT/items.json") items, $IMAGE_COUNT images, $(du -sh "$OUT" | cut -f1) in total"
if [ -s "$TMP/missing.txt" ]; then
    echo "  $(wc -l < "$TMP/missing.txt" | tr -d ' ') images could not be downloaded (the app shows a placeholder):"
    sed 's/^/    /' "$TMP/missing.txt"
fi
