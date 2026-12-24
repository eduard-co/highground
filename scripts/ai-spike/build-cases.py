#!/usr/bin/env python3
"""Week 1 AI spike: builds cases.json from the bundled tracker history.

facts    = what the app can compute from one parsed match, plus medians of
           Eduard's other games on the hero in the same mode.
findings = what a rules engine could conclude. Hand-written here; the stats
           engine that would produce them does not exist yet.
reference = the existing written review's advice. Never sent to the model.
"""
import json, os, statistics
HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "../../Highground/DebugData/TrackerHistory")
load = lambda f: json.load(open(os.path.join(DATA, f)))
matches = load("tracker-tracked-matches.json")
rows = {r[1]: r for t in ("turbo", "ranked")
        for r in load(f"tracker-sheet-{t}-review-notes.json")["rows"] if len(r) > 8}

EXTRA = {
 9035681840: (["Deaths: 3:48 Ogre Magi, 5:39 Lifestealer, 10:22 Enchantress, 12:32 Ogre Magi, 13:54 Enchantress, 15:04 Enchantress, 16:52 Sniper, 21:02 Viper, 25:10 Ogre Magi, 26:40 Sniper",
   "Team kills 25, enemy kills 44", "Kill participation 60%"],
  ["PROBLEM: Died 10 times; usual for this player on this hero is 8. Five of the deaths came between 10:00 and 17:00.",
   "PROBLEM: Never bought Black King Bar. Every item after 12:14 was a damage item.",
   "GOOD: Farm was normal for this player, so farm was not the problem."]),
 9036988369: (["Deaths: 1:11, 3:15, 5:25, 7:22, 9:24, 17:10, 22:26 all to Axe; two more to Silencer; 10 in total, 6 before 10:00",
   "Last hits at 10:00: 32 (enemy Axe had 44)", "Kill participation 17%"],
  ["PROBLEM: Axe killed the player 7 times, 5 of them in lane before 10:00. The player kept returning to the same losing lane.",
   "PROBLEM: Kill participation was only 17%.", "PROBLEM: Power Treads were late at 6:49."]),
 9033934486: (["Deaths: 8:54, 11:22, 16:14, all to Shadow Fiend", "Last hits at 10:00: 50; lane efficiency 152%",
   "Kill participation 46%", "Wards placed: 0"],
  ["GOOD: Excellent game: gold per minute and building damage far above this player's usual, and only 3 deaths.",
   "GOOD: Mjollnir at 10:39 and Black King Bar at 15:34 were early.", "PROBLEM: All 3 deaths were to Shadow Fiend."]),
 9035282149: (["Deaths to Ogre Magi: 9:25, 11:10, 13:00, 17:12, 23:33, 25:17; 7 deaths in total",
   "Enemy Ogre Magi finished with 27 kills and 46,561 net worth", "Wards placed: 7 Observer, 8 Sentry", "Kill participation 45%"],
  ["PROBLEM: Ogre Magi killed the player 6 of 7 times.",
   "PROBLEM: Ghost Scepter was the wrong item: it increases magic damage taken, and Ogre Magi deals mainly magic damage.",
   "GOOD: Warding was good."]),
 9121449580: (["Lane: with Slark against Sniper and Dazzle, lost by 1,238 net worth at 10:00",
   "Deaths: 10:33 Sniper; 14:32, 17:13, 18:36, 24:06, 27:26 Broodmother; 20:47, 29:17 Phantom Assassin; 23:01 Spirit Breaker; 25:39 Dazzle",
   "Enemy Broodmother finished 29/5/5", "Dead for 6:10, 20% of the game",
   "Observer Wards placed: 3, the last at 9:33; all were removed within 90 seconds",
   "Team kills 28, enemy kills 48", "Kill participation 43%"],
  ["PROBLEM: All 10 deaths came after 10:00, 5 of them to Broodmother.",
   "PROBLEM: Stopped placing Observer Wards after 9:33.",
   "PROBLEM: First defensive item was Force Staff at 20:35, after 4 deaths; Glimmer Cape came at 27:33."]),
}
FIELDS = [("goldPerMinute", "Gold per minute"), ("deaths", "Deaths"), ("assists", "Assists"),
          ("lastHits", "Last hits"), ("heroDamage", "Hero damage"), ("buildingDamage", "Building damage")]
cases = []
for mid, (extra, findings) in EXTRA.items():
    m = next(x for x in matches if x["matchID"] == mid)
    own = [x for x in matches if x["hero"] == m["hero"] and x["tracker"] == m["tracker"] and x["matchID"] != mid]
    role = f", position {m['position']} support" if m["position"] == 5 else ""
    facts = [f"Hero: {m['hero']}{role}", f"Mode: {m['tracker'].title()}",
             f"Result: {'Win' if m['won'] else 'Loss'} in {m['duration']//60}:{m['duration']%60:02}",
             f"Kills/deaths/assists: {m['kills']}/{m['deaths']}/{m['assists']}"]
    for key, name in FIELDS:
        usual = [x[key] for x in own if x[key] is not None]
        if m[key] is not None and usual:
            facts.append(f"{name}: {m[key]:,} (this player's median on this hero: {statistics.median(usual):,.0f}, {len(usual)} games)")
    facts += extra + ["Items bought: " + rows[str(mid)][7]]
    cases.append(dict(id=str(mid), title=f"{m['hero']} {m['tracker']} {'win' if m['won'] else 'loss'}",
                      facts=facts, findings=findings, reference=rows[str(mid)][8]))
json.dump(cases, open(os.path.join(HERE, "cases.json"), "w"), ensure_ascii=False, indent=1)
print(len(cases), "cases")
