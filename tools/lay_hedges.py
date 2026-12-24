"""Lays the hedges of a map: straight rows round its fields of standing crops,
and none out on the open grass (Peanut's choice).

    python tools/lay_hedges.py [hegu hewan]

Rewrites the hedges in maps/<name>/cover.json, all but those inside woods, so
it can be run again at will. Run it last, after the map's generator
(dress_hegu.py, make_hegu_rework.py or make_hewan.py) and paint_ground.py:
it reads the crops from the finished terrain.png.
"""
import json
import math
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

MAPS = pathlib.Path(__file__).resolve().parent.parent / "maps"
CELL_M = 20.0
WOOD, CROPS = (0, 100, 0), (200, 220, 80)
# Woods, water, houses, bridges, HQ, roads, fords: no row runs through them.
TAKEN = (WOOD, (0, 0, 255), (0, 0, 0), (160, 82, 45), (255, 0, 255), (128, 128, 128), (120, 170, 200))
# Headings paint_ground.py turns fields to (degrees).
FIELD_TURNS = (0, 12, -10, 20, -18, 6)
# One cover object is this long (cells): 15 m, the long hedge model.
PIECE = 0.75
# Rows shorter than this many pieces have no gate; longer ones have one.
GATE_FROM = 6


def mix(x: int, y: int, salt: int) -> int:
    """Scenery.mix."""
    h = (x * 374761393 + y * 668265263 + salt * 1274126177) & 0x7FFFFFFF
    h = ((h ^ (h >> 13)) * 1103515245) & 0x7FFFFFFF
    return h ^ (h >> 16)


def fields(t) -> list:
    """The fields of crops, found again from their cells as turned rectangles:
    (middle x, y, half length, half width) in cells and degrees."""
    out = []
    label, count = nd.label(np.all(t == CROPS, axis=-1))
    for f in range(1, count + 1):
        ys, xs = np.nonzero(label == f)
        cx, cy = xs.mean() + 0.5, ys.mean() + 0.5
        dx, dy = xs + 0.5 - cx, ys + 0.5 - cy
        best = None
        for deg in sorted({s * turn for turn in FIELD_TURNS for s in (1, -1)}):
            co, si = math.cos(math.radians(deg)), math.sin(math.radians(deg))
            u, v = dx * co + dy * si, -dx * si + dy * co
            # A rectangle's sides from how far its cells spread.
            a, b = math.sqrt(12 * u.var()) / 2, math.sqrt(12 * v.var()) / 2
            fit = ((np.abs(u) <= a) & (np.abs(v) <= b)).sum() / max(4 * a * b, len(xs))
            if best is None or fit > best[0]:
                best = (fit, a, b, deg)
        out.append((cx, cy) + best[1:])
    return out


def rows(t, play) -> list:
    """Pieces of hedge (x, y in cells, degrees) round every field."""
    h, w = t.shape[:2]

    def grows(x: float, y: float) -> bool:
        if not (0.5 <= x < w - 0.5 and 0.5 <= y < h - 0.5) or tuple(t[int(y), int(x)]) in TAKEN:
            return False
        return play is None or bool(play[int(y * play.shape[0] / h), int(x * play.shape[1] / w)])

    out = []
    for cx, cy, a, b, deg in fields(t):
        co, si = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        for side in range(4):
            along = side < 2
            half, off = (a, b) if along else (b, a)
            off = off if side % 2 else -off
            n = max(1, round(2 * half / PIECE))
            # A way in for carts, clear of the corners.
            gate = 1 + mix(int(cx) * 4 + side, int(cy), 74) % (n - 2) if n >= GATE_FROM else -1
            for k in range(n):
                s = (k + 0.5 - n / 2) * PIECE
                u, v = (s, off) if along else (off, s)
                x, y = cx + u * co - v * si, cy + u * si + v * co
                if k != gate and grows(x, y):
                    out.append((x, y, deg + (0 if along else 90)))
    return out


def write_cover(path, objects: list) -> None:
    with open(path, "w", encoding="utf-8") as f:
        f.write('{"objects": [\n' + ",\n".join(json.dumps(o, separators=(",", ":")) for o in objects) + "\n]}\n")


def lay(name: str) -> None:
    folder = MAPS / name
    t = np.array(Image.open(folder / "terrain.png").convert("RGB"))
    mask = folder / "mask.png"
    play = np.array(Image.open(mask).convert("L")) > 127 if mask.exists() else None
    path = folder / "cover.json"
    objects = json.loads(path.read_text(encoding="utf-8"))["objects"]

    def in_wood(o: dict) -> bool:
        x, y = int(o["x"] // CELL_M), int(o["y"] // CELL_M)
        return 0 <= y < t.shape[0] and 0 <= x < t.shape[1] and tuple(t[y, x]) == WOOD

    kept = [o for o in objects if o["kind"] != "hedge" or in_wood(o)]
    new = [{"kind": "hedge", "x": round(x * CELL_M, 1), "y": round(y * CELL_M, 1), "rot": deg % 180, "length": 15}
           for x, y, deg in rows(t, play)]
    write_cover(path, kept + new)
    print(f"{name}: {len(objects)} -> {len(kept) + len(new)} objects, {len(new)} pieces of hedge round fields, "
          f"{sum(o['kind'] == 'hedge' for o in kept)} hedges left in the woods")


if __name__ == "__main__":
    for m in sys.argv[1:] or ["hegu", "hewan"]:
        lay(m)
