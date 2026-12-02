"""Extract the bowler and batter tables from the V3.3 game document into JSON.

The tables are read character by character and each character is placed in the column
whose header starts to its left, so text that overflows one cell (a long name running
into the Type column) is still split correctly.

Usage: python tools/extract_players.py "<path to GAME UPDATE _merged.pdf>"
Writes ipl_app/assets/data/players_raw.json.
"""
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

import pymupdf

OUT = Path(__file__).resolve().parents[1] / "ipl_app" / "assets" / "data" / "players_raw.json"

BOWL_COLS = ["name", "type", "dna", "score", "tier", "neutral", "flat", "spin", "pace"]
BAT_COLS = ["name", "role", "type", "dna", "score", "tier", "neutral", "flat", "pace", "spin", "positions"]


def lines_of(page):
    """Yield (y, [(x0, x1, char), ...]) for every text line on the page, top to bottom."""
    rows = defaultdict(list)
    for block in page.get_text("rawdict")["blocks"]:
        for line in block.get("lines", []):
            for span in line["spans"]:
                for ch in span["chars"]:
                    x0, y0, x1, y1 = ch["bbox"]
                    rows[round((y0 + y1) / 2)].append((x0, x1, ch["c"]))
    merged = []
    for y in sorted(rows):  # join rows whose centres differ by a point or two
        if merged and y - merged[-1][0] <= 2:
            merged[-1][1].extend(rows[y])
        else:
            merged.append([y, list(rows[y])])
    for y, chars in merged:
        yield y, sorted(chars)


def column_edges(page, header_words):
    """Left x of each column, taken from the header words."""
    words = page.get_text("words")
    top = min((w[1] for w in words if w[4].upper() == "PLAYER"), default=None)
    if top is None:
        raise ValueError(f"no header row on page {page.number + 1}")
    words = [w for w in words if abs(w[1] - top) < 12]  # header line only, never data rows
    edges = []
    for target in header_words:
        hits = [w for w in words if w[4].upper().startswith(target)]
        if not hits:
            raise ValueError(f"header {target!r} not found on page {page.number + 1}")
        edges.append(min(w[0] for w in hits) - 2)
    return edges


DNA_START = ("CONTAINMENT", "DEATH", "ENFORCER", "NEW", "STRIKE", "ANCHOR", "BASHER", "FINISHER",
             "FLOATER", "STABILIZER", "TAILENDER", "ACCUMULATOR")


def edges_from_data(page, is_bat):
    """Column left edges worked out from the page's own rows (tables differ in width page to page)."""
    by_line = defaultdict(list)
    for w in page.get_text("words"):
        by_line[round((w[1] + w[3]) / 2)].append(w)
    slots = defaultdict(list)  # slot name -> x0 values seen
    for words in by_line.values():
        words.sort(key=lambda w: w[0])
        dna_i = next((i for i, w in enumerate(words) if w[4] in DNA_START), None)
        if dna_i is None:
            continue
        slots["name"].append(words[0][0])
        slots["dna"].append(words[dna_i][0])
        if is_bat:
            hand = [w for w in words[:dna_i] if w[4] in ("RHB", "LHB")]
            if hand:
                slots["type"].append(hand[-1][0])
        nums = [w for w in words[dna_i + 1:] if re.fullmatch(r"[\d.,]+", w[4])]
        first_num = next((i for i, w in enumerate(words) if w is nums[0]), None) if nums else None
        if first_num is None:
            continue
        # skip any DNA words that wrapped (e.g. "BALL SWIN") before the numbers
        for k, w in enumerate(nums[:6]):
            slots[f"n{k}"].append(w[0])
        if is_bat and len(nums) > 6:
            slots["pos"].append(nums[6][0])
    pick = lambda k: min(slots[k]) - 2
    numbers = [pick(f"n{k}") for k in range(6)]
    if is_bat:  # name, role (read with the name), type, dna, score, tier, 4 pitch values, positions
        return [pick("name"), pick("name") + 1, pick("type"), pick("dna")] + numbers + [pick("pos")]
    return [pick("name"), pick("name") + 1, pick("dna")] + numbers  # name, type (read with the name), dna, ...


def split(chars, edges):
    cells = [""] * len(edges)
    prev_x1, prev_col = None, None
    for x0, x1, c in chars:
        mid = (x0 + x1) / 2
        col = max(i for i, e in enumerate(edges) if mid >= e) if mid >= edges[0] else 0
        if prev_col == col and prev_x1 is not None and x0 - prev_x1 > 2.0 and not cells[col].endswith(" "):
            cells[col] += " "
        cells[col] += c
        prev_x1, prev_col = x1, col
    return [re.sub(r"\s+", " ", s).strip() for s in cells]


def parse(pdf_path):
    doc = pymupdf.open(pdf_path)
    bowlers, batters = [], []
    for page in doc:
        text = page.get_text()
        if not re.search(r"^\s*(%s)" % "|".join(DNA_START), text, re.M):
            continue  # not a player table page
        is_bat = bool(re.search(r"\b(RHB|LHB)\b", text))
        cols, out = (BAT_COLS, batters) if is_bat else (BOWL_COLS, bowlers)
        edges = edges_from_data(page, is_bat)
        for _, chars in lines_of(page):
            # Name and the column after it are read as one run: long names overflow into it.
            cells = split(chars, edges[:1] + edges[2:])
            if not cells[0] or cells[0].upper().startswith("PLAYER") or not re.fullmatch(r"\d+", cells[cols.index("score") - 1] or ""):
                continue
            name, second = split_tail(cells[0], BAT_ROLES if is_bat else BOWL_TYPES)
            out.append(dict(zip(cols, [name, second] + cells[1:])))
    return bowlers, batters


BOWL_TYPES = ["RHP", "LHP", "LWS", "Off Spin", "Leg Spin", "SLA Spin", "Leg/Off Spin", "Leg/Mystery",
              "Off/Mystery", "Mystery", "Ambidextrous", "Chinaman", "LA Wrist Spin"]
BAT_ROLES = ["BAT", "AR", "BOWL", "WK", "WK-BAT"]


def split_tail(run, vocab):
    """'Maheesh Theeks Off Spin' -> ('Maheesh Theeks', 'Off Spin'), using the longest matching value."""
    for value in sorted(vocab, key=len, reverse=True):
        if run.endswith(value) and len(run) > len(value):
            return run[: -len(value)].strip(), value
    raise ValueError(f"unknown type in {run!r}; add it to the vocabulary")


last_edges = {}

if __name__ == "__main__":
    bowlers, batters = parse(sys.argv[1])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({"bowlers": bowlers, "batters": batters}, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"{len(bowlers)} bowlers, {len(batters)} batters -> {OUT}")
