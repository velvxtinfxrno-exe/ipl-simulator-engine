# Data sources

| File | What it is | Source |
|---|---|---|
| `ipl_2026_auction_list.json` | The 350-player IPL 2026 auction list: name, country, base price (lakh) | BCCI release of 8 Dec 2025, as printed by NewsX (the iplt20.com PDF link no longer works) |
| `auction_aliases.json` | Auction-list spellings mapped to our player names | Hand-made |
| `countries.json` | Country for players not in the 2026 auction | ESPNcricinfo player search |
| `cricsheet/ipl_json.zip` (not committed) | IPL ball-by-ball data, every match | [Cricsheet](https://cricsheet.org), Open Data Commons Attribution License |
| `ipl_career_stats.json` | IPL career stats per player, worked out from the Cricsheet data | `tools/cricsheet_stats.py` |
| `ipl_predictor/*.pkl` | The IPL_Predictor price model (copied, unchanged) | Owner's IPL_Predictor project |
| `ml_prices.json` | The model's price for every player, in crore | `tools/ml_prices.py` |

**Credit required:** the app must credit "Data from Cricsheet (cricsheet.org)" because the IPL career stats are built from it.

## Rebuilding

```
python tools/build_players.py
python tools/cricsheet_stats.py
tools/.venv/Scripts/python tools/ml_prices.py   # needs scikit-learn 1.6.1
python tools/build_players.py
```
