#!/bin/bash
# Adds (or refreshes) the current Dota 2 patch in the game database bundled in
# HighgroundCore, from OpenDota: heroes, items, abilities, talents, Aghanim's
# upgrades, patch notes and every hero and item image.
# Plain-language guide: docs/UPDATING-GAME-DATA.md
#
# The database is one folder per patch, letter patches included:
#   patches.json              which patches are bundled
#   patches/<version>/        that patch's data, e.g. patches/7.42a/
#   game_mode, lobby_type, patch, gameModeNames (.json), images/   shared
#
# A run only ever writes the current patch's folder and the shared files.
# Folders of other patches are never changed or removed. Running it again for
# the same patch refreshes that patch's folder. Everything is downloaded and
# checked in a staging folder first, so a failed run changes nothing.
#
# Images are shared by all patches:
#   - an image stays as long as any bundled patch mentions it;
#   - if a picture changed, the new one replaces it for every patch and the
#     run lists it by name (the old one is in git);
#   - if a download fails, the copy already bundled is kept.
#
# Usage: scripts/update-game-data.sh
# Needs: curl, jq, sips, rsync (all ship with macOS).

set -euo pipefail
export LC_ALL=C   # same sort order for sort and comm

# Bump when the trimming or file layout changes; recorded in each manifest.json.
FORMAT_VERSION=3

API="https://api.opendota.com/api/constants"
CDN="https://cdn.cloudflare.steamstatic.com"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/HighgroundCore/Sources/HighgroundCore/Resources/GameData"
TMP="$(mktemp -d)"
RAW="$TMP/raw"
SHARED="$TMP/shared"   # files that go in GameData/ itself
STAGE="$TMP/patch"     # files that go in GameData/patches/<version>/
IMAGES="$TMP/images"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$RAW" "$SHARED" "$STAGE" "$IMAGES"

fail() { echo "error: $*. Nothing was changed." >&2; exit 1; }

# --- Download ---------------------------------------------------------------

echo "Downloading data…"
for resource in heroes items abilities hero_abilities aghs_desc ability_ids patchnotes \
                game_mode lobby_type patch; do
    curl --fail --silent --show-error --retry 3 "$API/$resource" -o "$RAW/$resource.json" \
        || fail "could not download $resource"
done

# Catch an empty or cut-off answer before it can replace good data.
at_least() {
    local count
    count="$(jq length "$RAW/$1.json")" || fail "$1 is not valid JSON"
    [ "$count" -ge "$2" ] || fail "$1 has only $count entries, expected at least $2"
}
at_least heroes 120; at_least items 400; at_least abilities 2000
at_least hero_abilities 120; at_least aghs_desc 120; at_least ability_ids 2000
at_least patchnotes 1; at_least patch 1; at_least game_mode 1; at_least lobby_type 1

# --- Which patch is this? ---------------------------------------------------

# "7_42a" and "7.42a" → [7, 42, "a"], which jq sorts correctly: 7.9 < 7.10 and
# 7.42 < 7.42a. OpenDota's patch list has no letter patches, but the patch
# notes do, so the newest patch-notes key names the version.
JQ_VERSION='def version: capture("^(?<major>[0-9]+)[._](?<minor>[0-9]+)(?<letter>[a-z]*)$")
    | [(.major | tonumber), (.minor | tonumber), .letter];
  def is_version: test("^[0-9]+[._][0-9]+[a-z]*$");'

VERSION="$(jq -r "$JQ_VERSION"' [keys[] | select(is_version)] | max_by(version) // "" | sub("_"; ".")' "$RAW/patchnotes.json")"
[ -n "$VERSION" ] || fail "no patch version found in the patch notes"
MAIN_PATCH="$(sed 's/[a-z]*$//' <<< "$VERSION")"
PATCH_ID="$(jq -r 'max_by(.id).id' "$RAW/patch.json")"
LISTED_PATCH="$(jq -r 'max_by(.id).name' "$RAW/patch.json")"
RELEASED_AT="$(jq -r 'max_by(.id).date' "$RAW/patch.json")"
[ "$MAIN_PATCH" = "$LISTED_PATCH" ] || fail "the newest patch notes are for $VERSION but \
OpenDota's patch list ends at $LISTED_PATCH; OpenDota is probably still updating, try again in a day or two"

