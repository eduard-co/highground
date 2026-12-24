# Updating the game data for a new patch

The app carries its own Dota 2 database: every hero, item, ability, talent,
Aghanim's upgrade, patch note and picture. It has one folder per patch, and it
grows by one folder each time you follow these steps. The app never downloads
game data by itself, so a new patch only reaches it through a new build.

The database starts at **7.42a**. Older patches aren't in it.

## When

A day or two after Valve releases a patch, including letter patches like
7.42b. OpenDota, where the data comes from, needs a little time to catch up.

## Steps

**1. Run the script** (about a minute, needs internet):

```bash
scripts/update-game-data.sh
```

It works out which patch is current and adds a folder for it. Folders of
older patches are never touched. If anything goes wrong while downloading, it
says so and changes nothing. Running it twice for the same patch is fine: it
just refreshes that patch's folder.

**2. Read the summary it prints.** It lists new and removed heroes, items and
abilities, item cost changes, how many descriptions changed, and any pictures
it couldn't get. Check that it looks like the patch you read about. For
example, a hero showing up as "removed" probably means OpenDota isn't ready.

**3. Review the coaching instructions.** Compare them
([coach-spec.md](coach-spec.md)) with Valve's patch notes. Does any advice no
longer hold, such as an item that now does something else? The notes are also
in the new folder, as `patchnotes.json`.

**4. Run the tests:**

```bash
swift test --package-path HighgroundCore
```

They read every bundled patch and check that every hero has their abilities
and talents. A failure usually means OpenDota changed the shape of its files;
ask Claude to look at it.

**5. Commit, then build the app** as usual.

## If the script stops

- **"OpenDota is probably still updating"**: the patch notes and the patch
  list disagree about the newest patch. Try again in a day or two.
- **"could not download"**: OpenDota or your connection is down. Try later.
  (The same files are in the `dotaconstants` npm package, in `build/`, if it
  ever stays down.)
- **"is already bundled"**: OpenDota is serving an older patch than the newest
  one you have. Try later.

## Good to know

- **Old matches use their own patch.** A match from a bundled patch shows that
  patch's data. If its patch isn't bundled, the app uses the nearest older
  one; if the match is older than the whole database, the oldest one.
- **Letter patches:** OpenDota only says a match was played on "7.42", not
  "7.42a". So such a match uses the newest 7.42 letter in the database.
- **Pictures are shared by all patches.** One is kept as long as any patch
  uses it. If Valve redraws a picture, the new one is shown for old patches
  too, and the script lists which ones changed.
- **Size:** each patch adds roughly 2.5 MB of text, plus a few new pictures.
- **Where:** `HighgroundCore/Sources/HighgroundCore/Resources/GameData`.
  `gameModeNames.json` there is ours, edited by hand; the script leaves it alone.
