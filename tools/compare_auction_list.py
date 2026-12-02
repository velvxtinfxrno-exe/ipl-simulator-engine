"""Compare our player database with the official IPL 2026 auction list (tools/source/ipl_2026_auction_list.json).

The list is [name, country, base price in lakh] per player, as published by BCCI on 8 Dec 2025
(copied from the NewsX article because the iplt20.com PDF link no longer works).
"""
import difflib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
norm = lambda s: re.sub(r"[^a-z]", "", s.lower())

auction = json.loads((ROOT / "tools" / "source" / "ipl_2026_auction_list.json").read_text(encoding="utf-8"))
ours = [p["name"] for p in json.loads((ROOT / "ipl_app" / "assets" / "data" / "players.json").read_text(encoding="utf-8"))]
by_norm = {norm(p): p for p in ours}

print(len(auction), "players in the auction list;", len(ours), "in ours")
missing = []
for name, country, base in auction:
    if norm(name) in by_norm:
        continue
    surname = name.split()[-1].lower()
    cands = [p for p in ours if p.split()[-1].lower() == surname] or difflib.get_close_matches(name, ours, 3, 0.6)
    missing.append((name, country, base, cands))
print(len(missing), "auction names not spelled the same in ours:")
for name, country, base, cands in missing:
    print(f"  {name} ({country}, {base}L) -> {cands}")
