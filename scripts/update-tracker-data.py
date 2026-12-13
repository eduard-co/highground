#!/usr/bin/env python3
"""Rebuild the Debug-only tracker history bundle (task 003) from Eduard's two
Google Sheets trackers. Eduard never exports anything: Claude reads the sheets
read-only through the Google Sheets connector and passes the responses here.

Usage:
    scripts/update-tracker-data.py --turbo <dump.json> --ranked <dump.json> [--account 47868590]
    scripts/update-tracker-data.py            # rebuild from the raw tab files already bundled

A dump is the connector's (or the Sheets API's) spreadsheets.get response for
one tracker with includeGridData=true and
fields=["sheets.properties.title", "sheets.data.rowData.values.formattedValue"],
i.e. every tab's displayed values. Sheets: "Dota 2 Turbo Tracker"
(1e2nL0CbgBmwnem5zVN7AhyNe1n7Ob7jJLBXe13LEawo) and "Dota 2 Ranked Tracker"
(1SRUgEFYAvW2NqPummMHlh8o9-rQGl35RZxYE2988KrI). Never edit them.

Writes to Highground/DebugData/TrackerHistory/ (Debug builds only):

  tracker-sheet-<tracker>-<tab>.json   every tab of both trackers, all cells as
                                       displayed: the full tracker data
  tracker-tracked-matches.json         every Match Log row, typed: the games the app lists
                                       (id, date, hero, result, side, KDA, economy, damage...)
  tracker-reviews.json                 personal ratings and hand-written review text
  tracker-mmr.json, tracker-conduct.json, tracker-seasons.json
  tracker-manifest.json                generatedAt; the app re-seeds when it changes

Everything comes from the sheets alone: nothing here, or in the app's Debug
seeding, contacts OpenDota or downloads anything.

Keep rules for reviews (docs/match-database-design.md §7 and §9): a rating only
when personal (the Data column doesn't say "scoring rule"); no generated text
("Won/Lost N–M" summaries, "Item review:" tips, the backfill placeholder, and
no text at all on rule-rated rows). The raw tab files keep everything.
"""

import argparse
import csv
import json
import os
import re
import sys
from datetime import datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Highground", "DebugData", "TrackerHistory")


GENERATED_SUMMARY = re.compile(r"^(Won|Lost) \d+\s*[–-]\s*\d+")
MEDALS = ["herald", "guardian", "crusader", "archon", "legend", "ancient", "divine", "immortal"]
ROMAN = {"i": 1, "ii": 2, "iii": 3, "iv": 4, "v": 5}


def table(rows, required):
    """Rows under the first header row that has every `required` column,
    up to the first empty row, as dicts keyed by lower-case header."""
    wanted = [r.lower() for r in required]
    for i, row in enumerate(rows):
        keys = [c.strip().lower() for c in row]
        if all(w in keys for w in wanted):
            body = []
            for r in rows[i + 1:]:
                if not any(c.strip() for c in r):
                    break
                body.append({k: (r[j].strip() if j < len(r) else "") for j, k in enumerate(keys) if k})
            return body
    return None


def sheet_date(text):
    for fmt in ("%d %b %Y", "%d/%m/%Y"):
        try:
            return datetime.strptime(text, fmt).date().isoformat()
        except ValueError:
            pass
    return None


def integer(text):
    digits = re.sub(r"[^0-9-]", "", text or "")
    return int(digits) if digits not in ("", "-") else None


def match_id(text):
    digits = re.sub(r"[^0-9]", "", text or "")
    return int(digits) if digits else None


def yes_no(text):
    return {"yes": True, "no": False}.get((text or "").lower())


def rank_tier(medal):
    parts = (medal or "").lower().split()
    if not parts or parts[0] not in MEDALS:
        return None
    tier = (MEDALS.index(parts[0]) + 1) * 10
    if parts[0] == "immortal":
        return tier
    if len(parts) < 2:
        return None
    star = ROMAN.get(parts[1]) or (int(parts[1]) if parts[1].isdigit() else None)
    return tier + star if star else None


def seconds(text):
    """"24:47" or "1:02:03" as seconds."""
    parts = [int(p) for p in re.findall(r"\d+", text or "")]
    if len(parts) not in (2, 3):
        return None
    total = 0
    for p in parts:
        total = total * 60 + p
    return total


def team_kills(text):
    """"39–47" (own–enemy) as (39, 47)."""
    parts = re.findall(r"\d+", text or "")
    return (int(parts[0]), int(parts[1])) if len(parts) == 2 else (None, None)


def confidence(evidence):
    e = (evidence or "").lower()
    if "i think" in e or "approx" in e or "≈" in e:
        return "approximate"
    if "exact" in e:
        return "exact"
    return "reported"


def slug(title):
    return re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")


