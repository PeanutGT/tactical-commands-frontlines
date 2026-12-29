"""Builds maps/heyi (合議城, 288x288 cells of 20 m): real country round
Poznań (Poland), 5.8 km square, with the battle zone Peanut drew across it.
The player comes from the railway town in the south-west, the enemy from the
works in the north-east; between them lie the old town, the fort on its hill,
the lock and the islands of the river.

From life (fetch.py): rivers, lake, woods, buildings, the roads outside it,
heights. Ours: the zone (mask.png), HQs and spawn zones, the points, every
road in the zone (heyi_roads.json, drawn by Peanut), seven fords, the fort's
walls and the other landmarks (make_landmarks.py). Names belong to the
game's own world (docs/world_story.md).

    python tools/real_map/make_heyi.py
    python tools/paint_ground.py heyi && python tools/shape_ways.py heyi
    (Godot import, save_roads.gd <folder> heyi)
    python tools/lay_town.py <folder>
    python tools/real_map/make_heyi.py landmarks
    python tools/lay_hedges.py heyi
    (Godot import)

"landmarks" stands the fort and the other landmarks on the ground kept free
for them; it can be run again at will.

Then the relief: tools/shape_relief.py heyi --tidy, and Godot import.

Shapes (c) OpenStreetMap contributors, ODbL 1.0; heights EU-DEM (Copernicus).
"""
from pathlib import Path
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import make_wide

# The canvas of the shared makers is as large as these say.
make_wide.W = make_wide.H = 288
import make_hegu_rework as rework  # noqa: E402
import make_hewan as hewan  # noqa: E402
import raster  # noqa: E402
from make_wide import (BRIDGE, BUILDING, ENEMY_SPAWN, FORD, FOREST, HQ, LEVEL, MG_NEST, OBS_POST, PLAIN,  # noqa: E402
                       PLAYER_SPAWN, RAMP, ROAD, TRENCH, WATER)

ROOT = Path(__file__).resolve().parent.parent.parent
DST = ROOT / "maps" / "heyi"
W = H = 288
CELL_M = 20.0
SUB = 4  # mask pixels per cell
CROPS, SOILS = (200, 220, 80), ((0, 130, 110), (200, 220, 80), (100, 50, 0), (240, 190, 160))

# Metres above the sea where level 1, 2 and 3 begin; the river lies at 54.
STEPS = [66, 77, 88]
CLIFF_SLOPE = 0.12

# Peanut's zone: the two lines across the map (cells), open to its edges.
LEFT = [(131, 0), (130, 25), (126, 53), (119, 72), (112, 84), (94, 96), (83, 104), (73, 120), (59, 149), (51, 168), (44, 193), (34, 216), (24, 232), (2, 251), (0, 252)]
RIGHT = [(288, 88), (284, 105), (276, 120), (258, 141), (245, 168), (241, 187), (232, 216), (215, 254), (204, 288)]
ZONE = [(131, 0), (288, 0)] + RIGHT + [(0, 288)] + LEFT[::-1]

# (middle, name, value, home).
POINTS = [
    ((75, 168), "西驛街", 2.5, "player"),
    ((129, 201), "舊議會街", 4.0, "player"),
    ((169, 252), "柳岸", 2.5, "player"),
    ((98, 236), "南驛", 1.5, "player"),
    ((133, 121), "指揮院舊堡", 4.0, "none"),
    ((183, 151), "河心洲", 3.0, "none"),
    ((180, 190), "鐘樓島", 4.0, "none"),
    ((112, 91), "觀星坡", 2.5, "none"),
    ((144, 152), "斷河水閘", 2.5, "none"),
    ((191, 212), "湖口", 2.5, "none"),
    ((107, 147), "堡下口", 2.0, "none"),
    ((156, 69), "北岡里", 2.0, "enemy"),
    ((223, 117), "葦灘", 2.5, "enemy"),
    ((228, 164), "東橋市", 4.0, "enemy"),
    ((250, 86), "齒輪廠區", 2.0, "enemy"),
]
# HQ block (4 x 5) and spawn zone (x, y, w, h).
BASES = [((63, 249), (43, 243, 16, 18), PLAYER_SPAWN), ((253, 50), (261, 43, 16, 18), ENEMY_SPAWN)]

