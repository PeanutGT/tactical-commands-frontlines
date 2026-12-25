"""Builds maps/hewan (河灣, 384x128 cells of 20 m): a copy of real country,
the crossing of the Meuse at Sedan (France), 7.7 x 2.6 km. The player comes
down from the plateau in the north (map west), the enemy holds the wooded
heights in the south (map east); between them lie the old town, the bend of
the river with the island it cuts off, and the suburb beyond.

From life (fetch.py): the river, canal and lake, bridges, main roads, woods,
every building, hedges and walls, and the shape of the hills. Ours: the
spawn zones and HQs, the points, one track to each spawn, a ford, field
works, and most small cover. Names belong to the game's own world.

    python tools/real_map/make_hewan.py

Shapes (c) OpenStreetMap contributors, ODbL 1.0; heights EU-DEM (Copernicus).
"""
from pathlib import Path
import json
import math
import random
import sys

import numpy as np
from PIL import Image

import raster
from make_wide import (BRIDGE, BUILDING, ENEMY_SPAWN, FORD, FOREST, HQ, LEVEL, MG_NEST, OBS_POST, PLAIN,
                       PLAYER_SPAWN, POI, RAMP, ROAD, TRENCH, WATER, WIRE, H, W)
import dress_hegu
import make_hegu_rework as rework

ROOT = Path(__file__).resolve().parent.parent.parent
DST = ROOT / "maps" / "hewan"
SEED = 17
CELL_M = 20.0

# Metres above the sea where level 1, 2 and 3 begin; the river lies at 150.
STEPS = [172, 205, 250]
# Hillsides steeper than this are cliffs to vehicles and men.
CLIFF_SLOPE = 0.095

# (top-left cell of the 4x4 point, name, value, home).
POINTS = [
    ((58, 45), "北原高地", 2.5, "player"),
    ((98, 26), "上村", 1.5, "player"),
    ((102, 92), "林間空地", 1.0, "player"),
    ((138, 44), "老城坡", 2.5, "player"),
    ((136, 84), "東郊", 2.5, "player"),
    ((160, 58), "河西橋頭", 4.0, "player"),
    ((180, 46), "河中島", 4.0, "none"),
    ((206, 24), "湖畔工廠", 2.5, "none"),
    ((196, 70), "橋南鎮", 4.0, "none"),
    ((234, 56), "鐵路岔口", 4.0, "enemy"),
    ((236, 98), "果園村", 2.5, "enemy"),
    ((262, 62), "南坡", 2.5, "enemy"),
    ((284, 30), "北脊", 2.5, "enemy"),
    ((288, 84), "林緣高地", 2.5, "enemy"),
]

# Tracks to the spawn zones, where the real country has only field paths.
TRACKS = [
    [(12, 26), (12, 108), (26, 104)],
    [(16, 64), (40, 60), (70, 56), (92, 66), (128, 72), (152, 74)],
    [(98, 68), (99, 50), (99, 31)],
    [(98, 68), (103, 90)],
    [(128, 72), (139, 62), (141, 49)],
    [(128, 72), (137, 84)],
    [(370, 64), (346, 66), (330, 78), (306, 88), (282, 92), (272, 95)],
    [(346, 66), (318, 60), (290, 58), (262, 66)],
]
FORDS = [(157, 114)]
# Dug-outs behind the field works: x, from y, to y.
TRENCHES = [(257, 58, 70), (153, 54, 66)]


def clear(c, x0: int, y0: int, w: int, h: int) -> None:
    """Open ground: woods and houses off it."""
    for y in range(max(0, y0), min(H, y0 + h)):
        for x in range(max(0, x0), min(W, x0 + w)):
            if tuple(c.t[y, x]) in (FOREST, BUILDING):
                c.t[y, x] = PLAIN


def level_off(c, x0: int, y0: int, w: int, h: int) -> None:
    """One height for a spawn zone or point: the commonest level in it."""
    part = c.h[y0:y0 + h, x0:x0 + w]
    flat = [int(np.isin(part, [v]).sum()) for v in LEVEL]
    k = int(np.argmax(flat)) if max(flat) > 0 else 0
    part[:] = LEVEL[k]


def bases(c) -> None:
    for x0, col in ((2, PLAYER_SPAWN), (364, ENEMY_SPAWN)):
        clear(c, x0 - 4, 44, 26, 40)
        level_off(c, x0, 48, 18, 32)
        c.rect(x0, 48, 18, 32, col=col)
    for x0 in (20, 360):
        clear(c, x0 - 2, 58, 8, 11)
        level_off(c, x0, 61, 4, 5)
        c.rect(x0, 61, 4, 5, col=HQ)


def points(c) -> None:
    for (x, y), _name, _value, _home in POINTS:
        clear(c, x - 1, y - 1, 6, 6)
        c.rect(x, y, 4, 4, col=POI)


def tracks(c) -> None:
    for line in TRACKS:
        for x, y in raster.trace(line, 1):
            if c.inside(x, y) and tuple(c.t[y, x]) in (PLAIN, FOREST, BUILDING):
                c.t[y, x] = ROAD
                k = LEVEL.index(int(c.h[y, x])) if int(c.h[y, x]) in LEVEL else 0
                edge = c.h[max(0, y - 2):y + 3, max(0, x - 2):x + 3]
                if k > 0 and (edge < LEVEL[k]).any():
                    c.h[max(0, y - 1):y + 2, max(0, x - 1):x + 2][c.h[max(0, y - 1):y + 2, max(0, x - 1):x + 2] == LEVEL[k]] = RAMP[k]