if [ -f "$OUT/patches.json" ]; then cp "$OUT/patches.json" "$TMP/old-patches.json"; else echo '[]' > "$TMP/old-patches.json"; fi
while read -r folder; do
    [ -f "$OUT/patches/$folder/manifest.json" ] || fail "patches.json lists $folder but patches/$folder is missing"
done < <(jq -r '.[].folder' "$TMP/old-patches.json")
NEWEST_BUNDLED="$(jq -r "$JQ_VERSION"' max_by(.version | version).version // ""' "$TMP/old-patches.json")"
if [ -n "$NEWEST_BUNDLED" ]; then
    jq -n -e --arg new "$VERSION" --arg old "$NEWEST_BUNDLED" "$JQ_VERSION"' ($new | version) >= ($old | version)' > /dev/null \
        || fail "OpenDota serves $VERSION but $NEWEST_BUNDLED is already bundled"
fi
echo "Current patch: $VERSION (OpenDota patch id $PATCH_ID)"

# --- Trim -------------------------------------------------------------------
# Every file keeps OpenDota's shape minus what's dropped, so the decoder reads
# full and trimmed files alike. A missing value (null, false, "", "undefined",
# an empty list) is left out, never filled in. Lore is dropped everywhere.

trim() { jq -S --indent 1 "$JQ_TRIM $1" "$RAW/$2.json" > "$STAGE/$2.json"; }
JQ_TRIM='def present: with_entries(select(.value | . != null and . != false and . != "" and . != "undefined" and . != []));
  # Strips the "?t=…" / trailing "?" cache-busters from image paths.
  def clean: if . then sub("\\?.*$"; "") else . end;'

trim 'map_values(.img |= clean | .icon |= clean)' heroes
trim 'map_values({id, dname, desc, cost, qual, img: (.img | clean), components, abilities, attrib,
                  notes, cd, mc, hc, charges} | present)' items
trim 'map_values({dname, desc, behavior, dmg_type, bkbpierce, dispellable, cd, mc, dmg, attrib, is_innate} | present)' abilities
# Facets are left out: the game no longer has them (all marked deprecated).
trim 'map_values({abilities, talents})' hero_abilities
trim '.' aghs_desc
trim '.' ability_ids
# This patch's notes only: the main patch and its letters so far.
jq -S --indent 1 --arg main "${MAIN_PATCH/./_}" \
    'with_entries(select(.key | test("^" + $main + "[a-z]*$")))' "$RAW/patchnotes.json" > "$STAGE/patchnotes.json"

jq -S '.' "$RAW/game_mode.json" > "$SHARED/game_mode.json"
jq -S '.' "$RAW/lobby_type.json" > "$SHARED/lobby_type.json"
jq '[.[] | {id, name, date}]' "$RAW/patch.json" > "$SHARED/patch.json"

# --- Images -----------------------------------------------------------------
# Stored under images/ with the CDN path after /apps/dota2/images/dota_react/,
# e.g. images/items/black_king_bar.png. Hero portraits are opaque and large,
# so they're converted to JPEG; icons keep PNG (transparency).

IMAGE_PREFIX="/apps/dota2/images/dota_react/"

# The CDN paths of every image a patch folder's data mentions.
image_paths() {
    jq -r '.[] | .img // empty, .icon // empty' "$1/items.json" "$1/heroes.json" | { grep "^$IMAGE_PREFIX" || true; } | sort -u
}
# The files under images/ those paths are stored as (portraits are JPEG).
image_files() {
    image_paths "$1" | sed -e "s|^$IMAGE_PREFIX||" -e 's|^\(heroes/[^/]*\)\.png$|\1.jpg|'
}

image_paths "$STAGE" > "$TMP/images.txt"
echo "Downloading $(wc -l < "$TMP/images.txt" | tr -d ' ') images…"
export CDN IMAGE_PREFIX IMAGES
# Prints the path of each image that failed to download.
xargs -P 8 -I{} sh -c '
    rel="${1#$IMAGE_PREFIX}"
    dest="$IMAGES/$rel"
    mkdir -p "$(dirname "$dest")"
    # Check the file too: curl can exit 0 on a 404 without writing anything.
    if curl --fail --silent --retry 3 "$CDN$1" -o "$dest" && [ -s "$dest" ]; then :; else rm -f "$dest"; echo "$1"; fi
