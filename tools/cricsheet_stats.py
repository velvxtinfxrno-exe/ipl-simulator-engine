"""IPL career stats for every player in players.json, from Cricsheet ball-by-ball data.

Data: https://cricsheet.org (ODC Attribution License) - credit Cricsheet in the app.
Usage: python tools/cricsheet_stats.py
Reads tools/source/cricsheet/ipl_json.zip and ipl_app/assets/data/players.json.
Writes tools/source/ipl_career_stats.json and tools/cricsheet_matching.md.
"""
import json
import re
import zipfile
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ZIP = ROOT / "tools" / "source" / "cricsheet" / "ipl_json.zip"
PLAYERS = ROOT / "ipl_app" / "assets" / "data" / "players.json"
OUT = ROOT / "tools" / "source" / "ipl_career_stats.json"
REPORT = ROOT / "tools" / "cricsheet_matching.md"

# Dismissals that do not count to the bowler.
# Matches fixed by hand: our player id -> Cricsheet name, or None for "never played".
OVERRIDES = {
    "mohamed_ali": None,  # "MM Ali" is Moeen Ali
    "sanjay_yadav": "R Sanjay Yadav",
}
RECENT = "2016"  # initials-only matches must have an IPL game this season or later
NOT_BOWLER = {"run out", "retired hurt", "retired out", "obstructing the field", "retired not out", "handled the ball", "timed out"}


def career_stats():
    """Per Cricsheet person id: name, seasons, batting and bowling totals."""
    s = defaultdict(lambda: {"name": None, "matches": set(), "seasons": set(), "runs": 0, "balls": 0, "outs": 0,
                             "hs": 0, "wkts": 0, "conceded": 0, "bowled": 0})
    with zipfile.ZipFile(ZIP) as z:
        for f in z.namelist():
            if not f.endswith(".json"):
                continue
            m = json.loads(z.read(f))
            info = m["info"]
            reg = info.get("registry", {}).get("people", {})
            season = str(info.get("season", ""))[:4]
            for team, names in info.get("players", {}).items():
                for n in names:
                    p = s[reg.get(n, n)]
                    p["name"] = n
                    p["matches"].add(f)
                    p["seasons"].add(season)
            for inn in m.get("innings", []):
                score = defaultdict(int)
                for over in inn.get("overs", []):
                    for d in over["deliveries"]:
                        bat = s[reg.get(d["batter"], d["batter"])]
                        bowl = s[reg.get(d["bowler"], d["bowler"])]
                        ex = d.get("extras", {})
                        r = d["runs"]["batter"]
                        bat["runs"] += r
                        score[d["batter"]] += r
                        if "wides" not in ex:
                            bat["balls"] += 1
                        if "wides" not in ex and "noballs" not in ex:
                            bowl["bowled"] += 1
                        bowl["conceded"] += r + ex.get("wides", 0) + ex.get("noballs", 0)
                        for w in d.get("wickets", []):
                            out = s[reg.get(w["player_out"], w["player_out"])]
                            out["outs"] += 1
                            if w["kind"] not in NOT_BOWLER:
                                bowl["wkts"] += 1
                for n, r in score.items():
                    p = s[reg.get(n, n)]
                    p["hs"] = max(p["hs"], r)
    return s


def features(p):
    """The numbers the IPL_Predictor model was trained on."""
    overs = p["bowled"] / 6
    return {
        "Matches_Played": len(p["matches"]),
        "Total_Runs": p["runs"],
        "Batting_Average": round(p["runs"] / p["outs"], 2) if p["outs"] else float(p["runs"]),
        "Strike_Rate": round(100 * p["runs"] / p["balls"], 2) if p["balls"] else 0.0,
        "Highest_Score": p["hs"],
        "Total_Wickets": p["wkts"],
        "Bowling_Average": round(p["conceded"] / p["wkts"], 2) if p["wkts"] else 0.0,
        "Economy_Rate": round(p["conceded"] / overs, 2) if overs else 0.0,
        "Bowling_Strike_Rate": round(p["bowled"] / p["wkts"], 2) if p["wkts"] else 0.0,
    }


def norm(s):
    return re.sub(r"[^a-z]", "", s.lower())


def main():
    stats = career_stats()
    ours = json.loads(PLAYERS.read_text(encoding="utf-8"))
    by_surname = defaultdict(list)
    for pid, p in stats.items():
        by_surname[norm(p["name"].split()[-1])].append(pid)

    def middle_ok(cs_name, our_name):
        # A full middle name in Cricsheet ("R Vinay Kumar") must be part of our name.
        ours_n = {norm(t) for t in our_name.split()}
        return all(norm(t) in ours_n for t in cs_name.split()[1:-1] if not re.fullmatch(r"[A-Z]{1,4}", t))

    def first_matches(cs_first, our_first):
        # Cricsheet writes either initials ("JJ") or a full first name ("Avesh").
        if re.fullmatch(r"[A-Z]{1,4}", cs_first):
            return cs_first[0] == our_first[0].upper()
        return norm(cs_first) == norm(our_first)

    def strength(p):
        return max((p["batting"] or {}).get("score", 0), (p["bowling"] or {}).get("score", 0))

    out, unmatched, chosen, taken = {}, [], [], set()
    # Stronger players pick first, so "C Green" goes to Cameron Green, not Chris Green.
    for player in sorted(ours, key=strength, reverse=True):
        parts = player["name"].split()
        cands = [pid for pid in by_surname.get(norm(parts[-1]), [])
                 if pid not in taken and first_matches(stats[pid]["name"].split()[0], parts[0])
                 and middle_ok(stats[pid]["name"], player["name"])]
        if player["id"] in OVERRIDES:  # checked by hand
            want = OVERRIDES[player["id"]]
            cands = [pid for pid, st in stats.items() if want is not None and st["name"] == want]
        # Exact full-name match wins (Cricsheet sometimes uses full names).
        exact = [pid for pid in cands if norm(stats[pid]["name"]) == norm(player["name"])]
        if exact:
            cands = exact
        else:
            # An initials-only match must have played recently; otherwise it is someone else.
            cands = [pid for pid in cands if max(stats[pid]["seasons"]) >= RECENT]
        if not cands:
            unmatched.append(player["name"])
            continue
        # Several people share initials and surname: prefer whoever played most recently, then most.
        cands.sort(key=lambda pid: (max(stats[pid]["seasons"]), len(stats[pid]["matches"])), reverse=True)
        pid = cands[0]
        taken.add(pid)
        if len(cands) > 1:
            chosen.append((player["name"], [f"{stats[c]['name']} (last {max(stats[c]['seasons'])}, "
                                            f"{len(stats[c]['matches'])} m)" for c in cands]))
        out[player["id"]] = {"cricsheet_name": stats[pid]["name"], "last_season": max(stats[pid]["seasons"]),
                             **features(stats[pid])}

    OUT.write_text(json.dumps(out, indent=1), encoding="utf-8")
    lines = ["# Cricsheet matching", "",
             f"{len(out)} of {len(ours)} players found in IPL ball-by-ball data; the rest have no IPL games yet "
             "and are priced as uncapped (zero career stats).", "",
             "## Shared initials and surname (first one used: most recent, then most games)", ""]
    lines += [f"- {n}: " + "; ".join(c) for n, c in chosen] or ["- none"]
    lines += ["", "## No IPL games found", ""] + [f"- {n}" for n in unmatched]
    REPORT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(out)} matched, {len(chosen)} with shared initials, {len(unmatched)} with no IPL games")


if __name__ == "__main__":
    main()
