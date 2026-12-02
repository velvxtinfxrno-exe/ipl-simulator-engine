"""Build the app's player database from players_raw.json and name_fixes.json.

One record per player, with a batting profile, a bowling profile or both.
Writes ipl_app/assets/data/players.json and tools/name_review.md (names for the owner to check).
"""
import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "ipl_app" / "assets" / "data"
TOOLS = ROOT / "tools"

BOWL_DNA = {"CONTAINMENT": "CONTAINMENT", "DEATH SPECIA": "DEATH_SPECIALIST", "ENFORCER (PA": "ENFORCER_PACE",
            "NEW BALL SWIN": "NEW_BALL_SWING", "STRIKE SPINNE": "STRIKE_SPINNER"}
BOWL_TYPE = {"RHP": "RIGHT_ARM_PACE", "LHP": "LEFT_ARM_PACE", "Off Spin": "OFF_SPIN", "Leg Spin": "LEG_SPIN",
             "SLA Spin": "LEFT_ARM_ORTHODOX", "LWS": "LEFT_ARM_WRIST_SPIN", "Leg/Off Spin": "LEG_OFF_SPIN",
             "Leg/Mystery": "MYSTERY_SPIN", "Ambidextrous": "AMBIDEXTROUS"}


def slug(name):
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")


def main():
    raw = json.loads((DATA / "players_raw.json").read_text(encoding="utf-8"))
    names = json.loads((TOOLS / "name_fixes.json").read_text(encoding="utf-8"))
    ci = names.get("cricinfo", {})
    fix = lambda n: ci.get(names["fixes"].get(n, n), names["fixes"].get(n, n))

    players = {}
    clashes = []
    later = names.get("use_later_row", {})

    def record(name):
        return players.setdefault(name, {"id": slug(name), "name": name, "batting": None, "bowling": None})

    for b in raw["batters"]:
        p = record(fix(b["name"]))
        profile = {
            "role": b["role"], "hand": b["type"], "dna": b["dna"], "score": int(b["score"]), "tier": int(b["tier"]),
            "pitch": {"neutral": float(b["neutral"]), "flat": float(b["flat"]), "pace": float(b["pace"]), "spin": float(b["spin"])},
            "positions": [int(x) for x in re.findall(r"\d+", b["positions"])],
        }
        if p["batting"] and p["batting"] != profile and p["name"] not in later.get("batting", []):
            clashes.append((p["name"], "batting", b["name"]))
        p["batting"] = profile if p["name"] in later.get("batting", []) else (p["batting"] or profile)

    for b in raw["bowlers"]:
        p = record(fix(b["name"]))
        profile = {
            "style": BOWL_TYPE[b["type"]], "dna": BOWL_DNA[b["dna"]], "score": int(b["score"]), "tier": int(b["tier"]),
            "per_over": {"neutral": float(b["neutral"]), "flat": float(b["flat"]), "pace": float(b["pace"]), "spin": float(b["spin"])},
        }
        if p["bowling"] and p["bowling"] != profile:
            clashes.append((p["name"], "bowling", b["name"]))
        p["bowling"] = p["bowling"] or profile

    # Official IPL 2026 auction list: country and base price (lakh) for the players who were in it.
    norm = lambda s: re.sub(r"[^a-z]", "", s.lower())
    auction = json.loads((TOOLS / "source" / "ipl_2026_auction_list.json").read_text(encoding="utf-8"))
    aliases = {k: v for k, v in json.loads((TOOLS / "source" / "auction_aliases.json").read_text(encoding="utf-8")).items()
               if not k.startswith("_")}
    by_norm = {norm(n): n for n in players}
    for p in players.values():
        p["auction_2026"] = None
    unmatched_auction = []
    for name, country, base in auction:
        ours = aliases.get(name) or by_norm.get(norm(name))
        if ours in players:
            players[ours]["auction_2026"] = {"country": country, "base_lakh": base}
        else:
            unmatched_auction.append(name)

    for gone in names.get("excluded", []):
        players.pop(gone, None)

    # Country (auction list first, then ESPNcricinfo), IPL experience (Cricsheet) and
    # the IPL_Predictor price. The last two come from later tools, so they may be missing
    # on a first run: build, run cricsheet_stats.py and ml_prices.py, then build again.
    def optional(name):
        f = TOOLS / "source" / name
        return json.loads(f.read_text(encoding="utf-8")) if f.exists() else {}
    countries, stats, prices = optional("countries.json"), optional("ipl_career_stats.json"), optional("ml_prices.json")
    for p in players.values():
        p["id"] = slug(p["name"])
        p["country"] = (p["auction_2026"] or {}).get("country") or countries.get(p["name"])
        p["ipl_matches"] = stats.get(p["id"], {}).get("Matches_Played", 0)
        p["ml_price_cr"] = prices.get(p["id"])
    out = sorted(players.values(), key=lambda p: p["name"])
    (DATA / "players.json").write_text(json.dumps(out, indent=1, ensure_ascii=False), encoding="utf-8")

    # Possible duplicates the fix list does not settle: same surname, same first initial, different names.
    by_surname = defaultdict(list)
    for p in out:
        by_surname[p["name"].split()[-1].lower()].append(p["name"])
    maybe_same = []
    apart = names.get("different_players", [])
    for group in by_surname.values():
        for i, a in enumerate(group):
            for b in group[i + 1:]:
                if [a, b] in apart or [b, a] in apart:
                    continue
                if a[0].upper() == b[0].upper() and (len(a.split()[0]) <= 2 or len(b.split()[0]) <= 2):
                    maybe_same.append((a, b))

    lines = ["# Player names to check", "",
             "The source spreadsheet cut names at about 15 characters. These could not be settled automatically.", "",
             "## Cut-off names left unchanged", ""]
    lines += [f"- {n}" for n in names["uncertain"]] or ["- none"]
    nc = names.get("not_confirmed_on_cricinfo", {})
    if nc:
        lines += ["", "## Not confirmed on ESPNcricinfo (left as in the source)", ""]
        for group, items in nc.items():
            lines += [f"**{group[0].upper() + group[1:]}:**", ""]
            lines += [f"- {k}: {v}" for k, v in items.items()] if isinstance(items, dict) else [f"- {k}" for k in items]
            lines += [""]
    lines += ["", "## Possibly the same player (initials vs full name)", ""]
    lines += [f"- {a}  /  {b}" for a, b in maybe_same] or ["- none"]
    lines += ["", "## Same player with two different ratings in the source (first one kept)", ""]
    lines += [f"- {n} ({kind}; also listed as \"{src}\")" for n, kind, src in clashes] or ["- none"]
    lines += ["", "## In the 2026 auction list but not in the rulebook (no ratings, so not in the game)", ""]
    lines += [f"- {n}" for n in unmatched_auction] or ["- none"]
    (TOOLS / "name_review.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    both = sum(1 for p in out if p["batting"] and p["bowling"])
    print(f"{len(out)} players ({both} with both batting and bowling profiles); "
          f"{len(maybe_same)} possible duplicates and {len(clashes)} rating clashes listed in name_review.md")


if __name__ == "__main__":
    main()
