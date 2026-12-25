"""Stands the large buildings that map.json names on their 3 x 3 plots.

    godot --headless --path . --script res://tools/save_roads.gd -- <folder>
    python tools/place_landmarks.py <folder> [hegu hewan]

For each of map.json's "buildings" ({"x", "y": top left cell, "model"}): the
houses on its plot and the ring of cells round it go, with what stood in their
yards, and as much shelter is laid round the new building again. Changes only
plain and house cells of terrain.png, and objects of cover.json. Run it after
place_houses.py, before lay_hedges.py. A plot that is done is left alone.
"""
import json
import sys

import numpy as np
from PIL import Image

from lay_hedges import mix, write_cover
from place_houses import CELL_M, HOUSE, HQ, MAPS, MADE, PLAIN, POINT, ROAD, YARD_KINDS, Ground, nd, reach

SIDE = 3
# How far off (cells) more shelter may lie, and how much stands for two houses.
NEAR, HOUSES_WORTH = 5, 3
# What stands round a large building, in turn.
THINGS = ("car", "crates", "low_wall", "low_wall", "crates", "car", "fuel")


def place(g: Ground, objects: list, x: int, y: int) -> list:
    house = g.at(HOUSE)
    plot, ring = np.s_[y:y + SIDE, x:x + SIDE], np.s_[y - 1:y + SIDE + 1, x - 1:x + SIDE + 1]
    if house[plot].all() and house[ring].sum() == SIDE * SIDE:
        return objects
    label, _ = nd.label(house)
    gone = np.isin(label, [k for k in np.unique(label[ring]) if k])
    if not (g.at(PLAIN, HOUSE)[plot].all() and g.at(PLAIN, HOUSE, ROAD)[ring].all()) or (g.paved | g.slope | g.worked)[plot].any():
        sys.exit(f"  no room for a large building at {x},{y}")
    g.t[gone] = PLAIN
    g.t[plot] = HOUSE
    left = reach(house & ~gone)
    yard = (reach(gone) <= 3) & (reach(gone) < left)
    new = g.at(HOUSE)

    def cell(o) -> tuple:
        return min(g.h - 1, max(0, int(o["y"] // CELL_M))), min(g.w - 1, max(0, int(o["x"] // CELL_M)))

    def on_plot(o) -> bool:
        return x - 0.25 <= o["x"] / CELL_M <= x + SIDE + 0.25 and y - 0.25 <= o["y"] / CELL_M <= y + SIDE + 0.25

    out = [o for o in objects if not (on_plot(o) or (yard[cell(o)] and o["kind"] in YARD_KINDS))]
    lost = len(objects) - len(out)
    # Round the building, half a cell or more off its walls; the middle of
    # each side stays open.
    spots = []
    for off in (0.75, 1.5, 2.3):
        for along in (0.3, 2.7, -0.5, 3.5, -1.4, 4.4):
            spots += [(along, -off, 0), (along, SIDE + off, 0), (-off, along, 90), (SIDE + off, along, 90)]
    spots.sort(key=lambda s: (max(-s[0], -s[1], s[0] - SIDE, s[1] - SIDE) > 1.6, mix(int(x * 8 + s[0] * 10), int(y * 8 + s[1] * 10), 101)))
    bad = new | g.paved | ~g.at(PLAIN) | ~g.play | g.worked | (reach(g.at(POINT, HQ)) <= 1)
    put = []
    for sx, sy, rot in spots:
        if len(put) >= lost:
            break
        o = {"kind": THINGS[len(put) % len(THINGS)], "x": round((x + sx) * CELL_M, 1), "y": round((y + sy) * CELL_M, 1), "rot": rot}
        if bad[cell(o)] or any(np.hypot(o["x"] - p["x"], o["y"] - p["y"]) < 13 for p in out + put if p["kind"] in MADE | {"rock", "log"}):
            continue
        if o["kind"] == "low_wall":
            o["length"] = 10.0
        put.append(o)
    # What found no room there, and the two houses' own walls, made good with
    # rocks and fallen trees in the barest spots near by.
    bare = []
    for cy in range(max(0, y - NEAR), min(g.h, y + SIDE + NEAR)):
        for cx in range(max(0, x - NEAR), min(g.w, x + SIDE + NEAR)):
            if not bad[cy, cx]:
                bare.append((mix(cx, cy, 102), (cx + 0.5) * CELL_M, (cy + 0.5) * CELL_M))
    for n, ox, oy in sorted(bare):
        if len(put) >= lost + HOUSES_WORTH:
            break
        if all(np.hypot(ox - p["x"], oy - p["y"]) > 1.2 * CELL_M for p in out + put):
            put.append({"kind": "rock" if n % 3 else "log", "x": ox, "y": oy, "rot": n // 8 % 180})
    print(f"  {x},{y}: {gone.sum()} cells of house out, {SIDE * SIDE} in; {lost} objects out, {len(put)} in")
    return out + put


def run(name: str, folder: str) -> None:
    print(name)
    g = Ground(name, folder)
    path = MAPS / name / "cover.json"
    objects = json.loads(path.read_text(encoding="utf-8"))["objects"]
    for b in json.loads((MAPS / name / "map.json").read_text(encoding="utf-8")).get("buildings", []):
        objects = place(g, objects, b["x"], b["y"])
    Image.fromarray(g.t).save(MAPS / name / "terrain.png")
    write_cover(path, objects)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for m in sys.argv[2:] or ["hegu", "hewan"]:
        run(m, sys.argv[1])