# Every road in the zone as Peanut drew it (cells): main road, town street or
# dirt track. Outside it the real ones run on.
ROADS = json.loads((Path(__file__).resolve().parent / "heyi_roads.json").read_text(encoding="utf-8"))["roads"]
# Half the width of a main road, and how far an outer road reaches to join ours.
MAIN_HALF, JOIN = 0.95, 9.0
# The same on a bridge, which must be two cells wide at any slant.
DECK_HALF = 1.3
FORDS = [(192, 104), (196, 129), (152, 150), (166, 152), (169, 214), (178, 212), (146, 276)]
FORD_R = 4.2

# --- Landmarks -----------------------------------------------------------------
# The fort: middle, half the side of its walls (cells). Its ground lies a
# level above the hill; only the three gates have ramps.
FORT, HALF = (133, 121), 10


def fort() -> list:
    """Pieces of the fort: (model, x, y of the top left cell, w, h, quarter turn)."""
    x0, y0 = FORT[0] - HALF, FORT[1] - HALF
    far = 2 * HALF + 1
    out = [("bastion_c", x0 + far - 3, y0 + far - 3, 3, 3, 0), ("bastion_c", x0 + far - 3, y0, 3, 3, 1),
           ("bastion_c", x0, y0, 3, 3, 2), ("bastion_c", x0, y0 + far - 3, 3, 3, 3), ("keep_c", x0 + 13, y0 + 4, 3, 3, 0)]
    for u, name in ((3, "rampart_b"), (6, "gate_b"), (12, "gate_b"), (15, "rampart_b")):
        out += [(name, x0 + u, y0 + far - 2, 3, 2, 0), (name, x0 + u, y0, 3, 2, 2), (name, x0, y0 + u, 2, 3, 3),
                ("rampart_b", x0 + far - 2, y0 + u, 2, 3, 1)]
    out.append(("rampart_b", x0 + far - 2, y0 + 9, 2, 3, 1))
    return out


# (model, x, y, w, h, quarter turn), wanted places; moved to the nearest
# ground that is free when the map is made.
LANDMARKS = [
    ("lock_a", 146, 143, 2, 2, 0), ("belfry_c", 171, 196, 3, 3, 0), ("council_c", 116, 196, 3, 3, 0),
    ("gearhall_c", 258, 80, 6, 3, 0), ("terminus_c", 86, 229, 3, 3, 0), ("observatory_c", 119, 82, 3, 3, 0),
]
# The gear works is two buildings, wall to wall.
EAST_HALF = {"gearhall_c": "gearpower_c"}
# Scenery over the water: (model, middle, how far it reaches onto the
# banks, both ends together, in cells).
PROPS = [("weir_p", (156, 144), 2.0), ("bridge_p", (207, 89), 4.0)]


def zone() -> np.ndarray:
    im = Image.new("L", (W * SUB, H * SUB), 0)
    ImageDraw.Draw(im).polygon([(x * SUB, y * SUB) for x, y in ZONE], fill=255)
    return np.asarray(im)


def outer_roads(country) -> list:
    """The real roads outside the zone, joined to ours where they meet it."""
    play = np.asarray(Image.fromarray(zone()).resize((W, H), Image.BOX)) > 127
    out = []
    for s in country.shapes["road"]:
        if s["tag"] not in raster.ROAD_WIDTH:
            continue
        kind = "main" if raster.ROAD_WIDTH[s["tag"]] == 2 else "track"
        for line in s["outer"]:
            run = []
            for (x0, y0), (x1, y1) in zip(line, line[1:]):
                n = max(1, math.ceil(math.dist((x0, y0), (x1, y1))))
                for k in range(n + 1):
                    x, y = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n
                    if 0 <= x < W and 0 <= y < H and not play[int(y), int(x)]:
                        run.append([round(x, 1), round(y, 1)])
                    else:
                        if len(run) > 1:
                            out.append({"kind": kind, "line": run})
                        run = []
            if len(run) > 1:
                out.append({"kind": kind, "line": run})
    # Our main roads run on to the nearest real one.
    spots = [p for r in out if r["kind"] == "main" for p in r["line"]]
    links = []
    for r in ROADS:
        for e in (r["line"][0], r["line"][-1]):
            x, y = int(e[0]), int(e[1])
            if r["kind"] == "main" and 0 <= x < W and 0 <= y < H and not play[y, x] and spots:
                p = min(spots, key=lambda q: math.dist(q, e))
                if math.dist(p, e) < JOIN:
                    links.append({"kind": "main", "line": [e, p]})
    return out + links