' _ {} < "$TMP/images.txt" > "$TMP/missing.txt"

# Hero portraits (images/heroes/*.png, not icons/) → JPEG.
find "$IMAGES/heroes" -maxdepth 1 -name '*.png' | while read -r png; do
    sips -s format jpeg -s formatOptions 80 "$png" --out "${png%.png}.jpg" > /dev/null
    rm "$png"
done
# Re-encode the remaining PNGs: some CDN icons carry ~2 MB of embedded
# metadata for an 88×64 image; re-saving drops it.
find "$IMAGES" -name '*.png' -size +100k | while read -r png; do
    sips -s format png "$png" --out "$png" > /dev/null
done

# Pictures that differ from the bundled ones, to report below.
(cd "$IMAGES" && find . -type f | sed 's|^\./||' | sort) > "$TMP/downloaded.txt"
while read -r file; do
    if [ -f "$OUT/images/$file" ] && ! cmp -s "$IMAGES/$file" "$OUT/images/$file"; then echo "$file"; fi
done < "$TMP/downloaded.txt" > "$TMP/changed-images.txt"

# --- Manifest ---------------------------------------------------------------

# The npm version of dotaconstants is the best "which data is this" signal.
CONSTANTS_VERSION="$(curl --fail --silent https://registry.npmjs.org/dotaconstants/latest | jq -r '.version' || echo unknown)"
IMAGE_COUNT="$(image_files "$STAGE" | while read -r file; do
    if [ -f "$IMAGES/$file" ] || [ -f "$OUT/images/$file" ]; then echo "$file"; fi
done | wc -l | tr -d ' ')"

jq -n -S \
    --arg version "$VERSION" \
    --arg patch "$MAIN_PATCH" \
    --argjson patchID "$PATCH_ID" \
    --arg constantsVersion "$CONSTANTS_VERSION" \
    --argjson formatVersion "$FORMAT_VERSION" \
    --argjson imageCount "$IMAGE_COUNT" \
    --arg updatedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{version: $version, patch: $patch, patchID: $patchID, constantsVersion: $constantsVersion,
      updatedAt: $updatedAt, formatVersion: $formatVersion, imageCount: $imageCount,
      files: ["heroes.json", "items.json", "abilities.json", "hero_abilities.json",
              "aghs_desc.json", "ability_ids.json", "patchnotes.json"]}' \
    > "$STAGE/manifest.json"

# mainPatchReleasedAt is the main patch's date (7.42 for 7.42a): OpenDota
# doesn't give dates for letter patches.
jq -S --arg version "$VERSION" --argjson patchID "$PATCH_ID" --arg releasedAt "$RELEASED_AT" "$JQ_VERSION"'
    map(select(.version != $version))
    + [{folder: $version, version: $version, patchID: $patchID, mainPatchReleasedAt: $releasedAt}]
    | sort_by(.version | version)' "$TMP/old-patches.json" > "$SHARED/patches.json"

# --- Swap in ----------------------------------------------------------------
# Sync rather than delete-and-move: unchanged files stay untouched. (Deleting
# and recreating folders makes iCloud Drive, which syncs ~/Documents, leave
# "name 2.png" copies.) Only this patch's folder is synced with --delete.
# patches.json goes last, so a patch is never listed before its files exist.

mkdir -p "$OUT/images" "$OUT/patches/$VERSION"
rsync -a --checksum "$IMAGES/" "$OUT/images/"
rsync -a --checksum --delete "$STAGE/" "$OUT/patches/$VERSION/"
rsync -a --checksum --exclude patches.json "$SHARED/" "$OUT/"
rsync -a --checksum "$SHARED/patches.json" "$OUT/patches.json"

