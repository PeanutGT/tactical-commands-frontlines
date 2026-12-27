"""What stands round each landmark of 合議城: outbuildings, gardens, tracks,
lamps, boats and stores (models: tools/blender/make_sites.py). Used by
lay_town.py, before any house is laid out.

Places are wishes in cells: a building or garden goes to the nearest spot that
is free, on one level, off the road and clear of the point nearby.
"""
import numpy as np
from scipy import ndimage as nd

from lay_hedges import mix
from place_houses import CELL_M, FORD, HOUSE, HQ, PLAIN, POINT, SPAWNS, WATER, reach

FOREST = (0, 100, 0)
BRICK, CONCRETE = (200, 60, 50), (170, 170, 170)
SOILS = ((0, 130, 110), (200, 220, 80), (100, 50, 0), (240, 190, 160))
SIZE = {"a": (2, 2), "b": (3, 2), "c": (3, 3), "n": (2, 1), "t": (1, 1)}
# Ground the props on land need free and level, in cells.
SPREAD = {"garden_p": (3, 3), "stars_p": (3, 3), "flags_p": (2, 1), "lamps_p": (3, 1), "rails_p": (4, 2)}
FAR = 6

# clear: houses in x0, y0, x1, y1 make room. ground: paving, middle and radius.
# ways: paved strips from x0, y0 to x1, y1, half as wide as the last number.
# houses: model, x, y of the top left cell, quarter turn (0 south, 1 east,
# 2 north, 3 west). land: prop, middle, turned a quarter or not. water: prop,
# middle, degrees clockwise. stores: cover object, middle, degrees.
SITES = {
    "fort": {
        "ground": (CONCRETE, 133, 121, 6.5),
        "houses": [("barracks_b", 126, 116, 0), ("barracks_b", 126, 125, 2), ("magazine_a", 138, 125, 0), ("magazine_a", 135, 127, 0), ("gun_t", 129, 118, 3),
                   ("gun_t", 129, 124, 3), ("gun_t", 140, 121, 1), ("gun_t", 136, 122, 0), ("statue_t", 136, 119, 0)],
        "land": [("flags_p", 131, 118, 0), ("lamps_p", 128, 123, 0), ("lamps_p", 138, 123, 0)],
        "stores": [("crates", 137, 128, 0), ("crates", 139, 127.6, 90), ("fuel", 125.5, 118.6, 0), ("sandbag", 130.6, 112.5, 0), ("sandbag", 135.6, 112.5, 0),
                   ("sandbag", 130.6, 130.6, 0), ("sandbag", 135.6, 130.6, 0), ("car", 128.5, 120, 90), ("car", 130, 123, 0)],
    },
    "lock": {
        "ground": (CONCRETE, 146.5, 142.5, 4.5), "clear": (139, 136, 151, 149),
        "houses": [("lockhouse_a", 141, 144, 0), ("crane_a", 148, 141, 1), ("crane_a", 163, 145, 3), ("goods_b", 143, 138, 0), ("statue_t", 147, 145, 0)],
        "land": [("lamps_p", 146, 144.5, 0), ("flags_p", 143, 142, 0)],
        "water": [("jetty_p", 165, 135.5, -52), ("jetty_p", 154.3, 147, -60)],
        "stores": [("crates", 148, 144, 0), ("crates", 149, 143.5, 90), ("fuel", 142, 146.5, 0), ("log", 144, 146.6, 0), ("log", 164, 148, 0)],
    },
    "belfry": {
        "ground": (BRICK, 175, 198.5, 6.5), "clear": (165, 189, 184, 208),
        "houses": [("nave_b", 176, 196, 0), ("terrace2_b", 176, 192, 0), ("terrace1_b", 176, 202, 2), ("corner2_a", 170, 202, 3), ("statue_t", 172, 200, 0),
                   ("lockhouse_a", 169, 206, 0)],
        "land": [("garden_p", 173.5, 203.5, 0), ("garden_p", 173.5, 193, 0), ("lamps_p", 173.5, 200, 0), ("lamps_p", 179, 200, 0), ("lamps_p", 171, 194, 0)],
        "water": [("jetty_p", 166.2, 204, 80), ("jetty_p", 184.6, 201, 100)],
        "stores": [("car", 175, 200.5, 0), ("low_wall", 181.5, 196, 90), ("low_wall", 181.5, 199, 90), ("low_wall", 169, 199.5, 0), ("crates", 180, 204, 0)],
    },
    "council": {
        "ground": (BRICK, 117.5, 194, 5.0), "clear": (111, 187, 124, 199),
        "houses": [("wing_b", 112, 194, 0), ("wing_b", 120, 194, 0), ("statue_t", 115, 192, 2), ("statue_t", 119, 192, 2)],
        "land": [("garden_p", 117.5, 190.5, 0), ("garden_p", 113.5, 190.5, 0), ("garden_p", 121.5, 190.5, 0), ("flags_p", 116, 198, 0), ("lamps_p", 113, 197, 0), ("lamps_p", 122, 197, 0)],
        "stores": [("car", 111.6, 192, 90), ("low_wall", 117.5, 188.4, 0)],
    },
    "works": {
        "ground": (CONCRETE, 261, 82, 9.0), "clear": (252, 73, 275, 91),
        "houses": [("cooling_c", 266, 75, 0), ("cooling_c", 270, 75, 0), ("coal_b", 266, 80, 0), ("gantry_b", 258, 86, 0), ("goods_b", 263, 87, 2), ("wagon_n", 262, 84, 0),
                   ("wagon_n", 265, 84, 0), ("wagon_n", 270, 84, 0), ("signalbox_a", 272, 86, 0), ("statue_t", 256, 83, 0)],
        "land": [("rails_p", 256, 84.82, 0), ("rails_p", 260, 84.82, 0), ("rails_p", 264, 84.82, 0), ("rails_p", 268, 84.82, 0), ("rails_p", 272, 84.82, 0), ("lamps_p", 254.5, 81, 1),
                 ("flags_p", 256, 79, 0)],
        "stores": [("fuel", 264.6, 78.5, 0), ("fuel", 265.4, 78.9, 0), ("crates", 262.4, 86.4, 0), ("crates", 268, 88, 0), ("crates", 257, 88.5, 0), ("car", 255, 87, 90),
                   ("car", 269.5, 82, 0)],
    },
    "station": {
        "ground": (CONCRETE, 91, 230, 7.0), "clear": (84, 224, 104, 240),
        "houses": [("trainshed_c", 88, 228, 0), ("signalbox_a", 96, 230, 0), ("goods_b", 99, 230, 0), ("wagon_n", 93, 231, 0), ("wagon_n", 95, 231, 0), ("statue_t", 92, 235, 0)],
        "land": [("rails_p", 94, 231.82, 0), ("lamps_p", 93, 234, 0), ("flags_p", 86, 231, 0)],
        "stores": [("crates", 98.5, 232.6, 0), ("crates", 101, 233, 90), ("car", 93.5, 236.5, 0), ("car", 87, 235, 0), ("fuel", 102.6, 231, 0)],
    },
    "observatory": {
        "ground": (CONCRETE, 120.5, 84, 6.0), "clear": (112, 75, 129, 91),
        "houses": [("smalldome_a", 124, 79, 0), ("smalldome_a", 115, 79, 0), ("dish_a", 125, 84, 0), ("dish_a", 114, 84, 0), ("wing_b", 119, 77, 0), ("statue_t", 118, 86, 0),
                   ("statue_t", 122, 86, 0)],
        "land": [("stars_p", 120.5, 88, 0), ("garden_p", 116.5, 88.5, 0), ("garden_p", 124.5, 88.5, 0), ("lamps_p", 120.5, 90.5, 0), ("lamps_p", 118, 81, 1), ("lamps_p", 123, 81, 1)],
        "stores": [("car", 126, 82.5, 0), ("low_wall", 113.5, 82, 90), ("low_wall", 128, 82, 90), ("crates", 122.6, 80, 0)],
    },
    "bridge": {
        "clear": (198, 82, 216, 101), "ways": [(201.5, 83.0, 205.6, 89.4, 1.1), (209.6, 93.8, 213.5, 99.5, 1.1)],
        "houses": [("tollhouse_a", 203, 84, 0), ("tollhouse_a", 213, 95, 2)],
        "land": [],
        "water": [("wreck_p", 206.2, 93.6, 20), ("wreck_p", 209.3, 90.4, 75), ("jetty_p", 213, 89.5, -20)],
        "stores": [("sandbag", 206, 87.5, -30), ("sandbag", 210, 94.6, -30), ("log", 212, 94, 20), ("log", 204, 88, 40), ("car", 205, 86, 60), ("crates", 209, 97, 0)],
    },
    "square": {"land": [], "plaza": (154, 225)},
}


