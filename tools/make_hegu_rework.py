"""Builds maps/hegu (河谷, 384x128 cells of 20 m) for map format v3, as laid
out in docs/hegu_rework.md (task 9). Replaces the point-symmetric Phase 2
layout that tools/make_wide.py drew.

Hourglass: the playable mask (5 m pixels) is wide at both spawn ends and
pinched twice in the middle, at the river line (x 148) and at the central
highland (x 236), with a wider open field between the two necks. Five belts
from west to east:

  1  west terrace: player spawn, HQ and the rear supply depot village
  2  west bank: main town, north village, south farm (dense cover)
  3  river line (neck 1): main bridge on the trunk road, north bridge on the
     west side road, one ford in the south; bridgehead points on both banks
  4  centre field and highland (neck 2): crossroads hamlet in the open,
     the highland's west knoll and north crest, woods on the high ground
  5  east bank villages: main town, south village, north hamlet, the rear
     depot village, then the east terrace with the enemy spawn and HQ

Even but not mirrored: each side has a short trunk road that is easy to cut
(the west's over the main bridge, the east's through the highland's main
pass) and a longer, safer side road (the west's over the north bridge, the
east's through the highland's south pass and woods). tools/check_balance.gd
measures both sides' walking and supply distance to every point.

Writes terrain.png, height.png, works.png, mask.png, cover.json and
map.json. Cover objects come from a seeded random generator and are then
arranged by dress_hegu.py, so the same script always writes the same file.

    python tools/make_hegu_rework.py
"""
from pathlib import Path
import json
import math
import random

import numpy as np
from PIL import Image

from make_wide import (BRIDGE, BUILDING, ENEMY_SPAWN, FARM, FOREST, FORD, H, HQ, LEVEL,
                       MG_NEST, OBS_POST, PLAIN, PLAYER_SPAWN, POI, RAMP, ROAD, SMALL_VILLAGE,
                       TOWN, TRENCH, W, WATER, WIRE, Canvas, mound, plateau, ramp_out, town)

ROOT = Path(__file__).resolve().parent.parent
DST = ROOT / "maps" / "hegu"

TILE_M = 20
TACTICAL_M = 5
SUB = TILE_M // TACTICAL_M  # mask pixels per terrain cell
SEED = 9

RIVER_X = 148  # neck 1
HIGH_X = 236   # neck 2

# Hourglass mask: (cell x, half width in cells) and (cell x, centre y),
# eased between keys with a cosine.
HALF_WIDTH = [(0, 60), (56, 60), (148, 26), (192, 40), (236, 26), (328, 60), (383, 60)]
CENTRE_Y = [(0, 64), (148, 62), (192, 64), (236, 66), (383, 64)]

# Points: (top-left cell of the 4x4 point, name, value, home). Values are
# starting values: bridgeheads and high ground 4, towns and depots 2.5,
# flank points 1.5. Each half holds 13.
POINTS = [
    ((50, 57), "西岸補給站", 2.5, "player"),
    ((95, 67), "西岸主鎮", 2.5, "player"),
    ((103, 35), "北村", 2.5, "player"),
    ((111, 91), "南農莊", 1.5, "player"),
    ((138, 60), "西橋頭", 4.0, "player"),
    ((160, 64), "東橋頭鎮", 4.0, "none"),
    ((190, 62), "中央十字路", 2.5, "none"),
    ((220, 44), "高地西丘", 4.0, "none"),
    ((237, 51), "北稜", 4.0, "enemy"),
    ((288, 58), "東岸主鎮", 2.5, "enemy"),
    ((281, 93), "南村", 2.5, "enemy"),
    ((275, 37), "北莊", 1.5, "enemy"),
    ((333, 68), "東岸補給站", 2.5, "enemy"),
]
POINT_VALUE_RADIUS_M = 100


def ease(keys, x: float) -> float:
    for (x0, v0), (x1, v1) in zip(keys, keys[1:]):
        if x0 <= x <= x1:
            t = (x - x0) / (x1 - x0)
            return v0 + (v1 - v0) * (1.0 - math.cos(math.pi * t)) / 2.0
    return keys[-1][1]


def in_mask(x: float, y: float) -> bool:
    """Whether the point (cells, fractional) is inside the hourglass."""
    return abs(y - ease(CENTRE_Y, x)) <= ease(HALF_WIDTH, x)


def river_x(y: float) -> float:
    return RIVER_X + 2.5 * math.sin((y + 0.5) / H * 2.0 * math.pi * 1.5)


