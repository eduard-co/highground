#!/usr/bin/env python3
"""Rebuild the Debug-only tracker history bundle (task 003).

Reads CSV exports of Eduard's two Google Sheets trackers and writes plain JSON
files to Highground/DebugData/TrackerHistory/. Debug builds seed the match
store from them on launch; Release builds don't contain the folder.

Usage:
    scripts/update-tracker-data.py <folder with the CSV exports> [--account 47868590] [--no-opendota]

The folder holds the tabs as Google names them on File → Download →
Comma-separated values, for example "Dota 2 Turbo Tracker - Review Notes.csv":

    Review Notes   both trackers (required)
    MMR            Ranked
    Conduct Hub    either (both hold the same account-wide table)
    Seasons        both (optional; used by the parity test)

Claude can also produce these files read-only through the Google Sheets
connector. The sheets are never edited.

What is kept is only what OpenDota can't give back
(docs/match-database-design.md §7 and §9):
  - a rating only when it is personal (the Data column doesn't say
    "scoring rule"); no guessed ratings,
  - "What happened" only when written by hand (generated text opens with
    "Won N–M" / "Lost N–M" and is dropped),
  - "Next match" except the backfill placeholder and the generated
    "Item review:" text,
  - no text at all from rows rated by the scoring rule (the Turbo backfill,
    whose text is all template output),
  - MMR checkpoints, conduct summaries, season totals, and the list of
    tracked matches (id, date, hero, result, season) for the parity check.

It also makes one OpenDota call, /players/{id}/matches, and keeps the
summary rows of the tracked matches that are All Pick, Ranked or Turbo
(tracker-opendota-matches.json), so the match list works offline from the first
launch. Full match details are fetched by the app in the background.
"""

import argparse
import csv
import json
import os
import re
import sys
import urllib.request
from datetime import datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Highground", "DebugData", "TrackerHistory")

# Modes the app tracks (Eduard, 2026-12-13): All Pick (unranked), Ranked, Turbo.
TURBO_MODE = 23
ALL_PICK_MODES = {1, 22}
NORMAL_LOBBY, RANKED_LOBBY = 0, 7

GENERATED_SUMMARY = re.compile(r"^(Won|Lost) \d+\s*[–-]\s*\d+")
MEDALS = ["herald", "guardian", "crusader", "archon", "legend", "ancient", "divine", "immortal"]
ROMAN = {"i": 1, "ii": 2, "iii": 3, "iv": 4, "v": 5}


def is_tracked_mode(game_mode, lobby_type):
    if game_mode == TURBO_MODE:
        return True
    return game_mode in ALL_PICK_MODES and lobby_type in (NORMAL_LOBBY, RANKED_LOBBY)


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


def confidence(evidence):
    e = (evidence or "").lower()
    if "i think" in e or "approx" in e or "≈" in e:
        return "approximate"
    if "exact" in e:
        return "exact"
    return "reported"


def tracker_of(name):
    n = name.lower()
    if "turbo" in n and "ranked" not in n:
        return "turbo"
    if "ranked" in n and "turbo" not in n:
        return "ranked"
    return None