def cells_of(road: dict, half: float = MAIN_HALF) -> list:
    """Cells of a road: two wide for a main road, else one."""
    line = road["line"]
    cells = dict.fromkeys(raster.trace(line, 1))
    if road["kind"] == "main":
        for (x0, y0), (x1, y1) in zip(line, line[1:]):
            dx, dy = x1 - x0, y1 - y0
            for y in range(int(min(y0, y1)) - 2, int(max(y0, y1)) + 3):
                for x in range(int(min(x0, x1)) - 2, int(max(x0, x1)) + 3):
                    t = min(1, max(0, ((x + .5 - x0) * dx + (y + .5 - y0) * dy) / max(dx * dx + dy * dy, 1e-6)))
                    if math.dist((x + .5, y + .5), (x0 + dx * t, y0 + dy * t)) <= half:
                        cells[x, y] = None
    return [(x, y) for x, y in cells if 0 <= x < W and 0 <= y < H]


def pave(c, roads: list) -> None:
    for r in roads:
        for x, y in cells_of(r):
            if tuple(c.t[y, x]) in (PLAIN, FOREST, BUILDING):
                c.t[y, x] = ROAD


def climb(c) -> None:
    """Ramps where one of our roads goes up a level, but for the fort's own."""
    was = c.h.copy()
    for r in ROADS:
        for x, y in cells_of(r):
            if max(abs(x - FORT[0]), abs(y - FORT[1])) <= HALF + 2:
                continue
            v = int(was[y, x])
            k = LEVEL.index(v) if v in LEVEL else 0
            around = np.s_[max(0, y - 2):y + 3, max(0, x - 2):x + 3]
            if k > 0 and np.isin(was[around], LEVEL[:k]).any():
                part = c.h[max(0, y - 1):y + 2, max(0, x - 1):x + 2]
                part[part == LEVEL[k]] = RAMP[k]


def fort_hill(c) -> None:
    """The fort's ground: a level above the hill, steep but for the gates."""
    (fx, fy), r = FORT, HALF + 2
    k = LEVEL.index(int(c.h[fy, fx]))
    k = min(k, 2)
    c.h[fy - r - 4:fy + r + 5, fx - r - 4:fx + r + 5] = LEVEL[k]
    c.h[fy - r:fy + r + 1, fx - r:fx + r + 1] = LEVEL[k + 1]
    for y0, x0 in ((fy - r, fx - 2), (fy + r - 1, fx - 2)):
        c.h[y0:y0 + 2, x0:x0 + 5] = RAMP[k + 1]
    c.h[fy - 2:fy + 3, fx - r:fx - r + 2] = RAMP[k + 1]


def kept_free(c, x: int, y: int, w: int, h: int, edge: int) -> bool:
    part = c.t[y - edge:y + h + edge, x - edge:x + w + edge]
    return not any((part == col).all(2).any() for col in (WATER, ROAD, BRIDGE, FORD, HQ, (255, 255, 0), PLAYER_SPAWN, ENEMY_SPAWN))