def heights(c: Canvas) -> None:
    # Terraces at both ends (belts 1 and 5).
    plateau(c, 0, 36, 30, 56, 1, cut=6)
    ramp_out(c, 30, 58, 1, 13, 1, 0, 1)     # east face, trunk road
    ramp_out(c, 14, 35, 6, 1, 0, -1, 1)     # north face, west side road
    ramp_out(c, 14, 92, 6, 1, 0, 1, 1)      # south face
    plateau(c, 354, 36, 30, 56, 1, cut=6)
    ramp_out(c, 353, 58, 1, 13, -1, 0, 1)   # west face, trunk road
    ramp_out(c, 364, 35, 6, 1, 0, -1, 1)    # north face
    ramp_out(c, 364, 92, 6, 1, 0, 1, 1)     # south face, east side road

    # Central highland (belt 4): a level-1 platform with two level-2 crests;
    # the main pass and the south pass cross it at level 1.
    plateau(c, 220, 30, 34, 66, 1, cut=6)
    for y0, rows in [(42, 8), (58, 13), (84, 8)]:
        ramp_out(c, 219, y0, 1, rows, -1, 0, 1)   # west face: knoll, main pass, south pass
    for y0, rows in [(58, 13), (84, 8)]:
        ramp_out(c, 254, y0, 1, rows, 1, 0, 1)    # east face: main pass, south pass
    plateau(c, 228, 30, 20, 28, 2, cut=4)         # north crest, y 30-57
    ramp_out(c, 234, 58, 6, 1, 0, 1, 2, bottom=1)  # down into the main pass
    ramp_out(c, 248, 44, 1, 6, 1, 0, 2, bottom=1)  # east side, toward the north hamlet
    plateau(c, 230, 73, 16, 9, 2, cut=2)          # south crest, y 73-81
    ramp_out(c, 235, 72, 6, 1, 0, -1, 2, bottom=1)
    ramp_out(c, 235, 82, 6, 1, 0, 1, 2, bottom=1)

    # Small rises in the bank belts and the centre field.
    for cx, cy, r in [(78, 42, 5), (124, 84, 4), (176, 40, 4), (204, 92, 4),
                      (306, 86, 5), (266, 48, 4)]:
        mound(c, cx, cy, r)


def river(c: Canvas) -> None:
    for y in range(H):
        x0 = river_x(y)
        for x in range(int(x0) - 4, int(x0) + 5):
            if abs(x + 0.5 - x0) <= 2.2 and c.inside(x, y):
                c.t[y, x] = WATER
    c.disc(river_x(82) + 0.5, 82.5, 2.8, col=FORD, only=WATER)
    # Reeds and scrub on both banks, open at the crossings.
    for y in range(H):
        if any(abs(y - g) <= 4 for g in (44, 64, 82)):
            continue
        for side in (-3.8, 3.4):
            x = int(river_x(y) + side)
            if c.inside(x, y) and tuple(c.t[y, x]) == PLAIN and y % 6 not in (0, 1):
                c.t[y, x] = FOREST


def woods(c: Canvas) -> None:
    # Belt 1/5: shelter woods on the terraces' flanks.
    for i, (fx, fy, rx, ry) in enumerate([
            (20, 20, 8, 6), (22, 108, 8, 6), (362, 20, 8, 6), (362, 108, 8, 6),
            # belt 2: woods between the west bank villages
            (72, 26, 7, 5), (70, 100, 7, 6), (124, 46, 5, 4), (84, 84, 5, 4),
            # belt 4: the highland woods and the centre field's copses
            (232, 66, 3, 2), (244, 88, 7, 4), (226, 86, 4, 3), (250, 36, 4, 5),
            (182, 82, 4, 3), (200, 44, 3, 3),
            # belt 5: woods between the east villages
            (312, 26, 7, 6), (314, 102, 7, 5), (262, 78, 5, 4), (300, 44, 5, 4)]):
        c.blob(fx, fy, rx, ry, FOREST, i + 5)
    for i, (fx, fy) in enumerate([
            (40, 44), (40, 84), (344, 44), (344, 84), (60, 50), (60, 78), (324, 50),
            (326, 78), (116, 70), (128, 32), (268, 60), (256, 30), (174, 58),
            (212, 72), (238, 40), (242, 52)]):
        c.blob(fx, fy, 2.5 + (i % 3) * 0.7, 2.0 + (i % 2) * 0.8, FOREST, i + 30)
    # Hedgerows between fields, with gaps for the tracks.
    c.line([(82, 52), (84, 76)], FOREST, 1, gaps=[(83, 64, 3)])
    c.line([(300, 52), (302, 76)], FOREST, 1, gaps=[(301, 64, 3)])
    c.line([(118, 30), (118, 50)], FOREST, 1, gaps=[(118, 40, 2)])
    c.line([(270, 78), (270, 98)], FOREST, 1, gaps=[(270, 88, 2)])


