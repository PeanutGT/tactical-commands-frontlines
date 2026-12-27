"""Lays out the towns of 合議城 (maps/heyi) block by block.

    python tools/lay_town.py <folder of save_roads.gd> [picture.png] [--map=hegu288]

A block is the ground between roads, water, large woods and the edge of the
battle zone. tools/real_map/heyi_zones.json says what each one is, by any cell
in it: old_town, plaza, terraces, industry or suburb; the rest is farm land.
In hegu288_zones.json each zone is an outline [x, y, x, y, ...] instead: towns
there end in the open, not at a road.

old_town: street houses wall to wall round the block, each row on the line of
its street, with a few gaps into the courtyard. plaza: open, the first one with
the fountain. terraces: rows of three or four with ways between them and yards
behind. suburb: houses of their own along the roads, a second row in the large
blocks. industry: halls in lines with loading yards between. Farm land has a
farmstead now and then along its roads. The landmarks get their surroundings
first (heyi_sites.py), and every lone house a yard (place_houses.settle).
Old town and plazas are paved with brick, terraces and industry with concrete.

Writes the house cells of terrain.png, "lots" and "files.paving" of map.json,
paving.png and cover.json. Run it after save_roads.gd and
before `make_heyi.py landmarks`. Same map, same town.
"""
import json
import math
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "real_map"))
from lay_hedges import mix, write_cover
from place_houses import (BRIDGE, CELL_M, CROPS, FORD, HOUSE, HQ, MAPS, PLAIN, POINT, ROAD, SPAWNS, WATER, Ground, house_turn, reach, settle)
from heyi_sites import SITES, dress
from hegu288_sites import SITES as VALLEY_SITES
from make_heyi import dump

NAME = next((a[6:] for a in sys.argv if a.startswith("--map=")), "heyi")
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
DIR = MAPS / NAME
ZONES = pathlib.Path(__file__).resolve().parent / "real_map" / f"{NAME}_zones.json"
FOREST = (0, 100, 0)
FINE = 4
# Woods from this many cells on part two blocks.
WOOD = 60
BRICK, CONCRETE = (200, 60, 50), (170, 170, 170)
PAVED = {"old_town": BRICK, "plaza": BRICK, "terraces": CONCRETE, "industry": CONCRETE}
# Half the width of a street and of a main road with its walk, in cells.
HALF = {"main": 1.3, "street": 0.9, "track": 0.8}
MOST_TILT = 0.2
CORNERS = ("corner1_a", "corner2_a")


class Style:
    """How the houses of a zone stand along the street: the cells each takes
    along it, how many a row runs before a gap of so many, how far back from
    the walk, and the models of long, short and corner plots."""

    def __init__(self, row, run, gap, back, long, short, corners) -> None:
        self.row, self.run, self.gap, self.back = row, run, gap, back
        self.long, self.short, self.corners = long, short, corners


STYLES = {
    "old_town": Style((3, 2, 3, 3, 2), 9, 1, 0, ("terrace1_b", "terrace2_b", "terrace3_b"), ("terrace1_a", "terrace2_a", "terrace3_a"), CORNERS),
    "terraces": Style((3, 3, 2, 3), 8, 2, 0, ("town_row_b", "terrace2_b", "mansard_b", "b21_c", "terrace3_b"), ("walkup_a", "terrace2_a", "narrow_a", "b11_b"),
                      ("corner_a", "corner2_a", "walkup_a", "shop_a")),
    "suburb": Style((2, 2, 3, 2), 1, 2, 1, ("semis_b", "garage_house_b", "b21_a", "longfarm_b"), ("villa_a", "b11_b", "bungalow_a", "b11_c", "b11_a"), ()),
}
# Blocks of suburb of this many cells have a second row, this far in.
LARGE, SECOND = 330, 7
HALLS = (("steel_c", "b22_b", "refinery_c"), ("saw_hall_b", "depot_b", "chem_b", "b21_d"), ("tanks_a", "boiler_a", "tanks_a", "cement_a", "tanks_a", "substation_a"))
FARMS = (("longfarm_b", "b21_b"), ("stable_a", "silos_a", "b11_d", "b11_c"), ("cowshed_b", "greenhouse_b"))
# Farmsteads lie at least this far apart (cells).
FARM_GAP = 13


