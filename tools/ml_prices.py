"""Price every player with the IPL_Predictor model (copied into tools/source/ipl_predictor).

Run with the tools environment, which has scikit-learn 1.6.1 like the model:
    tools/.venv/Scripts/python tools/ml_prices.py
Reads players.json and tools/source/ipl_career_stats.json (from cricsheet_stats.py).
Writes tools/source/ml_prices.json: player id -> predicted price in crore.
"""
import json
import pickle
from pathlib import Path

import joblib
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / "tools" / "source" / "ipl_predictor"
PLAYERS = ROOT / "ipl_app" / "assets" / "data" / "players.json"
STATS = ROOT / "tools" / "source" / "ipl_career_stats.json"
OUT = ROOT / "tools" / "source" / "ml_prices.json"

# Players who were retained (not in the 2026 auction) have no base price; the
# model needs one, so they get the top base price of 2 crore, as stars do.
RETAINED_BASE_CR = 2.0
UNCAPPED_BASE_CR = 0.3


def role(p):
    """The model knows AR, BAT and BOWL."""
    r = (p["batting"] or {}).get("role")
    if r in ("BAT", "WK", "WK-BAT"):
        return "BAT"
    if r == "BOWL" or (r is None and p["bowling"]):
        return "BOWL"
    return "AR"


def main():
    model = joblib.load(MODEL / "ipl_model.pkl")
    scaler = joblib.load(MODEL / "scaler.pkl")
    features = pickle.loads((MODEL / "features.pkl").read_bytes())
    players = json.loads(PLAYERS.read_text(encoding="utf-8"))
    stats = json.loads(STATS.read_text(encoding="utf-8"))

    rows, ids = [], []
    for p in players:
        s = stats.get(p["id"], {})
        if p["auction_2026"]:
            base = p["auction_2026"]["base_lakh"] / 100
        else:
            base = RETAINED_BASE_CR if s else UNCAPPED_BASE_CR
        row = {"Base": base, f"Role_{role(p)}": 1, **{k: v for k, v in s.items() if k in features}}
        rows.append([float(row.get(f, 0)) for f in features])  # Team_* stay 0: no franchise yet
        ids.append(p["id"])

    prices = model.predict(scaler.transform(np.array(rows)))
    out = {i: round(max(float(v), 0.2), 2) for i, v in zip(ids, prices)}
    OUT.write_text(json.dumps(out, indent=1), encoding="utf-8")
    top = sorted(out.items(), key=lambda kv: -kv[1])
    print(f"{len(out)} players priced; total {sum(out.values()):.0f} Cr")
    print("top 15:", [(k, v) for k, v in top[:15]])
    print("bottom 5:", top[-5:])


if __name__ == "__main__":
    main()