def roads(c: Canvas) -> None:
    # Trunk: both terraces, the main bridge and the highland's main pass.
    c.road([(16, 63), (40, 63), (52, 63), (96, 64), (140, 63), (river_x(64), 64),
            (162, 65), (192, 64), (218, 64), (236, 64), (256, 64), (290, 64),
            (334, 65), (367, 64)], 2)
    # West side road: north off the terrace, along the north fields, over the
    # north bridge into the centre field.
    c.road([(16, 36), (16, 22), (40, 18), (72, 20), (104, 26), (126, 36), (140, 44),
            (river_x(44), 44), (156, 44), (170, 46), (190, 52), (192, 62)], 2)
    # East side road: south off the terrace, along the south fields, through
    # the highland's south pass into the centre field.
    c.road([(367, 92), (367, 106), (340, 110), (312, 108), (284, 104), (262, 96),
            (254, 88), (236, 88), (220, 88), (204, 84), (194, 80), (192, 66)], 2)
    # Tracks to the villages and between the roads.
    c.road([(52, 20), (52, 63), (60, 96), (112, 94)], 1)
    c.road([(96, 64), (104, 40), (104, 26)], 1)
    c.road([(96, 64), (112, 92)], 1)
    c.road([(140, 63), (141, 78), (river_x(82) - 2, 82)], 1)
    c.road([(river_x(82) + 2, 82), (162, 66)], 1)
    c.road([(162, 65), (164, 48)], 1)
    c.road([(334, 65), (332, 108)], 1)
    c.road([(290, 64), (283, 92), (284, 104)], 1)
    c.road([(290, 64), (277, 40), (280, 24)], 1)
    c.road([(256, 64), (262, 50), (277, 40)], 1)
    c.road([(236, 64), (237, 58), (238, 54)], 1)  # up onto the north crest
    c.road([(222, 46), (219, 47), (200, 50)], 1)  # knoll to the centre field


def towns(c: Canvas) -> None:
    town(c, 52, 63, SMALL_VILLAGE)    # west depot
    town(c, 96, 64, TOWN)             # west main town
    town(c, 104, 40, SMALL_VILLAGE)   # north village
    town(c, 112, 92, FARM)            # south farm
    town(c, 140, 62, [(-4, -6), (3, -6), (-4, 4)])   # west bridgehead hamlet
    town(c, 164, 66, TOWN)            # east bridgehead town
    town(c, 192, 64, [(-7, -6), (4, -6), (-7, 4), (4, 4)])  # crossroads hamlet
    town(c, 290, 64, TOWN)            # east main town
    town(c, 282, 90, SMALL_VILLAGE)   # south village
    town(c, 276, 38, FARM)            # north hamlet
    town(c, 334, 65, SMALL_VILLAGE)   # east depot
    town(c, 248, 60, [(2, 3)])        # a house in the main pass


def points_and_bases(c: Canvas) -> None:
    for (px, py), _name, _value, _home in POINTS:
        c.rect(px, py, 4, 4, col=POI)
    c.rect(2, 48, 18, 32, col=PLAYER_SPAWN)
    c.rect(20, 61, 4, 5, col=HQ)
    c.rect(364, 48, 18, 32, col=ENEMY_SPAWN)
    c.rect(360, 62, 4, 5, col=HQ)


def works(c: Canvas) -> None:
    # West bank line, facing the river.
    c.works_line([(141, 48), (141, 58)], TRENCH)
    c.works_line([(142, 69), (142, 79)], TRENCH)
    c.works_line([(143, 84), (144, 89)], WIRE)
    c.rect(139, 68, 1, 1, work=MG_NEST)
    # Highland west face, facing the centre field.
    c.works_line([(223, 50), (223, 57)], TRENCH)
    c.works_line([(223, 71), (223, 82)], TRENCH)
    c.works_line([(229, 42), (229, 56)], TRENCH)
    c.works_line([(214, 56), (214, 72)], WIRE)
    c.rect(232, 63, 1, 1, work=MG_NEST)
    c.rect(242, 40, 1, 1, work=OBS_POST)


def mask_image() -> Image.Image:
    px = np.zeros((H * SUB, W * SUB), np.uint8)
    for y in range(H * SUB):
        for x in range(W * SUB):
            if in_mask((x + 0.5) / SUB, (y + 0.5) / SUB):
                px[y, x] = 255
    return Image.fromarray(px, "L")