def grids_from_dump(path):
    """{tab title: [[cell, ...], ...]} from a spreadsheets.get dump."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    data = data.get("content", data)
    tabs = {}
    for sheet in data["sheets"]:
        rows = []
        for grid in sheet.get("data", []):
            for row in grid.get("rowData", []):
                rows.append([c.get("formattedValue", "") for c in row.get("values", [])])
        while rows and not any(rows[-1]):
            rows.pop()
        tabs[sheet["properties"]["title"]] = rows
    return tabs


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--turbo")
    parser.add_argument("--ranked")
    parser.add_argument("--account", type=int, default=47868590)
    args = parser.parse_args()
    os.makedirs(OUT, exist_ok=True)

    def dump(filename, data, indent=1):
        with open(os.path.join(OUT, filename), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=indent)
            f.write("\n")

    # 1. Raw tabs: written from the dumps, or read back from the bundle.
    sheets = {}
    for tracker in ("turbo", "ranked"):
        source = getattr(args, tracker)
        if source:
            for old in os.listdir(OUT):
                if old.startswith(f"tracker-sheet-{tracker}-"):
                    os.remove(os.path.join(OUT, old))
            tabs = grids_from_dump(source)
            for title, rows in tabs.items():
                dump(f"tracker-sheet-{tracker}-{slug(title)}.json", {"tab": title, "rows": rows}, indent=None)
        else:
            tabs = {}
            for name in sorted(os.listdir(OUT)):
                if name.startswith(f"tracker-sheet-{tracker}-"):
                    with open(os.path.join(OUT, name), encoding="utf-8") as f:
                        raw = json.load(f)
                    tabs[raw["tab"]] = raw["rows"]
        if not tabs:
            sys.exit(f"No {tracker} tracker data: pass --{tracker} <dump.json>")
        sheets[tracker] = tabs

    tracked, reviewed, reviews, checkpoints, conduct, seasons = [], [], [], [], [], []
    seen_ids, seen_log, seen_conduct = set(), set(), set()

    for tracker, tabs in sheets.items():
        for title, rows in tabs.items():
            name = f"{tracker}/{title}"
            if title.startswith("Old "):
                continue  # superseded layout (design §5); kept only as raw files

            if title == "Match Log":
                log = table(rows, ["Date", "Match", "Hero", "Result", "Length"]) or []
                for r in log:
                    mid = match_id(r.get("match"))
                    if not mid or mid in seen_log:
                        continue
                    seen_log.add(mid)
                    own, enemy = team_kills(r.get("team kills (own–enemy)"))
                    tracked.append({
                        "matchID": mid,
                        "tracker": tracker,
                        "date": sheet_date(r.get("date", "")),
                        "hero": r.get("hero") or None,
                        "won": {"win": True, "loss": False}.get(r.get("result", "").lower()),
                        "side": r.get("side", "").lower() or None,
                        "medalRankTier": rank_tier(r.get("rank")),
                        "position": integer(r.get("position")),
                        "duration": seconds(r.get("length")),
                        "kills": integer(r.get("kills")),
                        "deaths": integer(r.get("deaths")),
                        "assists": integer(r.get("assists")),
                        "lastHits": integer(r.get("last hits")),
                        "denies": integer(r.get("denies")),
                        "netWorth": integer(r.get("net worth")),
                        "goldPerMinute": integer(r.get("gpm")),
                        "xpPerMinute": integer(r.get("xpm")),
                        "heroDamage": integer(r.get("hero damage")),
                        "buildingDamage": integer(r.get("building damage")),
                        "healing": integer(r.get("healing")),
                        "teamKills": own,
                        "enemyKills": enemy,
                        "season": r.get("season") or None,
                    })
                print(f"{name}: {len(log)} matches")

            elif title == "Review Notes":
                notes = table(rows, ["Match", "Rating", "Next match"]) or []
                for r in notes:
                    mid = match_id(r.get("match"))
                    if not mid or mid in seen_ids:
                        continue
                    seen_ids.add(mid)
                    reviewed.append({
                        "matchID": mid,
                        "tracker": tracker,
                        "date": sheet_date(r.get("date", "")),
                        "hero": r.get("hero") or None,
                        "won": {"win": True, "loss": False}.get(r.get("result", "").lower()),
                        "season": r.get("season") or None,
                    })
                    rule_rated = "scoring rule" in r.get("data", "").lower()
                    rating = None
                    if not rule_rated and r.get("rating"):
                        try:
                            rating = min(max(float(r["rating"]), 0.0), 10.0)
                        except ValueError:
                            pass
                    # Rows rated by the scoring rule are the Turbo backfill: all of
                    # their text was generated by templates.
                    summary = None if rule_rated else (r.get("what happened") or None)
                    if summary and GENERATED_SUMMARY.match(summary):
                        summary = None
                    nxt = None if rule_rated else (r.get("next match") or None)
                    if nxt and (nxt.startswith("Backfilled without a written review") or nxt.startswith("Item review:")):
                        nxt = None
                    if rating is not None or summary or nxt:
                        reviews.append({"matchID": mid, "rating": rating, "whatHappened": summary, "nextMatch": nxt})
                print(f"{name}: {len(notes)} matches")

            elif title == "MMR":
                for r in table(rows, ["Checkpoint", "MMR"]) or []:
                    value = integer(r.get("mmr"))
                    if value is None:
                        continue
                    note = "\n".join(x for x in [r.get("notes"), f"Evidence: {r['evidence']}" if r.get("evidence") else None] if x)
                    checkpoints.append({
                        "date": sheet_date(r.get("date", "")),
                        "label": r.get("checkpoint") or None,
                        "mmr": value,
                        "medalRankTier": rank_tier(r.get("medal")),
                        "triggerMatchID": match_id(r.get("trigger match")),
                        "confidence": confidence(r.get("evidence")),
                        "note": note or None,
                        "isReference": False,
                    })
                for r in table(rows, ["Reference", "Value"]) or []:
                    value = integer(r.get("value"))
                    if value is not None:
                        checkpoints.append({
                            "date": None, "label": r.get("reference") or None, "mmr": value,
                            "medalRankTier": None, "triggerMatchID": None,
                            "confidence": "approximate", "note": None, "isReference": True,
                        })
                print(f"{name}: {len(checkpoints)} MMR rows")

            elif title == "Conduct Hub":
                # Both trackers hold the same account-wide table.
                for r in table(rows, ["Summary Date", "Behaviour Score"]) or []:
                    date = sheet_date(r.get("summary date", ""))
                    if not date:
                        continue
                    window_end = match_id(r.get("window end match id"))
                    if (date, window_end) in seen_conduct:
                        continue
                    seen_conduct.add((date, window_end))
                    periodic = yes_no(r.get("periodic"))
                    conduct.append({
                        "summaryDate": date,
                        "windowEndMatchID": window_end,
                        "isPeriodic": True if periodic is None else periodic,
                        "excessiveReports": yes_no(r.get("excessive reports")),
                        "excessiveAbandons": yes_no(r.get("excessive abandons")),
                        "matchCount": integer(r.get("match count")),
                        "positiveMatches": integer(r.get("positive matches")),
                        "reportedMatches": integer(r.get("reported matches")),
                        "abandonedMatches": integer(r.get("abandoned matches")),
                        "gameplayReports": integer(r.get("gameplay reports")),
                        "gameplayReportingParties": integer(r.get("reporting parties")),
                        "commsReports": integer(r.get("communication reports")),
                        "commsReportingParties": integer(r.get("communication reporting parties")),
                        "commends": integer(r.get("commends")),
                        "behaviourScore": integer(r.get("behaviour score")),
                    })
                print(f"{name}: {len(conduct)} conduct summaries so far")

            elif title == "Seasons":
                for r in table(rows, ["Season", "Start date", "Games", "Wins"]) or []:
                    games, wins = integer(r.get("games")), integer(r.get("wins"))
                    if r.get("season") and games is not None and wins is not None:
                        seasons.append({
                            "tracker": tracker, "season": r["season"],
                            "start": sheet_date(r.get("start date", "")), "end": sheet_date(r.get("end date", "")),
                            "games": games, "wins": wins,
                        })
                print(f"{name}: seasons")

    if not tracked:
        sys.exit("No Match Log tab found.")

    # The Match Log and Review Notes tabs list the same games: stop if not.
    by_id = {m["matchID"]: m for m in tracked}
    problems = [f"{r['matchID']} only in Review Notes" for r in reviewed if r["matchID"] not in by_id]
    problems += [f"{m['matchID']} only in the Match Log" for m in tracked if m["matchID"] not in seen_ids]
    for r in reviewed:
        m = by_id.get(r["matchID"])
        if m and (m["won"], m["hero"], m["tracker"]) != (r["won"], r["hero"], r["tracker"]):
            problems.append(f"{r['matchID']}: Match Log and Review Notes disagree")
    if problems:
        sys.exit("Tabs disagree:\n  " + "\n  ".join(problems))

    # Ranked Review Notes has no Season column: take it from the Seasons dates.
    def season_for(tracker, date):
        for s in seasons:
            if s["tracker"] == tracker and s["start"] and s["start"] <= date and (not s["end"] or date <= s["end"]):
                return s["season"]
        return None
    for m in tracked:
        if not m["season"] and m["date"]:
            m["season"] = season_for(m["tracker"], m["date"])

    tracked.sort(key=lambda m: m["matchID"])
    reviews.sort(key=lambda m: m["matchID"])
    conduct.sort(key=lambda c: c["summaryDate"])
    dump("tracker-tracked-matches.json", tracked)
    dump("tracker-reviews.json", reviews)
    dump("tracker-mmr.json", checkpoints)
    dump("tracker-conduct.json", conduct)
    dump("tracker-seasons.json", seasons)

    dump("tracker-manifest.json", {
        "generatedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
        "accountID": args.account,
        "matches": len(tracked),
        "reviews": len(reviews),
        "mmrCheckpoints": len(checkpoints),
        "conductSummaries": len(conduct),
    })
    print(f"Wrote {OUT}: {len(tracked)} matches, {len(reviews)} reviews, "
          f"{len(checkpoints)} MMR, {len(conduct)} conduct, {len(seasons)} season rows")


if __name__ == "__main__":
    main()
