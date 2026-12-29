"""Builds maps/hegu288 (河谷, 288x288 cells of 20 m), the remake of maps/hegu:
real country below the Edertal dam (Germany), 5.8 km square. The player comes
from the plateau in the north, the enemy from the bridge town in the
south-east; between them lie the broken dam, the shore road under the
mountains and the towns on both banks.

From life (fetch.py): rivers, lakes, woods, buildings, the roads outside the
zone, heights. Ours: the zone, HQs and spawn zones, points, roads
(hegu288_roads.json, docs/map_remake/roads.py), fords, landmarks
(make_valley.py) and the mountains nobody can cross (hegu288_rock.png,
docs/map_remake/mountains.py; grey 85 in mask.png).

    python tools/real_map/make_hegu288.py
    python tools/paint_ground.py hegu288 && python tools/shape_ways.py hegu288
    (Godot import, save_roads.gd <folder> hegu288)
    python tools/lay_town.py <folder> --map=hegu288
    python tools/real_map/make_hegu288.py landmarks
    python tools/lay_hedges.py hegu288
    (Godot import)

Then the relief: tools/shape_relief.py hegu288 --tidy, and Godot import.

Shapes (c) OpenStreetMap contributors, ODbL 1.0; heights EU-DEM (Copernicus).
"""
from pathlib import Path
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_heyi as base  # noqa: E402
import make_hewan as hewan  # noqa: E402
import make_hegu_rework as rework  # noqa: E402
import raster  # noqa: E402
from make_wide import ENEMY_SPAWN, FORD, FOREST, HQ, LEVEL, MG_NEST, OBS_POST, PLAIN, PLAYER_SPAWN, ROAD, TRENCH, WATER, WIRE  # noqa: E402

HERE = Path(__file__).resolve().parent
W, H, SUB, CELL_M = base.W, base.H, base.SUB, base.CELL_M
DST = base.ROOT / "maps" / "hegu288"
# Grey of a mountain in mask.png (PlayArea.ROCK_GREY).
ROCK = 85

# Metres above the sea where level 1, 2 and 3 begin; the river lies at 200.
STEPS = [222, 262, 320]
CLIFF_SLOPE = 0.12
ZONE = [(135, 30), (150, 12), (200, 4), (240, 18), (264, 60), (262, 110), (276, 140), (288, 148), (288, 288), (166, 288), (162, 256), (150, 222), (125, 214),
        (95, 224), (50, 240), (0, 224), (0, 84), (24, 72), (50, 62), (78, 54), (102, 46)]
# (middle, name, value, home). Values keep both sides about equally far from
# what counts (tools/check_balance.gd): within 22 %, the ground gives no better.
POINTS = [
    ((118, 74), "北村", 5.0, "player"),
    ((152, 112), "坡上農莊", 3.5, "player"),
    ((238, 104), "東嶺", 2.0, "player"),
    ((206, 146), "北橋頭", 2.5, "player"),
    ((32, 102), "斷河大壩", 3.5, "none"),
    ((18, 126), "壩下村", 1.5, "none"),
    ((62, 190), "湖濱道", 2.0, "none"),
    ((124, 178), "湖岸鎮", 3.0, "none"),
    ((158, 204), "南岸岔口", 3.0, "none"),
    ((228, 184), "砂石湖", 4.0, "none"),
    ((268, 166), "東岸鎮", 1.5, "none"),
    ((191, 202), "南橋鎮", 5.0, "enemy"),
    ((262, 220), "河原驛", 4.0, "enemy"),
    ((244, 248), "石橋鎮", 1.5, "enemy"),
    ((176, 240), "南嶺農莊", 1.5, "enemy"),
]
BASES = [((166, 41), (160, 20, 16, 16), PLAYER_SPAWN), ((230, 270), (206, 268, 16, 18), ENEMY_SPAWN)]
NET = json.loads((HERE / "hegu288_roads.json").read_text(encoding="utf-8"))
FORDS = [(int(x), int(y)) for x, y, kind in NET["crossings"] if kind == "ford"]

# (model, x, y, w, h, quarter turn), wanted places.
LANDMARKS = [("hydro_c", 37, 112, 3, 3, 1), ("sifter_a", 222, 189, 2, 2, 0), ("kirk_c", 183, 205, 3, 3, 0), ("mill_b", 250, 242, 3, 2, 0)]
# The dam: its two ends on the banks (cells). It stands in the lake.
DAM = ((33.0, 90.0), (22.5, 111.0))
# How far its crest bows out into the lake (cells), as dam_p is modelled.
BOW = 3.0
# Mill pond with the old arched bridge over it.
POND = (254.5, 246.5, 3.6, 2.0)
PROPS = [("barrage_p", (119, 201), 2.0)]