# ---------------------------------------------------------------- cover --

def free(c: Canvas, x: float, y: float) -> bool:
    """A cover object may stand here: its 5 m mask pixel (at the whole metre
    it is written to) is in play, and it is not in water or a house."""
    mx, my = round(x * TILE_M), round(y * TILE_M)
    px, py = mx // TACTICAL_M, my // TACTICAL_M
    cx, cy = mx // TILE_M, my // TILE_M
    return (c.inside(cx, cy) and in_mask((px + 0.5) / SUB, (py + 0.5) / SUB)
            and tuple(c.t[cy, cx]) not in (WATER, BUILDING, BRIDGE, HQ))


def obj(kind: str, x_cells: float, y_cells: float, rot: float = 0.0, length=None) -> dict:
    d = {"kind": kind, "x": round(x_cells * TILE_M), "y": round(y_cells * TILE_M),
         "rot": int(rot) % 180}
    if length is not None:
        d["length"] = length
    return d


def scatter(c: Canvas, rng: random.Random, out: list, cx: float, cy: float, r: float,
            n: int, kinds) -> None:
    """`n` pieces of `kinds` round (cx, cy) within `r` cells, on free ground."""
    placed = 0
    tries = 0
    while placed < n and tries < n * 40:
        tries += 1
        a = rng.random() * 2.0 * math.pi
        d = r * math.sqrt(rng.random())
        x, y = cx + d * math.cos(a), cy + d * math.sin(a)
        if free(c, x, y):
            out.append(obj(rng.choice(kinds), x, y, rng.choice(range(0, 180, 15))))
            placed += 1


def bank_line(c: Canvas, out: list, kind: str, side: float, y0: int, y1: int, step: float) -> None:
    """A line of `kind` along one river bank (side < 0: west)."""
    y = float(y0)
    while y <= y1:
        x = river_x(y) + side
        if free(c, x, y):
            out.append(obj(kind, x, y, 90))
        y += step


def cover(c: Canvas) -> list:
    rng = random.Random(SEED)
    out: list = []
    ruins = ["ruin", "low_wall", "low_wall"]
    # Villages: 20-40 ruins and low walls each (belts 1, 2, 4, 5).
    for cx, cy, r, n in [
            (52, 63, 9, 26), (96, 64, 14, 36), (104, 40, 9, 26), (112, 92, 8, 20),
            (140, 62, 7, 20), (164, 66, 13, 32), (192, 64, 8, 20),
            (290, 64, 14, 36), (282, 90, 9, 26), (276, 38, 8, 20), (334, 65, 9, 26)]:
        scatter(c, rng, out, cx + 0.5, cy + 0.5, r, n, ruins)
    # River banks: sandbags and trenches along both banks near the crossings.
    for y0, y1 in [(38, 50), (56, 72), (76, 88)]:
        bank_line(c, out, "sandbag", -5.0, y0, y1, 1.6)
        bank_line(c, out, "sandbag", 4.6, y0, y1, 1.8)
        bank_line(c, out, "trench", -7.0, y0 + 2, y1 - 2, 3.0)
    # Highland: trenches on the west face and sandbags at the passes.
    for y in range(44, 86, 3):
        if free(c, 225.5, y):
            out.append(obj("trench", 225.5, y + 0.5, 90))
    for x0, y0 in [(232, 60), (240, 61), (248, 66), (232, 86), (244, 90)]:
        scatter(c, rng, out, x0, y0, 3, 4, ["sandbag"])
    # Woods and hedgerows: hedges and fallen logs at the edges of the woods.
    for y in range(H):
        for x in range(W):
            if tuple(c.t[y, x]) != FOREST or not in_mask(x + 0.5, y + 0.5):
                continue
            edge = any(c.inside(x + dx, y + dy) and tuple(c.t[y + dy, x + dx]) == PLAIN
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge and rng.random() < 0.09:
                log = rng.random() < 0.4
                out.append(obj("hedge", x + rng.random(), y + rng.random(),
                               rng.choice(range(0, 180, 15)), 6 if log else None))
    # Field hedgerows in the bank belts; the centre field and the slopes in
    # front of the highland stay open (killing zones).
    for x0, y0, x1, y1 in [(60, 30, 60, 46), (66, 80, 66, 96), (124, 52, 124, 58),
                           (126, 70, 126, 78), (320, 30, 320, 46), (318, 80, 318, 96),
                           (262, 52, 262, 58), (264, 70, 264, 76), (170, 74, 178, 74),
                           (206, 36, 212, 40)]:
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / 0.75))
        rot = math.degrees(math.atan2(y1 - y0, x1 - x0))
        for k in range(n + 1):
            x = x0 + (x1 - x0) * k / n
            y = y0 + (y1 - y0) * k / n
            if free(c, x + 0.5, y + 0.5):
                out.append(obj("hedge", x + 0.5, y + 0.5, rot))
    field_clutter(c, rng, out)
    return out