def works(c) -> None:
    # The enemy's line on the slope over the crossing, the player's on the
    # edge of the old town.
    c.works_line([(258, 44), (258, 56)], TRENCH)
    c.works_line([(259, 72), (261, 86)], TRENCH)
    c.works_line([(226, 60), (226, 72)], TRENCH)
    c.works_line([(222, 60), (222, 74)], WIRE)
    c.works_line([(152, 80), (152, 92)], TRENCH)
    c.works_line([(150, 40), (150, 52)], TRENCH)
    for x, y, k in ((262, 58, MG_NEST), (263, 88, MG_NEST), (146, 78, MG_NEST), (288, 56, OBS_POST), (112, 60, OBS_POST)):
        c.rect(x, y, 1, 1, work=k)


def cover(c, country) -> list:
    rng = random.Random(SEED)
    # The shared helpers ask these two about hegu's own shape.
    rework.in_mask = lambda x, y: 1.0 <= x < W - 1.0 and 1.0 <= y < H - 1.0
    rework.density = lambda x, y: 0.62
    raw: list = []
    for (x, y), _name, value, _home in POINTS:
        rework.scatter(c, rng, raw, x + 2, y + 2, 9, int(6 + 4 * value), ["ruin", "low_wall", "low_wall"])
    rework.field_clutter(c, rng, raw)
    # No more rubbish in the streets than a town needs: gardens every other block.
    raw = [o for i, o in enumerate(raw) if raster_town(c, o) < 5 or dress_hegu.mix(o["x"], o["y"], i) % 100 < 55]
    out = dress_hegu.dress(c, raw)
    # Hedges and walls that really stand there.
    for s in country.shapes["hedge"]:
        for line in s["outer"]:
            for (x0, y0), (x1, y1) in zip(line, line[1:]):
                d = math.hypot(x1 - x0, y1 - y0) * CELL_M
                if d < 6:
                    continue
                n = max(1, round(d / 15))
                rot = math.degrees(math.atan2(y1 - y0, x1 - x0))
                for k in range(n):
                    t = (k + 0.5) / n
                    o = rework.obj("low_wall" if s["tag"] == "wall" else "hedge", x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, rot, max(6, min(15, int(d / n))))
                    if rework.free(c, o["x"] / CELL_M, o["y"] / CELL_M):
                        out.append(o)
    # Sandbags at the bridge ends.
    for y in range(H):
        for x in range(W):
            if tuple(c.t[y, x]) == ROAD and x % 3 == 0 and rework.near(c, x, y, BRIDGE, 2):
                for dx, dy in ((-2, 1), (2, -1)):
                    if rework.free(c, x + dx + 0.5, y + dy + 0.5) and tuple(c.t[y + dy, x + dx]) != ROAD:
                        out.append(rework.obj("sandbag", x + dx + 0.5, y + dy + 0.5, 90))
    for x0, y0, y1 in TRENCHES:
        for y in range(y0, y1, 3):
            if rework.free(c, x0 + 0.5, y + 0.5):
                out.append(rework.obj("trench", x0 + 0.5, y + 0.5, 90))
    return out


def raster_town(c, o: dict) -> int:
    """Houses within 3 cells of an object."""
    x, y = int(o["x"] // CELL_M), int(o["y"] // CELL_M)
    part = c.t[max(0, y - 3):y + 4, max(0, x - 3):x + 4]
    return int((part == BUILDING).all(2).sum())


def map_json() -> dict:
    d = json.loads((ROOT / "maps" / "hegu" / "map.json").read_text(encoding="utf-8"))
    d.update(id="hewan", name="河灣",
             credit="Shapes (c) OpenStreetMap contributors, ODbL 1.0; heights: EU-DEM, Copernicus Land Monitoring Service")
    d["files"].pop("mask")
    d["points"] = [{"x": x + 2, "y": y + 2, "name": name, "value": value, "home": home}
                   for (x, y), name, value, home in POINTS]
    return d


def main() -> None:
    country = raster.Country("sedan")
    c = raster.canvas(country, STEPS, CLIFF_SLOPE, CELL_M)
    tracks(c)
    for x, y in FORDS:
        c.disc(x + 0.5, y + 0.5, 3.2, col=FORD, only=WATER)
    bases(c)
    points(c)
    works(c)
    DST.mkdir(exist_ok=True)
    Image.fromarray(c.t).save(DST / "terrain.png")
    Image.fromarray(np.dstack([c.h, c.h, c.h])).save(DST / "height.png")
    Image.fromarray(c.w).save(DST / "works.png")
    objects = cover(c, country)
    rework.DST = DST
    rework.write_cover(objects)
    (DST / "map.json").write_text(json.dumps(map_json(), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    count: dict = {}
    for o in objects:
        count[o["kind"]] = count.get(o["kind"], 0) + 1
    print("wrote", DST, len(objects), "objects", count)
    if len(sys.argv) > 1:
        raster.preview(c).save(sys.argv[1])


if __name__ == "__main__":
    main()