def read_csv(path):
    with open(path, newline="", encoding="utf-8-sig") as f:
        return list(csv.reader(f))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("exports")
    parser.add_argument("--account", type=int, default=47868590)
    parser.add_argument("--no-opendota", action="store_true", help="keep the existing opendota-matches.json")
    args = parser.parse_args()

    tracked, reviews, checkpoints, conduct, seasons = [], [], [], [], []
    seen_ids, seen_conduct = set(), set()

    for name in sorted(os.listdir(args.exports)):
        if not name.lower().endswith(".csv"):
            continue
        rows = read_csv(os.path.join(args.exports, name))
        tracker = tracker_of(name)

        notes = table(rows, ["Match", "Rating", "Next match"])
        if notes is not None:
            if not tracker:
                sys.exit(f"{name}: keep 'Turbo' or 'Ranked' in the file name")
            for r in notes:
                mid = match_id(r.get("match"))
                if not mid or mid in seen_ids:
                    continue
                seen_ids.add(mid)
                tracked.append({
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
                # their text (summary and advice) was generated by templates.
                summary = None if rule_rated else (r.get("what happened") or None)
                if summary and GENERATED_SUMMARY.match(summary):
                    summary = None
                nxt = None if rule_rated else (r.get("next match") or None)
                if nxt and (nxt.startswith("Backfilled without a written review") or nxt.startswith("Item review:")):
                    nxt = None
                if rating is not None or summary or nxt:
                    reviews.append({"matchID": mid, "rating": rating, "whatHappened": summary, "nextMatch": nxt})
            print(f"{name}: {len(notes)} matches")
            continue

        mmr = table(rows, ["Checkpoint", "MMR"])
        if mmr is not None:
            for r in mmr:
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
            continue

        summaries = table(rows, ["Summary Date", "Behaviour Score"])
        if summaries is not None:
            for r in summaries:
                date = sheet_date(r.get("summary date", ""))
                if not date:
                    continue
                window_end = match_id(r.get("window end match id"))
                key = (date, window_end)
                if key in seen_conduct:
                    continue
                seen_conduct.add(key)
                conduct.append({
                    "summaryDate": date,
                    "windowEndMatchID": window_end,
                    "isPeriodic": yes_no(r.get("periodic")) if yes_no(r.get("periodic")) is not None else True,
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
            continue

        season_rows = table(rows, ["Season", "Start date", "Games", "Wins"])
        if season_rows is not None:
            if not tracker:
                sys.exit(f"{name}: keep 'Turbo' or 'Ranked' in the file name")
            for r in season_rows:
                games, wins = integer(r.get("games")), integer(r.get("wins"))
                if r.get("season") and games is not None and wins is not None:
                    seasons.append({
                        "tracker": tracker, "season": r["season"],
                        "start": sheet_date(r.get("start date", "")), "end": sheet_date(r.get("end date", "")),
                        "games": games, "wins": wins,
                    })
            print(f"{name}: seasons")
            continue

        print(f"{name}: not a tracker tab, skipped")

    if not tracked:
        sys.exit("No Review Notes export found.")

    os.makedirs(OUT, exist_ok=True)

    def dump(filename, data):
        with open(os.path.join(OUT, filename), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
            f.write("\n")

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

    if not args.no_opendota:
        first = min(m["date"] for m in tracked if m["date"])
        days = (datetime.now().date() - datetime.fromisoformat(first).date()).days + 3
        fields = ["match_id", "player_slot", "radiant_win", "hero_id", "start_time", "duration",
                  "game_mode", "lobby_type", "kills", "deaths", "assists", "gold_per_min",
                  "xp_per_min", "last_hits", "hero_damage", "tower_damage", "hero_healing",
                  "leaver_status", "party_size", "average_rank", "version"]
        query = f"significant=0&date={days}&" + "&".join(f"project={f}" for f in fields)
        url = f"https://api.opendota.com/api/players/{args.account}/matches?{query}"
        request = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "Highground-dev-script"})
        with urllib.request.urlopen(request, timeout=60) as response:
            rows = json.load(response)
        ids = {m["matchID"] for m in tracked}
        kept = [r for r in rows if r["match_id"] in ids and is_tracked_mode(r["game_mode"], r["lobby_type"])]
        kept.sort(key=lambda r: r["match_id"])
        dump("tracker-opendota-matches.json", kept)
        missing = len(ids) - len(kept)
        print(f"OpenDota: {len(rows)} matches listed, {len(kept)} tracked kept, {missing} tracked not listed or not a tracked mode")

    dump("tracker-manifest.json", {
        "generatedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
        "accountID": args.account,
        "trackedMatches": len(tracked),
        "reviews": len(reviews),
        "mmrCheckpoints": len(checkpoints),
        "conductSummaries": len(conduct),
    })
    print(f"Wrote {OUT}: {len(tracked)} tracked, {len(reviews)} reviews, "
          f"{len(checkpoints)} MMR, {len(conduct)} conduct, {len(seasons)} season rows")


if __name__ == "__main__":
    main()