def density(x: float, y: float) -> float:
    """Chance that a 40 m block of ground gets field clutter (hedges, walls,
    logs): thick in the village belts, thinner in the centre field, almost
    none on the killing ground in front of the highland and in its main pass."""
    if 198 <= x < 220 or (220 <= x < 256 and 58 <= y < 72):
        return 0.03
    if 128 <= x < 137 or 152 <= x < 158:
        return 0.35  # river approaches
    if x < 40 or x >= 344:
        return 0.3   # terraces behind the lines
    if 165 <= x < 198:
        return 0.5   # centre field
    return 0.95


def near(c: Canvas, x: int, y: int, col, r: int) -> bool:
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if c.inside(x + dx, y + dy) and tuple(c.t[y + dy, x + dx]) == col:
                return True
    return False


def field_clutter(c: Canvas, rng: random.Random, out: list) -> None:
    """Small cover over the fields, block by block (2x2 cells), so most
    ground in the belts has something within 10 m to drop behind."""
    for by in range(0, H, 2):
        for bx in range(0, W, 2):
            if not in_mask(bx + 1, by + 1) or rng.random() >= density(bx + 1, by + 1):
                continue
            for _ in range(3 if rng.random() < 0.25 else 2):
                x = bx + rng.random() * 2
                y = by + rng.random() * 2
                if not free(c, x, y):
                    continue
                rot = rng.choice(range(0, 180, 15))
                if near(c, int(x), int(y), FOREST, 2):
                    out.append(obj("hedge", x, y, rot, rng.choice([6, 6, 12])))
                elif near(c, int(x), int(y), BUILDING, 3):
                    out.append(obj(rng.choice(["low_wall", "low_wall", "ruin"]), x, y, rot))
                else:
                    k = rng.random()
                    if k < 0.6:
                        out.append(obj("hedge", x, y, rot, rng.choice([15, 20, 30])))
                    elif k < 0.9:
                        out.append(obj("low_wall", x, y, rot, rng.choice([8, 10, 14])))
                    else:
                        out.append(obj("ruin", x, y, rot))


def map_json() -> dict:
    return {
        "version": 3,
        "id": "hegu",
        "name": "河谷",
        "files": {"terrain": "terrain.png", "height": "height.png", "works": "works.png",
                  "mask": "mask.png", "cover": "cover.json"},
        "cliffs": "ramps",
        "tileM": TILE_M,
        "tacticalM": TACTICAL_M,
        "coarseM": 40,
        "weightCap": 40,
        "deckSize": 8,
        "handSize": 4,
        "startSupply": 5,
        "supplyCap": 10,
        "timeLimitSec": 1200,
        "startPoints": 2,
        "pointValueRadiusM": POINT_VALUE_RADIUS_M,
        "points": [{"x": px + 2, "y": py + 2, "name": name, "value": value, "home": home}
                   for (px, py), name, value, home in POINTS],
    }


def write_cover(objects: list) -> None:
    with open(DST / "cover.json", "w", encoding="utf-8") as f:
        f.write('{"objects": [\n')
        f.write(",\n".join(json.dumps(o, separators=(",", ":")) for o in objects))
        f.write("\n]}\n")


def main() -> None:
    c = Canvas()
    heights(c)
    river(c)
    woods(c)
    roads(c)
    towns(c)
    points_and_bases(c)
    works(c)
    DST.mkdir(exist_ok=True)
    Image.fromarray(c.t).save(DST / "terrain.png")
    Image.fromarray(np.dstack([c.h, c.h, c.h])).save(DST / "height.png")
    Image.fromarray(c.w).save(DST / "works.png")
    mask_image().save(DST / "mask.png")
    from dress_hegu import dress, grow_hedges  # they build on this module

    objects = grow_hedges(c, dress(c, cover(c)))
    write_cover(objects)
    with open(DST / "map.json", "w", encoding="utf-8") as f:
        json.dump(map_json(), f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("wrote", DST, "-", len(objects), "cover objects")


if __name__ == "__main__":
    main()