def dress(town, unpaved, objects: list, sites: dict) -> tuple:
    """Lays every site out: puts its houses in `town`, and gives the cells it
    keeps, the props, its stores with the old ones, and its paving."""
    shape = (town.h, town.w)
    raw = town.raw_level
    flat = nd.maximum_filter(raw, 3) == nd.minimum_filter(raw, 3)
    kept = np.zeros(shape, bool)
    for b in town.d["buildings"]:
        n = 2 if b["model"][-1] == "a" else 3
        kept[b["y"]:b["y"] + n, b["x"]:b["x"] + n] = True
    places = reach(town.at(POINT)) <= 2.5
    paving, props, stores = [], [], []

    for name, s in sites.items():
        if "clear" in s:
            x0, y0, x1, y1 = s["clear"]
            box = np.zeros(shape, bool)
            box[y0:y1, x0:x1] = True
            box &= ~kept
            town.t[box & town.at(HOUSE, FOREST)] = PLAIN
            if s.get("strip"):
                # Fields and wet ground too.
                town.t[box & town.at(*SOILS)] = PLAIN
            objects = [o for o in objects if not box[min(town.h - 1, int(o["y"] // CELL_M)), min(town.w - 1, int(o["x"] // CELL_M))]]
        if "ground" in s:
            colour, x, y, r = s["ground"]
            yy, xx = np.mgrid[:town.h, :town.w]
            paving.append((colour, np.hypot(xx + 0.5 - x, yy + 0.5 - y) <= r))

        for x0, y0, x1, y1, half in s.get("ways", []):
            yy, xx = np.mgrid[:town.h, :town.w] + 0.5
            t = np.clip(((xx - x0) * (x1 - x0) + (yy - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1)
            paving.append((CONCRETE, np.hypot(xx - x0 - t * (x1 - x0), yy - y0 - t * (y1 - y0)) <= half))

        def spot(x, y, w, h, level=True, gap=1):
            free = town.at(PLAIN) & unpaved & ~kept & ~places & ~town.taken
            for _d, a, b in sorted((dx * dx + dy * dy, x + dx, y + dy) for dx in range(-FAR, FAR + 1) for dy in range(-FAR, FAR + 1)):
                plot = np.s_[b:b + h, a:a + w]
                near = np.s_[b - gap:b + h + gap, a - gap:a + w + gap]
                if free[plot].all() and not kept[near].any() and (flat[plot].all() if level else not np.ptp(town.level[plot])):
                    return a, b
            return None

        for model, x, y, q in s.get("houses", []):
            w, h = SIZE[model[-1]]
            w, h = (h, w) if q % 2 else (w, h)
            # Wagons stand on their track, the shed at the back of the station.
            joined = model in ("wagon_n", "trainshed_c")
            at = spot(x, y, w, h, level=not joined, gap=0 if joined else 1)
            if at is None:
                print(f"  {name}: no room for {model}")
                continue
            town.put(*at, w, h, q, model)
            kept[at[1]:at[1] + h, at[0]:at[0] + w] = True
        for model, x, y, q in s.get("land", []):
            w, h = SPREAD[model]
            w, h = (h, w) if q else (w, h)
            if model == "rails_p":
                part = np.s_[int(y - 0.6):int(y + 0.6) + 1, int(x) - 2:int(x) + 2]
                if (flat[part] & unpaved[part]).all():
                    props.append({"x": x, "y": y, "model": model, "rot": q * 90, "land": True})
                    kept[part] = True
                else:
                    print(f"  {name}: no level ground for rails at {x}")
                continue
            at = spot(round(x - w / 2), round(y - h / 2), w, h, gap=0)
            if at is None:
                print(f"  {name}: no room for {model}")
                continue
            props.append({"x": at[0] + w / 2, "y": at[1] + h / 2, "model": model, "rot": q * 90, "land": True})
            kept[at[1]:at[1] + h, at[0]:at[0] + w] = True
        for model, x, y, deg in s.get("water", []):
            wet = np.argwhere(nd.binary_erosion(town.at(WATER), np.ones((3, 3)))) + 0.5
            b, a = min(wet.tolist(), key=lambda c: (c[0] - y) ** 2 + (c[1] - x) ** 2)
            props.append({"x": a, "y": b, "model": model, "rot": deg})
        for kind, x, y, deg in s.get("stores", []):
            if town.at(PLAIN)[int(y), int(x)] and unpaved[int(y), int(x)] and not town.taken[int(y), int(x)]:
                stores.append({"kind": kind, "x": round(x * CELL_M, 1), "y": round(y * CELL_M, 1), "rot": deg % 180})
        if "plaza" in s:
            x, y = s["plaza"]
            props.append({"x": x, "y": y, "model": "plaza_p", "land": True})
    return kept, props, objects, stores, paving
