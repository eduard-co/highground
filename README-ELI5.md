# Highground, explained simply

The plain-language version of this project. For the full details, see
[README.md](README.md), [PLAN.md](PLAN.md) and the [docs](docs) folder.
Last updated 24 December 2026.

## What is it?

Highground is an app for iPhone, iPad and Mac that looks at the Dota 2
games you've played and helps you get better.

Sites like Dotabuff already show you lots of numbers. Highground's idea is
different: it's meant to be a **coach**. Instead of only saying "your GPM was
480", it should say "you farm slower than most players on this hero; here are
three things to fix".

It's a personal tool first (built for one player, account `47868590`).
Whether it becomes a real App Store product is decided later.

## How does it work?

Think of it as four pieces:

1. **Getting your games.** Dota doesn't hand out match data directly, but a
   free website called **OpenDota** collects it. The app asks OpenDota for
   your recent matches and the full details of any match you tap. (Your Dota
   profile needs "Expose Public Match Data" turned on.)

2. **Knowing the game.** To show "Black King Bar" instead of "item 116", the
   app needs a dictionary of every hero, item and ability, with pictures of
   the heroes and items. That dictionary (the **game data**) is packed inside
   the app, so it works with no internet. It has one chapter per patch,
   starting with 7.42a. When Valve releases a new patch, we run one script
   that adds a new chapter, then build a new version of the app
   ([how](docs/UPDATING-GAME-DATA.md)).

3. **Doing the maths.** Plain code (not AI) works out the numbers: how your
   farm, deaths, items and so on compare with what's normal for that hero.
   Ranked and Turbo games are kept apart, because Turbo numbers are much
   higher.

4. **Explaining it (the AI coach).** Apple's built-in AI (Apple
   Intelligence) turns those numbers into advice in plain words: what went
   well, what went wrong and three things to try. The AI never does the
   maths itself; it only explains numbers the code already worked out. On
   devices without Apple Intelligence, the AI parts are simply hidden and
   everything else still works.

## What's in the app?

Five sections:

- **Matches:** your last 20 games, each with hero, mode, length and K/D/A.
  Tap one to see the whole scoreboard: who won, the score, both teams, every
  player's hero, kills/deaths/assists, gold, experience, last hits and
  items. Your own row is highlighted in gold. Each match also says whether
  OpenDota has "parsed" it (watched the full replay, which unlocks extra
  details like timelines and builds); if not, a Parse button asks it to.
- **Heroes:** every hero as a grid of pictures, grouped by strength (red),
  agility (green), intelligence (blue) and universal (purple). Those colours
  are used for heroes everywhere in the app. You can search, show only melee
  or ranged heroes, and tap a hero to see its roles and base stats.
- **Trends, Coach, Settings:** placeholders for now.

In the Dev build only, your two Google Sheets trackers come built in, all of
them: every tab of both sheets, all 825 games from the Match Log tabs (so
the match list is full of your games since October 2025), your ratings,
written reviews, MMR and conduct history. It all comes from the sheets
alone, loaded on first launch with nothing to tap and nothing to download.
The real build doesn't contain any of it.

On iPhone the sections are a tab bar at the bottom; on iPad and Mac they're
a sidebar.

## How is it built? (the short version)

- It's written in **Swift** with Apple's **SwiftUI**, as one app that runs
  on iPhone, iPad and Mac (a real Mac app, not a stretched iPad one).
- The "brain" (talking to OpenDota, the game data, the maths) lives in a
  separate box called **HighgroundCore** that doesn't depend on anything
  Apple-only. That's on purpose: an **Android** version is planned much
  later, and that box is the part that gets translated.
- The AI sits behind one simple "coach" plug, so Apple's AI could be swapped
  for another one (like Claude) if Apple's advice isn't good enough.
- There are two builds: a **Dev** build (shows your account automatically,
  for testing) and the **real** build (for TestFlight and the App Store).
  They can sit side by side on the same phone.

## The plan, step by step

| Step | What | Status |
|---|---|---|
| 1. AI test | Check that Apple's AI gives useful Dota advice, compared with Claude | Not started |
| 2. Data | Get your matches, the game data and the match screens working | **In progress**: match list, match scoreboard, heroes, offline game data and saving matches on the device done; iCloud sync, refresh rules and asking OpenDota to analyse new games still to do |
| 3. Stats engine | The real value: compare your games with what's normal, per hero and role, over time | Not started |
| 4. AI coach | A short summary after each game and a weekly review | Not started |
| 5. Polish | Notifications, a home screen widget, TestFlight | Not started |
| Decision | Keep it personal, or turn it into a product? | Later |
| Android | A separate app built from the same core | Much later |

## Decisions already made

- **Which games count:** only All Pick, Ranked and Turbo. Other modes are
  ignored.
- **Refreshing:** the match list refreshes by itself when you open the app.
  The app never asks OpenDota to analyse ("parse") a game on its own; only
  the Parse button does.
- **Other people's games** aren't kept forever; they can be cleared out.
  Yours are kept forever.
- **Ratings:** your own rating always wins. A calculated rating only shows
  when all the numbers it needs are there; the app never fills in guesses.
- **Comparing your games:** against both OpenDota's averages for your rank
  and your own past games.
- **Your tracker sheets:** your ratings, written reviews, MMR and conduct are
  imported; the text the sheets wrote automatically is not (the app writes
  its own).
- **Old matches show their own patch:** a game from an older patch shows
  heroes, items and abilities as they were in that patch, not today's
  ([design](docs/match-database-design.md)). This works from 7.42a on; games
  from before that use 7.42a's data, the oldest the app has.
- **Platforms:** iPhone, iPad and Mac, using one shared app.
- **No Apple Intelligence on a device?** Hide the AI features, keep the rest.
- **Game data:** packed into the app (data and pictures), one chapter per
  patch, updated by hand with one script. We started with the latest patch
  and add each new one; older patches aren't filled in.
- **Match history:** every match is saved the first time it's downloaded,
  so OpenDota isn't asked again, and kept forever from the day the app is
  installed. Saved matches open with no internet, and the match list keeps
  growing past OpenDota's last 20 (it shows 20 at a time, with a Load More
  button). Your own ratings, notes, MMR and conduct
  records have a place too (no screens to enter them yet). **Built, but only
  on the device for now:** syncing it through your own iCloud, so iPhone,
  iPad and Mac share one history, is ready to switch on once the iCloud
  setup in your Apple Developer account is done ([plan](docs/caching-plan.md)).

## Still open

- **Saving matches** ([plan](docs/caching-plan.md)): still open is whether
  to cap how much is stored, and whether each new game's full details are
  downloaded before you open it.
- **Typing in MMR and conduct:** maybe small forms later; for now they only
  come from the tracker import.
- **Valve's rules on using their art** (hero and item pictures) must be
  checked before the app goes public. The name can't include "Dota" or other
  Valve names, and the app will say it isn't affiliated with Valve.