def rock() -> np.ndarray:
    return np.asarray(Image.open(HERE / "hegu288_rock.png").convert("L")) > 127


def whole_zone() -> np.ndarray:
    im = Image.new("L", (W * SUB, H * SUB), 0)
    ImageDraw.Draw(im).polygon([(x * SUB, y * SUB) for x, y in ZONE], fill=255)
    return np.asarray(im)


def zone() -> np.ndarray:
    """The mask: 255 in play, ROCK on mountains, 0 outside."""
    soft = nd.gaussian_filter(np.kron(rock(), np.ones((SUB, SUB))), SUB * 0.6) > 0.5
    out = whole_zone().copy()
    out[soft & (out > 0)] = ROCK
    return out


def set_up() -> None:
    base.DST, base.POINTS, base.ROADS, base.LANDMARKS, base.PROPS = DST, POINTS, NET["roads"], LANDMARKS, PROPS
    base.FORT, base.EAST_HALF, base.fort = (-99, -99), {}, lambda: []


def dam_line(n: int = 60) -> list:
    """The crest from end to end (cells), bowed towards the lake."""
    (x0, y0), (x1, y1) = DAM
    d = math.dist(*DAM)
    ox, oy = -(y1 - y0) / d, (x1 - x0) / d
    if ox > 0:
        ox, oy = -ox, -oy
    return [(x0 + (x1 - x0) * t + ox * BOW * 4 * t * (1 - t), y0 + (y1 - y0) * t + oy * BOW * 4 * t * (1 - t)) for t in (k / n for k in range(n + 1))]


def flood_dam(c) -> None:
    """Water under the dam and before it, so that nobody walks through it."""
    yy, xx = np.mgrid[:H, :W] + 0.5
    near = np.min([np.hypot(xx - x, yy - y) for x, y in dam_line()], axis=0) < 1.4
    keep = np.any([(c.t == col).all(2) for col in (ROAD, (160, 82, 45))], axis=0)
    c.t[near & ~nd.binary_dilation(keep)] = WATER
    c.h[near] = LEVEL[0]


def thin_woods(c) -> None:
    """Mountains show their rock: woods on them only in loose stands."""
    noise = nd.gaussian_filter(np.random.default_rng(4).standard_normal((H, W)), 2.2)
    closed = nd.binary_dilation(rock(), iterations=1)
    c.t[closed & (c.t == FOREST).all(2) & (noise / noise.std() < 0.75)] = PLAIN
    c.t[closed & (c.t == (0, 0, 0)).all(2)] = PLAIN


def map_json(marks: list, roads: list) -> dict:
    d = base.map_json(marks, roads)
    d.update(id="hegu288", name="河谷（新）", districts=[{"x": 228, "y": 186, "r": 10, "kind": "industry"}, {"x": 191, "y": 200, "r": 12, "kind": "mid"}])
    return d


