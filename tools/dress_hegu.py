"""Turns hegu's scattered cover objects (make_hegu_rework.cover) into a
countryside that reads as one: hedges join up along field boundaries, garden
walls stand square to the houses, roads are clear except for abandoned cars,
and part of the walls and ruins becomes rocks, logs, fences, crates, fuel
drums, hay and cars where such things would be.

    python tools/dress_hegu.py        rewrites maps/hegu/cover.json only

Run lay_hedges.py after it: that one moves the hedges to the fields of crops.

Every object keeps to within a few metres of where the generator put it, so
the thick and thin belts of cover stay as designed. No randomness beyond the
generator's: choices come from the object's place.
"""
import json
import math

import make_hegu_rework as rework
from make_wide import BUILDING, FOREST, ROAD

M = rework.TILE_M
# Field boundaries run this far apart (cells); fields turn a little from one
# FIELD_PATCH square to the next.
FIELD_GRID = 3.0
FIELD_PATCH = 32
FIELD_TURNS = (0, 12, -10, 20, -18, 6)
# Share of the objects out in the fields that is left out, for a cleaner map
# (Peanut's choice). Villages, trenches and sandbags keep all of theirs.
FIELD_THINNING_PCT = 30


def mix(x: int, y: int, salt: int = 0) -> int:
    h = (x * 374761393 + y * 668265263 + salt * 1274126177) & 0x7FFFFFFF
    h = ((h ^ (h >> 13)) * 1103515245) & 0x7FFFFFFF
    return h ^ (h >> 16)


def cell(c, x: float, y: float):
    cx, cy = int(x // M), int(y // M)
    return tuple(c.t[cy, cx]) if c.inside(cx, cy) else None


def nearest(c, x: float, y: float, col, reach: int):
    """Offset in cells from (x, y) (metres) to the nearest `col` cell, or None."""
    cx, cy = int(x // M), int(y // M)
    best = None
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            if c.inside(cx + dx, cy + dy) and tuple(c.t[cy + dy, cx + dx]) == col:
                d = dx * dx + dy * dy
                if best is None or d < best[0]:
                    best = (d, dx, dy)
    return None if best is None else (best[1], best[2])


def field_turn(x: float, y: float) -> float:
    return FIELD_TURNS[mix(int(x // (FIELD_PATCH * M)), int(y // (FIELD_PATCH * M)), 2) % len(FIELD_TURNS)]


def to_boundary(o: dict, across: bool):
    """Slides `o` onto the nearest field boundary (running along the field's
    x, or its y when `across`) and turns it that way."""
    turn = field_turn(o["x"], o["y"])
    a = math.radians(turn)
    u = o["x"] * math.cos(a) + o["y"] * math.sin(a)
    v = -o["x"] * math.sin(a) + o["y"] * math.cos(a)
    grid = FIELD_GRID * M
    if across:
        u = round(u / grid) * grid
    else:
        v = round(v / grid) * grid
    x = u * math.cos(a) - v * math.sin(a)
    y = u * math.sin(a) + v * math.cos(a)
    return {**o, "x": round(x), "y": round(y), "rot": int(turn + (90 if across else 0)) % 180}


def free(c, o: dict) -> bool:
    return rework.free(c, o["x"] / M, o["y"] / M)


def off_road(c, o: dict):
    """`o` moved to the nearest roadside, or None when there is none near."""
    for r in range(3, 45, 3):
        for k in range(16):
            a = math.tau * k / 16
            q = {**o, "x": round(o["x"] + r * math.cos(a)), "y": round(o["y"] + r * math.sin(a))}
            if free(c, q) and cell(c, q["x"], q["y"]) != ROAD:
                return q
    return None


def plain(o: dict, kind: str, rot=None) -> dict:
    d = {"kind": kind, "x": o["x"], "y": o["y"], "rot": o["rot"] if rot is None else int(rot) % 180}
    return d


def dress(c, objects: list) -> list:
    out = []
    taken = set()
    for i, o in enumerate(objects):
        h = mix(o["x"], o["y"], i)
        pick = (h >> 5) % 100
        kind = o["kind"]
        on_road = cell(c, o["x"], o["y"]) == ROAD
        if kind in ("trench", "sandbag"):
            out.append(o)
            continue
        if on_road and pick < 7:
            # Left where it broke down.
            along = 0 if cell(c, o["x"] + M, o["y"]) == ROAD and cell(c, o["x"] - M, o["y"]) == ROAD else 90
            out.append(plain(o, "car", along + (h >> 12) % 40 - 20))
            continue
        if on_road:
            o = off_road(c, o)
            if o is None:
                continue
        wood = nearest(c, o["x"], o["y"], FOREST, 2)
        house = nearest(c, o["x"], o["y"], BUILDING, 4)
        road = nearest(c, o["x"], o["y"], ROAD, 2)
        if house is None and mix(o["x"], o["y"], i + 7) % 100 < FIELD_THINNING_PCT:
            continue
        turn = field_turn(o["x"], o["y"])
        if kind == "hedge":
            if wood is not None:
                if pick < 30:
                    o = plain(o, "log")
                elif pick < 42:
                    o = plain(o, "rock")
            else:
                q = to_boundary(o, (h >> 12) % 2 == 0)
                if free(c, q) and cell(c, q["x"], q["y"]) not in (ROAD, FOREST):
                    o = q
                else:
                    o = {**o, "rot": int(turn) % 180}
                if pick < 12:
                    o = {**plain(o, "fence"), "length": o.get("length", 15)}
        elif kind == "low_wall":
            if house is not None:
                # Garden walls, square to the houses.
                o = {**o, "rot": 90 if (h >> 12) % 2 else 0}
                if pick < 9:
                    o = plain(o, "crates")
                elif pick < 13:
                    o = plain(o, "fuel")
                elif pick < 22:
                    o = {**plain(o, "fence"), "length": 10}
                elif pick < 28 and road is not None:
                    o = plain(o, "car", o["rot"] + (h >> 14) % 30 - 15)
            elif pick < 40:
                o = plain(o, "rock")
            elif pick < 50:
                o = plain(o, "hay")
            else:
                q = to_boundary(o, (h >> 12) % 2 == 0)
                o = q if free(c, q) and cell(c, q["x"], q["y"]) != ROAD else {**o, "rot": int(turn) % 180}
        elif kind == "ruin":
            if house is not None:
                o = {**o, "rot": 90 if (h >> 12) % 2 else 0}
                if pick < 16:
                    o = plain(o, "crates")
                elif pick < 24:
                    o = plain(o, "fuel")
                elif pick < 36:
                    o = plain(o, "car")
                elif pick < 44:
                    o = plain(o, "hay")
            elif pick < 45:
                o = plain(o, "rock")
            elif pick < 60:
                o = plain(o, "hay")
        key = (o["kind"], o["x"] // 4, o["y"] // 4, o["rot"])
        if key in taken:
            continue
        taken.add(key)
        out.append(o)
    return out


def main() -> None:
    c = rework.Canvas()
    rework.heights(c)
    rework.river(c)
    rework.woods(c)
    rework.roads(c)
    rework.towns(c)
    rework.points_and_bases(c)
    rework.works(c)
    raw = rework.cover(c)
    objects = dress(c, raw)
    rework.write_cover(objects)
    count = {}
    for o in objects:
        count[o["kind"]] = count.get(o["kind"], 0) + 1
    print("wrote", rework.DST / "cover.json", len(raw), "->", len(objects), count)


if __name__ == "__main__":
    main()
