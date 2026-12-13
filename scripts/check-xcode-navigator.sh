#!/bin/bash
# Checks that every top-level repo file and folder shows in Xcode's Project
# Navigator, i.e. is referenced in Highground.xcodeproj/project.xcproj.
#
# Folders inside a synchronized folder (Highground/, docs/, tasks/ ...) appear
# in Xcode by themselves, so only new TOP-LEVEL entries need a step:
#   new folder: xcodeproj group add <name> --filesystem-path <name>
#               (synchronized, no target, so it is never built into the app)
#   new file:   xcodeproj group add-file <name> --group /
# (xcodeproj lives in /Applications/Xcode.app/Contents/Developer/usr/bin.)
#
# Usage: scripts/check-xcode-navigator.sh
# Exits 1 and lists the missing entries if any top-level item is not referenced.

set -euo pipefail

cd "$(dirname "$0")/.."
project="Highground.xcodeproj/project.xcproj"

# Hidden entries (.git, .gitignore, .build ...) are skipped by the glob, as in
# Finder. These are build output or the project itself.
ignored=("Highground.xcodeproj" "DerivedData" "build")

missing=()
for entry in *; do
  for skip in "${ignored[@]}"; do
    [[ "$entry" == "$skip" ]] && continue 2
  done
  # Referenced as a folder, file or local package: "path": "<entry>"
  if ! grep -qF "\"path\": \"$entry\"" "$project"; then
    missing+=("$entry")
  fi
done

if (( ${#missing[@]} )); then
  echo "Not shown in Xcode (missing from $project):"
  printf '  %s\n' "${missing[@]}"
  echo "Add folders with 'xcodeproj group add <name> --filesystem-path <name>'"
  echo "and files with 'xcodeproj group add-file <name> --group /'."
  exit 1
fi

echo "All top-level entries are in the Xcode navigator."