class Town:
    def __init__(self) -> None:
        self.d = json.loads((DIR / "map.json").read_text(encoding="utf-8"))
        self.ground = Ground(NAME, ARGS[0])
        self.t = self.ground.t
        self.h, self.w = self.t.shape[:2]
        # A ramp counts to the level it leads up to (Terrain.ramp_level).
        self.level = np.array(Image.open(DIR / "height.png").convert("L")).astype(int)
        self.raw_level = self.level
        self.level = -(-self.level // 85)
        fine = (self.w * FINE, self.h * FINE)
        self.play = np.asarray(Image.open(DIR / "mask.png").convert("L").resize(fine, Image.BOX)) > 127
        lines, wide = Image.new("L", fine), Image.new("L", fine)
        a, b = ImageDraw.Draw(lines), ImageDraw.Draw(wide)
        for r in self.d["roads"]:
            q = [(x * FINE, y * FINE) for x, y in r["line"]]
            a.line(q, fill=255, width=3)
            rad = HALF[r["kind"]] * FINE
            for (x0, y0), (x1, y1) in zip(q, q[1:]):
                n = max(1, int(math.dist((x0, y0), (x1, y1))))
                for k in range(n + 1):
                    x, y = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n
                    b.ellipse((x - rad, y - rad, x + rad, y + rad), fill=255)
        self.street = self.coarse(np.asarray(wide) > 0, 0.3)
        wood = nd.binary_opening(self.at(FOREST), np.ones((3, 3)))
        label, _n = nd.label(wood)
        wood &= np.bincount(label.ravel())[label] > WOOD
        solid = np.kron(self.at(WATER, FORD, BRIDGE) | wood, np.ones((FINE, FINE), bool))
        self.label, _n = nd.label(self.play & (np.asarray(lines) == 0) & ~solid)
        self.zone = {}
        zones = json.loads(ZONES.read_text(encoding="utf-8"))
        for name, spots in zones.items():
            for spot in spots:
                if len(spot) > 2:
                    self.cut_out(name, spot)
        # The block each cell is in, its middle deciding; 0 = none.
        mid = FINE // 2
        self.block = self.label[mid::FINE, mid::FINE]
        for name, spots in zones.items():
            for x, y in (s for s in spots if len(s) == 2):
                k = self.near(x, y)
                if k in self.zone:
                    sys.exit(f"{name} {x},{y}: this block is {self.zone[k]} already")
                self.zone[k] = name
        self.lots = []
        self.taken = np.zeros((self.h, self.w), bool)

    def cut_out(self, name: str, outline: list) -> None:
        """Makes the ground within `outline` blocks of their own."""
        im = Image.new("L", (self.w * FINE, self.h * FINE), 0)
        ImageDraw.Draw(im).polygon([v * FINE for v in outline], fill=255)
        inside = np.asarray(im) > 0
        for k in np.unique(self.label[inside & (self.label > 0)]):
            if k not in self.zone:
                new = int(self.label.max()) + 1
                self.label = np.where(inside & (self.label == k), new, self.label)
                self.zone[new] = name

    def coarse(self, fine, share: float):
        return fine.reshape(self.h, FINE, self.w, FINE).mean((1, 3)) > share

    def near(self, x: int, y: int) -> int:
        part = self.label[max(0, y * FINE - 2):y * FINE + FINE + 2, max(0, x * FINE - 2):x * FINE + FINE + 2]
        found = np.bincount(part[part > 0].ravel()) if (part > 0).any() else [0]
        if len(found) < 2:
            sys.exit(f"no block at {x},{y}")
        return int(np.argmax(found))

    def at(self, *colours):
        return np.any([np.all(self.t == c, axis=-1) for c in colours], axis=0)

    def of(self, *names):
        return np.isin(self.block, [k for k, z in self.zone.items() if z in names])

    def put(self, x: int, y: int, w: int, h: int, turn: float, model: str) -> None:
        self.lots.append([int(x), int(y), int(w), int(h), round(turn % 4, 3), model])
        self.taken[y:y + h, x:x + w] = True
        self.t[y:y + h, x:x + w] = HOUSE


def front(good, side: int):
    """For each line of cells across the block, how far in from `side` (0
    south, 1 east, 2 north, 3 west) its first good cell lies; -1 = none."""
    g = {0: good[::-1], 1: good[:, ::-1].T, 2: good, 3: good.T}[side]
    return np.where(g.any(0), g.argmax(0), -1), g


def tilt(first, a: int, side: int) -> float:
    """How far a house at `a` on this side turns to follow the street, in
    quarter turns."""
    at = [k for k in range(max(0, a - 4), min(len(first), a + 6)) if first[k] >= 0]
    if len(at) < 4:
        return 0.0
    k = np.polyfit(at, first[at], 1)[0]
    turn = {0: 1, 1: -1, 2: -1, 3: 1}[side] * math.atan(k)
    return max(-MOST_TILT, min(MOST_TILT, turn)) / (math.pi / 2)


def cells(shape, side: int, a: int, deep: int, along: int, depth: int) -> tuple:
    """x, y, w, h of the ground `along` cells from line `a` on and `depth`
    deep from `deep` in, as seen from `side`."""
    h, w = shape
    return {0: (a, h - deep - depth, along, depth), 1: (w - deep - depth, a, depth, along), 2: (a, deep, along, depth), 3: (deep, a, depth, along)}[side]


def surround(town: Town, good, style: Style) -> None:
    """Houses round one block, their fronts to the street."""
    ys, xs = np.nonzero(good)
    if len(ys) < 12:
        return
    road_at = np.argwhere(town.at(ROAD))[:, ::-1] + 0.5
    y0, x0 = ys.min(), xs.min()
    here = good[y0:ys.max() + 1, x0:xs.max() + 1]
    free = here.copy()

    def build(x, y, w, h, turn, model) -> bool:
        if not style.corners:
            turn = round(turn) - house_turn(road_at, x + x0, y + y0, w, h) / (math.pi / 2)
        if x < 0 or y < 0 or not free[y:y + h, x:x + w].all() or free[y:y + h, x:x + w].size < w * h:
            return False
        # On a slope it has its foundation, but it needs one level.
        if np.ptp(town.level[y + y0:y + y0 + h, x + x0:x + x0 + w]):
            return False
        free[y:y + h, x:x + w] = False
        town.put(x + x0, y + y0, w, h, turn, model)
        return True

    # The corners first: each the plot farthest out that way.
    yy, xx = np.mgrid[:here.shape[0], :here.shape[1]]
    fits = here[:-1, :-1] & here[1:, :-1] & here[:-1, 1:] & here[1:, 1:]
    for k, (sx, sy) in enumerate(((1, 1), (1, -1), (-1, -1), (-1, 1))):
        spots = [(-(sx * x + sy * y), abs(x), x, y) for y, x in np.argwhere(fits)]
        if not spots or not style.corners:
            break
        _far, _x, x, y = min(spots)
        lines = front(here, k)[0]
        build(x, y, 2, 2, k + tilt(lines, x if k % 2 == 0 else y, k), style.corners[mix(x + x0, y + y0, 31) // 8 % len(style.corners)])
    for side in range(4):
        first, _g = front(here, side)
        run, n, a = (mix(x0, y0, side) // 16 % 4 + 2 if style.corners else 0), 0, 0
        while a < len(first):
            if first[a] < 0:
                a += 1
                continue
            if run >= style.run:
                a, run = a + style.gap + (mix(a, x0, side) // 64 % 2 if not style.corners else 0), 0
                continue
            want = style.row[(n + x0 + side) % len(style.row)]
            for along in (want, 5 - want):
                part = first[a:a + along]
                if len(part) < along or part.min() < 0 or np.ptp(part) > along - 1:
                    continue
                x, y, w, h = cells(here.shape, side, a, int(part.max()) + style.back, along, 2)
                models = style.long if along == 3 else style.short
                if build(x, y, w, h, side + tilt(first, a + along // 2, side), models[(n + side + mix(x0, y0, 32) // 8) % len(models)]):
                    a, run, n = a + along, run + along, n + 1
                    break
            else:
                a += 1


def halls(town: Town, good) -> None:
    """Works in lines, a lane for lorries between them: two lines of halls,
    then one of tanks and boilers."""
    ys, xs = np.nonzero(good)
    free = good.copy()
    # Line after line, each as far up as there is room.
    for y in range(int(ys.min()), int(ys.max())):
        line = (y - int(ys.min())) // 5
        x, n = int(xs.min()) + line % 2, 0
        deep = 2 if line % 3 == 2 else 3
        while x < xs.max():
            pick = mix(x, y, 41) >> 9
            w, h, models = (2, 2, HALLS[2]) if deep == 2 else (3, 3, HALLS[0]) if n % 2 == line % 2 else (3, 2, HALLS[1])
            plot = np.s_[y:y + h, x:x + w]
            if free[plot].size == w * h and free[plot].all() and not np.ptp(town.level[plot]):
                # Every ninth plot or so is a yard.
                if pick % 9:
                    town.put(x, y, w, h, 0, models[(n + line + pick // 9 % 2) % len(models)])
                    free[max(0, y - 2):y + h + 2, max(0, x - 1):x + w + 1] = False
                else:
                    free[plot] = False
                n += 1
                x += w + (1 if n % 3 else 3)
            else:
                x += 1


def farmsteads(town: Town, good) -> None:
    """House, stable and barn round a yard, now and then beside a road."""
    d_street = reach(town.street)
    spots = np.argwhere(good & (d_street > 1.5) & (d_street < 3.5))
    made = []
    for y, x in sorted(spots.tolist(), key=lambda c: mix(c[1], c[0], 42)):
        if any(math.dist((x, y), q) < FARM_GAP for q in made):
            continue
        plots = [(x, y, 3, 2), (x + 4, y, 2, 2), (x + mix(x, y, 43) // 8 % 2, y + 4, 3, 2)]
        if not all(good[b:b + h, a:a + w].size == w * h and good[b:b + h, a:a + w].all() and not np.ptp(town.level[b:b + h, a:a + w]) for a, b, w, h in plots):
            continue
        made.append((x, y))
        for k, (a, b, w, h) in enumerate(plots[:2 + mix(x, y, 44) // 8 % 2]):
            town.put(a, b, w, h, 2 * (k == 2), FARMS[k][mix(a, b, 45) // 8 % len(FARMS[k])])
    print(f"  {len(made)} farmsteads")


def fill_yards(town: Town, good, street) -> None:
    """Back houses and a few trees in the middle of the larger courtyards."""
    clear = reach(~good | town.taken | street)
    for y, x in np.argwhere(good & (reach(street) > 4)):
        n = mix(int(x), int(y), 34)
        w, h = ((2, 1), (1, 2))[n // 64 % 2]
        plot = np.s_[y:y + h, x:x + w]
        if n % 100 < 30 and clear[plot].min() > 2 and not np.ptp(town.level[plot]):
            town.lots.append([int(x), int(y), w, h])
            town.taken[plot] = True
            town.t[plot] = HOUSE
            clear = np.minimum(clear, reach(town.taken))
        elif 30 <= n % 100 < 42 and clear[y, x] > 1.5:
            town.t[y, x] = FOREST


def open_yards(town: Town, inside, street) -> None:
    """A way into every courtyard: the smallest house that shuts it goes."""
    for _ in range(60):
        label, n = nd.label((inside | street) & ~town.taken)
        out = set(np.unique(label[street & ~town.taken])) - {0}
        shut = next((k for k in range(1, n + 1) if k not in out), None)
        if shut is None:
            return
        ring = nd.binary_dilation(label == shut)
        found = []
        for k, lot in enumerate(town.lots):
            (x, y, w, h), model = lot[:4], lot[-1]
            if model != "fountain_a" and ring[y:y + h, x:x + w].any():
                round_ = label[max(0, y - 1):y + h + 1, max(0, x - 1):x + w + 1]
                found.append((not np.isin(round_, list(out)).any(), model in CORNERS, w * h, k))
        if not found:
            return
        x, y, w, h = town.lots.pop(min(found)[-1])[:4]
        town.taken[y:y + h, x:x + w] = False
        town.t[y:y + h, x:x + w] = PLAIN


def furnish(town: Town, old, objects: list) -> list:
    """Cars at the kerb, walls and stores in the courtyards."""
    out = [o for o in objects if not old[min(town.h - 1, int(o["y"] // CELL_M)), min(town.w - 1, int(o["x"] // CELL_M))] or o["kind"] == "sandbag"]
    d_street, place = reach(town.street), reach(town.at(POINT, HQ, BRIDGE, *SPAWNS)) <= 2
    free = town.of("old_town") & town.at(PLAIN) & ~town.street & ~place
    for y, x in np.argwhere(free):
        n = mix(int(x), int(y), 33)
        roll, spin = n % 100, n // 128 % 2 * 90
        if d_street[y, x] < 2:
            kind = "car" if roll < 8 else None
        else:
            kind = "low_wall" if roll < 13 else "crates" if roll < 20 else "car" if roll < 23 else "fuel" if roll < 25 else None
        if kind:
            o = {"kind": kind, "x": round((x + 0.5) * CELL_M, 1), "y": round((y + 0.5) * CELL_M, 1), "rot": spin}
            if kind == "low_wall":
                o["length"] = 16.0
            out.append(o)
    return out


def main() -> None:
    town = Town()
    objects = json.loads((DIR / "cover.json").read_text(encoding="utf-8"))["objects"]
    before = town.at(HOUSE)
    town.t[before] = PLAIN
    unpaved = ~town.ground.paved & ~town.at(ROAD)
    kept, props, objects, stores, laid = dress(town, unpaved, objects, SITES if NAME == "heyi" else VALLEY_SITES)
    old = town.of("old_town", "plaza")
    # Trees stay in the courtyards and yards only.
    town.t[old & town.at(FOREST) & (reach(town.street) < 4)] = PLAIN
    town.t[town.of("terraces") & town.at(FOREST) & (reach(town.street) < 3.5)] = PLAIN
    free = (town.at(PLAIN) & ~town.street & unpaved & (reach(kept) > 1.5) & town.ground.play & ~town.ground.worked & (reach(town.at(POINT)) > 3)
            & (reach(town.at(HQ)) > 9) & (reach(town.at(*SPAWNS)) > 4) & (reach(town.at(BRIDGE, FORD)) > 3) & (reach(town.at(WATER)) > 2.5) & (reach(town.at(CROPS)) > 1.5))
    for zone, style in STYLES.items():
        for k in sorted(k for k, z in town.zone.items() if z == zone):
            block = free & (town.block == k)
            label, n = nd.label(block)
            for one in range(1, n + 1):
                part = label == one
                surround(town, part, style)
                if zone == "suburb" and part.sum() > LARGE:
                    surround(town, part & (reach(town.street) > SECOND) & (reach(town.taken) > 3), style)
        if zone != "suburb":
            fill_yards(town, free & town.of(zone), town.street)
    for k in sorted(k for k, z in town.zone.items() if z == "industry"):
        block = free & (town.block == k)
        if block.any():
            halls(town, block)
    fort = np.zeros_like(old)
    if NAME == "heyi":
        fort[105:138, 117:150] = True
    farmsteads(town, free & (town.block > 0) & ~fort & ~np.isin(town.block, list(town.zone)))
    open_yards(town, town.of("old_town", "terraces"), town.street)
    spots = json.loads(ZONES.read_text(encoding="utf-8")).get("plaza", [])
    if spots:
        square = town.block == town.near(*spots[0])
        town.t[square & town.at(FOREST)] = PLAIN
        y, x = np.argwhere(square).mean(0) + 0.5
        town.put(round(x) - 1, round(y) - 1, 2, 2, 0.0, "fountain_a")
        kept |= square

    paving = np.zeros_like(town.t)
    index = nd.distance_transform_edt(town.block == 0, return_distances=False, return_indices=True)
    near = town.block[tuple(index)]
    dry = ~town.at(WATER, FORD, FOREST)
    for k, name in town.zone.items():
        if name in PAVED:
            paving[(near == k) & (reach(town.block == k) <= 2.5) & dry] = PAVED[name]
    for colour, where in laid:
        paving[where & dry & ~paving.any(2)] = colour
    Image.fromarray(paving).save(DIR / "paving.png")
    town.d["files"]["paving"] = "paving.png"
    town.d["lots"] = town.lots
    town.d["props"] = props
    (DIR / "map.json").write_text(dump(town.d) + "\n", encoding="utf-8")
    Image.fromarray(town.t).save(DIR / "terrain.png")
    # Yards for the houses, none in the old town or round a landmark.
    was = len(objects)
    ground = town.ground
    ground.worked = ground.worked | old | (reach(kept) <= 1)
    objects = settle(ground, before, objects)
    open_ = ~nd.binary_dilation(kept)
    objects = [o for o in objects if open_[min(town.h - 1, int(o["y"] // CELL_M)), min(town.w - 1, int(o["x"] // CELL_M))] or o["kind"] in ("sandbag", "hedge")]
    objects = furnish(town, old, objects) + stores
    write_cover(DIR / "cover.json", objects)
    print(f"{len(town.lots)} buildings, {len(props)} props, {was} -> {len(objects)} objects")
    if len(ARGS) > 1:
        im = town.t.copy()
        im[(paving.any(2)) & town.at(PLAIN)] = (150, 120, 105)
        for k, (x, y, w, h) in enumerate(lot[:4] for lot in town.lots):
            im[y:y + h, x:x + w] = [(200, 60, 40), (220, 150, 60), (90, 110, 190), (160, 60, 150)][k % 4]
        im[~town.ground.play] //= 3
        Image.fromarray(im).resize((1728, 1728), 0).save(ARGS[1])


if __name__ == "__main__":
    main()