# Remove images no bundled patch mentions any more.
jq -r '.[].folder' "$OUT/patches.json" | while read -r folder; do image_files "$OUT/patches/$folder"; done | sort -u > "$TMP/needed.txt"
(cd "$OUT/images" && find . -type f ! -name .DS_Store | sed 's|^\./||' | sort) | comm -23 - "$TMP/needed.txt" > "$TMP/unused.txt"
while read -r file; do rm "$OUT/images/$file"; done < "$TMP/unused.txt"

# --- Summary ----------------------------------------------------------------

NEW="$OUT/patches/$VERSION"
list() { sed 's/^/    /'; }
count() { wc -l < "$1" | tr -d ' '; }

echo
echo "Patch $VERSION is bundled (dotaconstants $CONSTANTS_VERSION):"
echo "  $(jq length "$NEW/heroes.json") heroes, $(jq length "$NEW/items.json") items, $(jq length "$NEW/abilities.json") abilities (talents included), $IMAGE_COUNT images"
echo "  $(du -sh "$NEW" | cut -f1 | tr -d ' ') for this patch, $(du -sh "$OUT" | cut -f1 | tr -d ' ') for all game data"
echo "  Bundled patches: $(jq -r 'map(.version) | join(", ")' "$OUT/patches.json")"
if [ -s "$TMP/missing.txt" ]; then
    echo "  $(count "$TMP/missing.txt") images could not be downloaded (an older copy is kept, else the app shows a placeholder):"
    list < "$TMP/missing.txt"
fi
if [ -s "$TMP/changed-images.txt" ]; then
    echo "  $(count "$TMP/changed-images.txt") pictures changed; every bundled patch now shows the new one:"
    list < "$TMP/changed-images.txt"
fi
if [ -s "$TMP/unused.txt" ]; then
    echo "  $(count "$TMP/unused.txt") images removed, no bundled patch uses them"
fi

PREVIOUS="$(jq -r --arg version "$VERSION" "$JQ_VERSION"'
    map(select(.version != $version)) | max_by(.version | version).folder // ""' "$OUT/patches.json")"
echo
if [ -z "$PREVIOUS" ]; then
    echo "This is the only bundled patch, so there is no older one to compare with."
    exit 0
fi

echo "Changes from $PREVIOUS to $VERSION:"
# compare <file> <jq expression with $old and $new, printing lines>
compare() {
    jq -n -r --slurpfile o "$OUT/patches/$PREVIOUS/$1" --slurpfile n "$NEW/$1" \
        '$o[0] as $old | $n[0] as $new
         | def names($from; $without; name): [$from | to_entries[] | select($without[.key] == null) | .value + {key} | name];
           def section(title): if length > 0 then "  \(title) (\(length)):", (sort[] | "    " + .) else empty end;
           def changed(value): [$new | to_entries[] | select($old[.key] != null) | select((.value | value) != ($old[.key] | value))] | length;
         '"$2"
}
compare heroes.json '
    (names($new; $old; .localized_name) | section("New heroes")),
    (names($old; $new; .localized_name) | section("Removed heroes"))'
compare items.json '
    (names($new; $old; .dname // .key) | section("New items")),
    (names($old; $new; .dname // .key) | section("Removed items")),
    ([$new | to_entries[] | select($old[.key] != null and $old[.key].cost != .value.cost)
      | "\(.value.dname // .key): \($old[.key].cost // "no cost") → \(.value.cost // "no cost")"] | section("Item cost changes")),
    "  Item descriptions changed: \(changed([.desc, .notes, .abilities]))"'
compare abilities.json '
    (names($new; $old; "\(.dname // "no name") (\(.key))") | section("New abilities and talents")),
    (names($old; $new; "\(.dname // "no name") (\(.key))") | section("Removed abilities and talents")),
    "  Ability descriptions changed: \(changed(.desc))"'
jq -n -r --slurpfile o "$OUT/patches/$PREVIOUS/aghs_desc.json" --slurpfile n "$NEW/aghs_desc.json" '
    ($o[0] | INDEX(.hero_id)) as $old | [$n[0][] | . as $hero | $old["\(.hero_id)"] // empty
     | select([.scepter_desc, .shard_desc] != [$hero.scepter_desc, $hero.shard_desc])] | length
    | "  Heroes whose Scepter or Shard text changed: \(.)"'