def settle_landmarks(c) -> list:
    """Where each landmark finds room, nearest to where it is wanted."""
    out = []
    for model, x, y, w, h, q in LANDMARKS:
        spots = sorted(((dx * dx + dy * dy, x + dx, y + dy) for dx in range(-14, 15) for dy in range(-14, 15)))
        for _d, a, b in spots:
            if kept_free(c, a, b, w, h, 1) and len(np.unique(c.h[b - 1:b + h + 1, a - 1:a + w + 1])) == 1:
                if model in EAST_HALF:
                    out += [(model, a, b, w // 2, h, q), (EAST_HALF[model], a + w // 2, b, w // 2, h, q)]
                else:
                    out.append((model, a, b, w, h, q))
                break
        else:
            sys.exit(f"no room for {model}")
    return out


def across(t, at: tuple) -> tuple:
    """Middle of the water near `at` and how the shortest way over it runs
    (degrees from the x axis, clockwise)."""
    wet = (t == WATER).all(2)
    far = nd.distance_transform_edt(wet)
    y0, x0 = max(0, at[1] - 4), max(0, at[0] - 4)
    part = far[y0:at[1] + 5, x0:at[0] + 5]
    y, x = np.unravel_index(part.argmax(), part.shape)
    x, y = x + x0 + 0.5, y + y0 + 0.5

    def width(deg: float) -> float:
        dx, dy = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        n = 0
        for s in (-1, 1):
            t = 0.0
            while t < 15 and 0 <= y + s * dy * t < H and 0 <= x + s * dx * t < W and wet[int(y + s * dy * t), int(x + s * dx * t)]:
                t += 0.25
            n += t
        return n

    # The middle one of the ways that are about the shortest.
    wide = {a: width(a) for a in range(-90, 90, 5)}
    deg = min(wide, key=lambda a: sum(wide[(a + k * 5 + 90) % 180 - 90] for k in range(-3, 4)))
    return x, y, deg, wide[deg]


def props(t) -> list:
    out = []
    for model, at, banks in PROPS:
        x, y, deg, wide = across(t, at)
        print(" ", model, "over", round(x, 1), round(y, 1), "heading", deg, "water", wide)
        out.append({"x": round(float(x), 1), "y": round(float(y), 1), "model": model, "rot": deg, "length": round(wide + banks, 1)})
    return out


def bridge(c, roads: list) -> None:
    """Paves the roads, with a bridge where one crosses water from bank to
    bank; a road that only touches the water runs on along its bank."""
    wet = (c.t == WATER).all(2)
    on = np.zeros((H, W), bool)
    for r in roads:
        for x, y in cells_of(r):
            on[y, x] = True
        for x, y in cells_of(r, DECK_HALF):
            on[y, x] |= wet[y, x]
            if r["kind"] != "main" and wet[y, x] and x + 1 < W and wet[y, x + 1]:
                on[y, x + 1] = True
    label, n = nd.label(on & wet, np.ones((3, 3)))
    for k in range(1, n + 1):
        one = label == k
        banks = nd.label(wet & ~one & nd.binary_dilation(one, iterations=2), np.ones((3, 3)))[1]
        c.t[one] = BRIDGE if banks >= 2 else ROAD
        ys, xs = np.nonzero(one)
        print("  bridge" if banks >= 2 else "  bank", int(xs.mean()), int(ys.mean()), one.sum(), "cells")
    pave(c, roads)


def cover(c, country) -> list:
    play = nd.binary_erosion(np.asarray(Image.fromarray(zone()).resize((W, H), Image.BOX)) > 127, iterations=1)
    hewan.POINTS = [((x - 2, y - 2), n, v, o) for (x, y), n, v, o in POINTS]
    hewan.SEED = 23
    hewan.TRENCHES = []
    objects = hewan.cover(c, country)

    def there(o: dict) -> bool:
        x, y = int(o["x"] // CELL_M), int(o["y"] // CELL_M)
        return 0 <= x < W and 0 <= y < H and bool(play[y, x])

    return [o for o in objects if there(o)]


def dump(d: dict) -> str:
    """JSON with each road and each lot on one line."""
    lists = [k for k in ("roads", "lots") if d.get(k)]
    text = json.dumps({**d, **{k: [] for k in lists}}, ensure_ascii=False, indent=2)
    for k in lists:
        text = text.replace(f'"{k}": []', f'"{k}": [\n' + ",\n".join("    " + json.dumps(r) for r in d[k]) + "\n  ]")
    return text


def map_json(marks: list, roads: list) -> dict:
    d = json.loads((ROOT / "maps" / "hewan" / "map.json").read_text(encoding="utf-8"))
    d.update(id="heyi", name="合議城")
    d["files"]["mask"] = "mask.png"
    d["files"]["relief"] = "relief.png"
    d["points"] = [{"x": x, "y": y, "name": name, "value": value, "home": home} for (x, y), name, value, home in POINTS]
    d["districts"] = [{"x": 253, "y": 82, "r": 22, "kind": "industry"}, {"x": 129, "y": 201, "r": 14, "kind": "mid"}]
    d["roads"] = roads
    d.pop("props", None)
    d["buildings"] = [{"x": x, "y": y, "model": m, "turn": q} for m, x, y, _w, _h, q in fort() + marks]
    return d


def main() -> None:
    country = raster.Country("poznan")
    # The hill under the fort is made even before its levels are cut.
    fx, fy = FORT
    yy, xx = np.mgrid[:H, :W]
    r = np.maximum(abs(xx - fx), abs(yy - fy))
    even = np.clip((22 - r) / 6, 0, 1)
    country.z = country.z * (1 - even) + (STEPS[0] + STEPS[1]) / 2 * even
    # Heights are cut with the roads in place, the ground without them.
    roads = ROADS + outer_roads(country)
    country.shapes["road"] = [{"tag": "tertiary", "bridge": False, "outer": [r["line"]], "inner": []} for r in roads]
    c = raster.canvas(country, STEPS, CLIFF_SLOPE, CELL_M)
    country.shapes["road"] = []
    c.t = raster.canvas(country, STEPS, CLIFF_SLOPE, CELL_M).t
    for x, y in FORDS:
        c.disc(x + 0.5, y + 0.5, FORD_R, col=FORD, only=WATER)
    bridge(c, roads)
    for (hx, hy), (sx, sy, sw, sh), col in BASES:
        x0, y0, x1, y1 = min(hx, sx) - 2, min(hy, sy) - 2, max(hx + 4, sx + sw) + 2, max(hy + 5, sy + sh) + 2
        hewan.H, hewan.W = H, W
        hewan.clear(c, x0, y0, x1 - x0, y1 - y0)
        # Room for the rest of the headquarters round the bunker.
        hewan.clear(c, hx - 8, hy - 9, 21, 24)
        hewan.level_off(c, x0, y0, x1 - x0, y1 - y0)
    hewan.clear(c, fx - HALF - 3, fy - HALF - 3, 2 * HALF + 7, 2 * HALF + 7)
    fort_hill(c)
    pave(c, roads)
    for (hx, hy), (sx, sy, sw, sh), col in BASES:
        for y in range(sy, sy + sh):
            for x in range(sx, sx + sw):
                if tuple(c.t[y, x]) in (PLAIN, ROAD):
                    c.t[y, x] = col
        c.rect(hx, hy, 4, 5, col=HQ)
    for (x, y), _name, _value, _home in POINTS:
        hewan.clear(c, x - 3, y - 3, 6, 6)
        hewan.level_off(c, x - 3, y - 3, 6, 6)
        c.rect(x - 2, y - 2, 4, 4, col=(255, 255, 0))
    climb(c)
    marks = settle_landmarks(c)
    for _m, x, y, w, h, _q in marks:
        hewan.clear(c, x - 3, y - 3, w + 6, h + 6)
    c.rect(FORT[0] + 6, FORT[1] - 5, 1, 1, work=OBS_POST)
    for x, y in ((127, 129), (139, 129), (126, 114)):
        c.rect(x, y, 1, 1, work=MG_NEST)
    c.works_line([(214, 110), (214, 124)], TRENCH)
    c.works_line([(121, 206), (134, 208)], TRENCH)

    DST.mkdir(exist_ok=True)
    Image.fromarray(c.t).save(DST / "terrain.png")
    Image.fromarray(np.dstack([c.h] * 3)).save(DST / "height.png")
    Image.fromarray(c.w).save(DST / "works.png")
    Image.fromarray(np.dstack([zone()] * 3)).save(DST / "mask.png")
    rework.DST = DST
    objects = cover(c, country)
    rework.write_cover(objects)
    (DST / "map.json").write_text(dump(map_json(marks, roads)) + "\n", encoding="utf-8")
    print("wrote", DST, len(objects), "objects;", marks)


def landmarks() -> None:
    """Stands the fort and the landmarks map.json names on their ground."""
    d = json.loads((DST / "map.json").read_text(encoding="utf-8"))
    t = np.array(Image.open(DST / "terrain.png").convert("RGB"))
    size = {m: (w // 2 if m in EAST_HALF else w, h) for m, _x, _y, w, h, _q in LANDMARKS}
    size.update({east: size[west] for west, east in EAST_HALF.items()})
    pieces = fort() + [(b["model"], b["x"], b["y"], *size[b["model"]], b["turn"]) for b in d["buildings"] if b["model"] in size]
    taken = np.zeros((H, W), bool)
    for model, x, y, w, h, _q in pieces:
        ring = t[y - 1:y + h + 1, x - 1:x + w + 1]
        ring[np.any([(ring == s).all(2) for s in SOILS], axis=0)] = PLAIN
        plot = t[y:y + h, x:x + w]
        if not np.any([(plot == s).all(2) for s in (PLAIN, BUILDING)], axis=0).all():
            sys.exit(f"{model} at {x},{y}: no room")
        plot[:] = BUILDING
        taken[y:y + h, x:x + w] = True
    Image.fromarray(t).save(DST / "terrain.png")
    # What tools/heyi_sites.py laid out has no length and stays.
    d["props"] = props(t) + [p for p in d.get("props", []) if "length" not in p]
    (DST / "map.json").write_text(dump(d) + "\n", encoding="utf-8")
    path = DST / "cover.json"
    objects = json.loads(path.read_text(encoding="utf-8"))["objects"]

    def stays(o: dict) -> bool:
        x, y = int(o["x"] // CELL_M), int(o["y"] // CELL_M)
        return 0 <= x < W and 0 <= y < H and not taken[y, x]

    kept = [o for o in objects if stays(o)]
    from lay_hedges import write_cover
    write_cover(path, kept)
    print(len(pieces), "pieces;", len(objects) - len(kept), "objects gave way")


if __name__ == "__main__":
    landmarks() if sys.argv[1:] == ["landmarks"] else main()