def main() -> None:
    country = raster.Country("edertal")
    base.zone = whole_zone
    roads = NET["roads"] + base.outer_roads(country)
    base.zone = zone
    country.shapes["road"] = [{"tag": "tertiary", "bridge": False, "outer": [r["line"]], "inner": []} for r in roads]
    c = raster.canvas(country, STEPS, CLIFF_SLOPE, CELL_M)
    country.shapes["road"] = []
    c.t = raster.canvas(country, STEPS, CLIFF_SLOPE, CELL_M).t
    x, y, rx, ry = POND
    yy, xx = np.mgrid[:H, :W] + 0.5
    pond = np.hypot((xx - x) / rx, (yy - y) / ry) < 1
    c.t[pond] = WATER
    for x, y in FORDS:
        c.disc(x + 0.5, y + 0.5, base.FORD_R, col=FORD, only=WATER)
    base.bridge(c, roads)
    flood_dam(c)
    hewan.H, hewan.W = H, W
    for (hx, hy), (sx, sy, sw, sh), _col in BASES:
        x0, y0, x1, y1 = min(hx, sx) - 2, min(hy, sy) - 2, max(hx + 4, sx + sw) + 2, max(hy + 5, sy + sh) + 2
        hewan.clear(c, x0, y0, x1 - x0, y1 - y0)
        # Room for the rest of the headquarters round the bunker.
        hewan.clear(c, hx - 8, hy - 9, 21, 24)
        x0, y0, x1, y1 = min(x0, hx - 8), min(y0, hy - 9), max(x1, hx + 13), max(y1, hy + 15)
        hewan.level_off(c, x0, y0, x1 - x0, y1 - y0)
        soften(c, x0, y0, x1, y1)
    base.pave(c, roads)
    for (hx, hy), (sx, sy, sw, sh), col in BASES:
        for y in range(sy, min(H, sy + sh)):
            for x in range(sx, sx + sw):
                if tuple(c.t[y, x]) in (PLAIN, ROAD):
                    c.t[y, x] = col
        c.rect(hx, hy, 4, 5, col=HQ)
    for (x, y), _name, _value, _home in POINTS:
        hewan.clear(c, x - 3, y - 3, 6, 6)
        hewan.level_off(c, x - 3, y - 3, 6, 6)
        c.rect(x - 2, y - 2, 4, 4, col=(255, 255, 0))
    base.climb(c)
    thin_woods(c)
    marks = base.settle_landmarks(c)
    for _m, x, y, w, h, _q in marks:
        hewan.clear(c, x - 3, y - 3, w + 6, h + 6)
    works(c)

    DST.mkdir(exist_ok=True)
    Image.fromarray(c.t).save(DST / "terrain.png")
    Image.fromarray(np.dstack([c.h] * 3)).save(DST / "height.png")
    Image.fromarray(c.w).save(DST / "works.png")
    Image.fromarray(np.dstack([zone()] * 3)).save(DST / "mask.png")
    rework.DST = DST
    objects = base.cover(c, country)
    rework.write_cover(objects)
    (DST / "map.json").write_text(base.dump(map_json(marks, roads)) + "\n", encoding="utf-8")
    print("wrote", DST, len(objects), "objects;", marks)
    if len(sys.argv) > 1:
        im = np.asarray(raster.preview(c, 5)).copy()
        im[np.kron(np.asarray(Image.fromarray(zone()).resize((W, H), Image.BOX)) < 60, np.ones((5, 5), bool))] //= 3
        im[np.kron(rock(), np.ones((5, 5), bool))] = im[np.kron(rock(), np.ones((5, 5), bool))] // 2 + np.array([50, 40, 35], np.uint8)
        Image.fromarray(im).save(sys.argv[1])


def soften(c, x0: int, y0: int, x1: int, y1: int) -> None:
    """Ramps all round the levelled ground of a base."""
    k = LEVEL.index(int(c.h[y0 + 1, x0 + 1]))
    ring = np.zeros((H, W), bool)
    ring[max(0, y0 - 2):y1 + 2, max(0, x0 - 2):x1 + 2] = True
    ring[max(0, y0):y1, max(0, x0):x1] = False
    for y, x in np.argwhere(ring):
        v = int(c.h[y, x])
        up = LEVEL.index(v) if v in LEVEL else base.RAMP.index(v)
        if up != k:
            c.h[y, x] = base.RAMP[max(1, up, k)]


def works(c) -> None:
    """Old lines of both sides over the crossings."""
    c.works_line([(196, 156), (206, 156)], TRENCH)
    c.works_line([(182, 188), (188, 188)], TRENCH)
    c.works_line([(140, 172), (140, 180)], TRENCH)
    c.works_line([(150, 194), (158, 194)], WIRE)
    for x, y, k in ((200, 158, MG_NEST), (186, 190, MG_NEST), (160, 116, OBS_POST), (180, 236, OBS_POST), (38, 104, MG_NEST)):
        if tuple(c.t[y, x]) == PLAIN:
            c.rect(x, y, 1, 1, work=k)


if __name__ == "__main__":
    set_up()
    if sys.argv[1:] == ["landmarks"]:
        base.landmarks()
        d = json.loads((DST / "map.json").read_text(encoding="utf-8"))
        (x0, y0), (x1, y1) = DAM
        d["props"] = [p for p in d["props"] if p["model"] != "dam_p"]
        d["props"].append({"x": (x0 + x1) / 2, "y": (y0 + y1) / 2, "model": "dam_p", "rot": round(math.degrees(math.atan2(y1 - y0, x1 - x0)), 1)})
        (DST / "map.json").write_text(base.dump(d) + "\n", encoding="utf-8")
    else:
        main()
