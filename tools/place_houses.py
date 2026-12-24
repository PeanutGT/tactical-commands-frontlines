"""Puts the houses of a map where people would build them.

    godot --headless --path . --script res://tools/save_roads.gd -- <folder>
    python tools/place_houses.py <folder> [hegu hewan]

hegu: takes the houses off and builds each village again as short rows along
its roads, with gaps between and yards behind. hewan: its towns are real, so
houses of the game's size stand where the real ones do, but not on a slope,
in the bank of the river, or alone in the open far from a road. What stood about the old houses goes,
and each new one gets a yard with a wall or fence, a shed, a car and so on.

Changes only plain and house cells of maps/<name>/terrain.png, and objects of
cover.json. Run it after the map's generator, paint_ground.py and whatever
draws the roads (and a Godot import), then lay_hedges.py. save_roads.gd says
where the roads are drawn, which is not quite where their cells are. Choices come from the place, not from
chance, so a second run gives the same.
"""
import json
import math
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

from lay_hedges import mix, write_cover

MAPS = pathlib.Path(__file__).resolve().parent.parent / "maps"
CELL_M = 20.0
# As in scripts/view3d/road_lines.gd (cells).
ROAD_REACH, MAIN_HALF, LANE_HALF = 1.4, 0.9, 0.5
PLAIN, HOUSE, ROAD, WATER, CROPS = (0, 200, 0), (0, 0, 0), (128, 128, 128), (0, 0, 255), (200, 220, 80)
MARSH, MUD, SAND = (0, 130, 110), (100, 50, 0), (240, 190, 160)
POINT, HQ, BRIDGE, FORD = (255, 255, 0), (255, 0, 255), (160, 82, 45), (120, 170, 200)
SPAWNS = ((255, 0, 0), (0, 200, 255))

# hegu's villages: middle (cells), how far they reach, cells of house, and
# rows on each side of a road.
VILLAGES = [
    (52, 63, 13, 40, 2), (96, 64, 18, 96, 3), (103, 38, 13, 44, 2), (112, 92, 10, 24, 2), (139, 61, 9, 22, 1),
    (164, 66, 16, 86, 3), (192, 64, 11, 34, 2), (290, 63, 18, 96, 3), (283, 92, 13, 44, 2), (276, 38, 10, 24, 2),
    (334, 66, 13, 40, 2),
]
# Rows lie this far from the middle of the road's outer cells (cells).
ROWS = ((0.9, 1.9), (4.4, 5.9), (8.4, 9.9))
# Footprints in cells (Scenery.HOUSE_SIZES); the smallest fills narrow plots.
SIZES = ((2, 2), (3, 2), (2, 3), (3, 3), (2, 1), (1, 2))
# Longest piece of a yard's wall (m), and what stands in the corners of a
# yard: the share of corners below each number has it.
WALL_M = 10.0
YARD_THINGS = (("ruin", 16), ("car", 30), ("crates", 46), ("fuel", 53), ("hay", 60))
# As in scripts/view3d/scenery_3d.gd: houses turn to a road this near (cells)
# by how it runs along this much more of it, at most so far (radians, by cells
# of house).
TURN_REACH, TURN_PART = 5.0, 2.5
MAX_TURN = {1: 0.79, 2: 0.3, 4: 0.45, 6: 0.2, 9: 0.15}
# Cars on a road stand at least this far apart (m).
CAR_GAP_M = 90.0
# Columns of a map that must offer cover on over a third of their ground
# (tests/test_wide_map.gd), and the share of their bare cells given a rock (%).
BELTS = {"hegu": ((40, 165), (260, 344))}
BARE_ROCKS = 10
# People's things: none in mud, marsh, sand or standing crops.
MADE = {"low_wall", "fence", "ruin", "crates", "fuel", "car", "hay"}
YARD_KINDS = {"low_wall", "ruin", "crates", "fuel", "fence", "car", "hay"}


def reach(mask):
    """Distance in cells from every cell to the nearest of `mask`."""
    return nd.distance_transform_edt(~mask) if mask.any() else np.full(mask.shape, 1e9)


class Ground:
    def __init__(self, name: str, folder: str) -> None:
        self.t = np.array(Image.open(MAPS / name / "terrain.png").convert("RGB"))
        self.level = np.array(Image.open(MAPS / name / "height.png").convert("L")).astype(int)
        works = np.array(Image.open(MAPS / name / "works.png").convert("RGBA"))
        self.worked = (works[..., 3] >= 128) & (works[..., :3].max(-1) > 40)
        self.h, self.w = self.level.shape
        self.slope = nd.maximum_filter(self.level, 3) != nd.minimum_filter(self.level, 3)
        mask = MAPS / name / "mask.png"
        self.play = np.ones((self.h, self.w), bool)
        if mask.exists():
            self.play = np.array(Image.open(mask).convert("L").resize((self.w, self.h), Image.BOX)) > 250

        # Cells a road is drawn over, wholly or in part.
        lines = np.array(Image.open(pathlib.Path(folder) / f"{name}_roads.png").convert("RGB")) / 255.0 * ROAD_REACH
        over = np.maximum(MAIN_HALF - lines[..., 0], LANE_HALF - lines[..., 1])
        fine = over.shape[0] // self.h
        self.paved = over.reshape(self.h, fine, self.w, fine).max((1, 3)) > 0.05

    def at(self, *colours):
        return np.any([np.all(self.t == c, axis=-1) for c in colours], axis=0)


def lots(g: Ground, good, wanted, goal: float, near=None) -> int:
    """Puts houses on `good` ground where `wanted(x, y, w, h)` says how much
    (None: not there), the most wanted first, with a gap round each."""
    # full[y, x]: how many good cells lie above and left of (x, y).
    full = np.pad(good.astype(int).cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    found = []
    ys, xs = np.nonzero(good if near is None else good & near)
    for x, y in zip(xs.tolist(), ys.tolist()):
        for w, h in SIZES:
            if x + w > g.w or y + h > g.h:
                continue
            if full[y + h, x + w] - full[y, x + w] - full[y + h, x] + full[y, x] < w * h:
                continue
            v = wanted(x, y, w, h)
            if v is not None:
                found.append((-v, x, y, w, h))
    taken = nd.binary_dilation(g.at(HOUSE), np.ones((3, 3)))
    done = 0
    for _v, x, y, w, h in sorted(found):
        if done >= goal:
            break
        if taken[y:y + h, x:x + w].any():
            continue
        g.t[y:y + h, x:x + w] = HOUSE
        taken[max(0, y - 1):y + h + 1, max(0, x - 1):x + w + 1] = True
        done += w * h
    return done


def ground_for(g: Ground, water: float):
    """Where a house may stand."""
    return (g.at(PLAIN) & ~g.paved & ~g.slope & ~g.worked & g.play & (reach(g.at(POINT, HQ)) > 1.5) & (reach(g.at(*SPAWNS)) > 4)
            & (reach(g.at(BRIDGE, FORD)) > 2) & (reach(g.at(WATER)) > water) & (reach(g.at(CROPS)) > 1.5) & (reach(g.worked) > 1.5))


def build(g: Ground) -> None:
    g.t[g.at(HOUSE)] = PLAIN
    d_road = reach(g.at(ROAD))
    good = ground_for(g, 2)
    yy, xx = np.mgrid[:g.h, :g.w]
    for cx, cy, far, goal, deep in VILLAGES:
        def wanted(x, y, w, h):
            d = float(d_road[y:y + h, x:x + w].min())
            row = next((k for k, (a, b) in enumerate(ROWS[:deep]) if a <= d < b), None)
            away = math.hypot(x + w / 2 - cx, y + h / 2 - cy)
            if row is None or away > far:
                return None
            # From the middle outwards, the road front first; long houses
            # lie along the road, not end on to it.
            deepest = float(d_road[y:y + h, x:x + w].max())
            size = {4: 0.0, 6: 0.0, 9: -1.5, 2: -4.0}[w * h]
            return -(away + row * 4 + max(0.0, deepest - d - 1.5) * 3) + size + mix(x, y, 91 + w * 3 + h) % 100 / 30

        done = lots(g, good, wanted, goal, np.hypot(xx - cx, yy - cy) <= far + 2)
        print(f"  village at {cx},{cy}: {done} of {goal} cells")


def redraw(g: Ground) -> None:
    """A real town again with houses of the game's size: each stands where
    most of the ground was built on, none on a slope, the bank or a road,
    and none alone in the open far from a road."""
    house = g.at(HOUSE)
    d_road = reach(g.at(ROAD))
    label, count = nd.label(house, np.ones((3, 3)))
    alone = np.zeros_like(house)
    for k in range(1, count + 1):
        one = label == k
        others = nd.binary_dilation(one, iterations=4) & house & ~one
        if d_road[one].min() > 5 and one.sum() <= 2 and not others.any():
            alone |= one
    old = house & ~alone
    g.t[house] = PLAIN
    good = ground_for(g, 1.5)
    sums = np.pad(old.astype(int).cumsum(0).cumsum(1), ((1, 0), (1, 0)))

    def wanted(x, y, w, h):
        n = sums[y + h, x + w] - sums[y, x + w] - sums[y + h, x] + sums[y, x]
        share = n / (w * h)
        if share < (0.25 if w * h == 4 else 0.6):
            return None
        front = 0.25 if d_road[y:y + h, x:x + w].min() < 2 else 0.0
        return share + front + {2: -0.5, 4: 0.0, 6: 0.12, 9: 0.1}[w * h] + mix(x, y, 95) % 100 / 1000

    done = lots(g, good, wanted, 1e9, nd.binary_dilation(old, np.ones((7, 7))))
    print(f"  {alone.sum()} cells stood alone; {done} cells of house of {house.sum()}")


def road_way(road_at, x: float, y: float, reach_: float):
    """How the nearest stretch of road runs at (x, y) in cells: radians
    clockwise from the x axis; None without a road within `reach_`."""
    d = np.hypot(road_at[:, 0] - x, road_at[:, 1] - y)
    if not len(d) or d.min() >= reach_:
        return None
    part = road_at[d < d.min() + TURN_PART]
    if len(part) < 3:
        return None
    q = part - part.mean(0)
    return 0.5 * math.atan2(2 * (q[:, 0] * q[:, 1]).sum(), (q[:, 0] ** 2).sum() - (q[:, 1] ** 2).sum())


def house_turn(road_at, x: int, y: int, w: int, h: int) -> float:
    """How far the view turns the house on these cells (radians, clockwise)."""
    way = road_way(road_at, x + w / 2, y + h / 2, TURN_REACH)
    if way is None:
        return 0.0
    most = MAX_TURN.get(w * h, 0.2)
    return max(-most, min(most, (way + math.pi / 4) % (math.pi / 2) - math.pi / 4))


def yard_of(g: Ground, x: int, y: int, w: int, h: int, d_road, free):
    """The yard of the house at (x, y): cells (x0, y0, x1, y1) and the way
    out of the house, on its side farthest from the road; None without room."""
    sides = []
    for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        for deep in (2, 1):
            x0, x1 = (x, x + w) if dx == 0 else ((x + w, x + w + deep) if dx > 0 else (x - deep, x))
            y0, y1 = (y, y + h) if dy == 0 else ((y + h, y + h + deep) if dy > 0 else (y - deep, y))
            if x0 < 0 or y0 < 0 or x1 > g.w or y1 > g.h or not free[y0:y1, x0:x1].all():
                continue
            away = float(d_road[y0:y1, x0:x1].mean()) - float(d_road[y:y + h, x:x + w].mean())
            if away > -0.5:
                sides.append((min(away, 3) + deep, x0, y0, x1, y1, dx, dy))
            break
    return max(sides)[1:] if sides else None


def settle(g: Ground, before, objects: list, belts=()) -> list:
    """Clears what stood about the old houses or is in the river now, and gives each new one a yard:
    a wall or fence round it with a gate, and a shed or a few things in it."""
    house = g.at(HOUSE)
    d_old, d_new, d_road = reach(before), reach(house), reach(g.at(ROAD))
    road, water = g.at(ROAD), g.at(WATER)
    road_at = np.argwhere(road)[:, ::-1] + 0.5
    soft = g.at(MARSH, MUD, SAND, CROPS, FORD)
    place = reach(g.at(POINT, HQ)) <= 1
    over = g.paved | road
    crossing = reach(g.at(BRIDGE, FORD)) <= 3
    walls = np.array([(o["x"], o["y"]) for o in objects if o["kind"] in ("low_wall", "fence")] or [(-1e9, -1e9)])
    cars = []

    def natural(o, rocks: int) -> None:
        o["kind"] = "rock" if mix(int(o["x"]), int(o["y"]), 98) % 100 < rocks else "log"
        o.pop("length", None)
        o.pop("depth", None)

    def stays(o) -> bool:
        x, y = int(o["x"] // CELL_M), int(o["y"] // CELL_M)
        if not (0 <= x < g.w and 0 <= y < g.h) or house[y, x] or water[y, x]:
            return False
        kind = o["kind"]
        if kind in MADE and place[y, x] and kind not in ("low_wall", "fence"):
            return False
        if kind in MADE and soft[y, x]:
            # Bare ground keeps the shelter, but as something that lies there.
            if g.at(CROPS, FORD)[y, x]:
                return False
            natural(o, 65)
            return True
        if over[y, x] and kind != "sandbag":
            # Only cars, far apart and along the road.
            if kind != "car" or not road[y, x] or crossing[y, x]:
                return False
            if any(math.hypot(o["x"] - a, o["y"] - b) < CAR_GAP_M for a, b in cars):
                return False
            way = road_way(road_at, x + 0.5, y + 0.5, 2.0)
            if way is not None:
                o["rot"] = round(math.degrees(way)) % 180
            cars.append((o["x"], o["y"]))
            return True
        if kind in YARD_KINDS and min(d_old[y, x], d_new[y, x]) <= 3:
            return False
        # A single piece of wall or a ruin out on the grass belongs to
        # nothing: rocks, a fallen tree or a haystack give the same shelter.
        if kind == "ruin" or (kind in ("low_wall", "fence") and (np.hypot(walls[:, 0] - o["x"], walls[:, 1] - o["y"]) < 16).sum() < 3):
            if kind == "ruin" and mix(int(o["x"]), int(o["y"]), 99) % 100 < 60:
                o["kind"] = "hay"
            else:
                natural(o, 65)
        return True

    out = [o for o in objects if stays(o)]
    cleared = len(objects) - len(out)
    free = g.at(PLAIN) & ~g.paved & g.play & ~g.worked & ~g.slope & (reach(g.at(POINT, HQ)) > 0.5)
    label, count = nd.label(house)
    new, yards = [], 0

    # Turned like the house now being settled, about its middle.
    pivot = [0.0, 0.0, 0.0]

    def turned(x: float, y: float) -> tuple:
        dx, dy = x - pivot[0], y - pivot[1]
        co, si = math.cos(pivot[2]), math.sin(pivot[2])
        return pivot[0] + dx * co - dy * si, pivot[1] + dx * si + dy * co

    def cell(x: float, y: float) -> tuple:
        return min(g.h - 1, max(0, int(y // CELL_M))), min(g.w - 1, max(0, int(x // CELL_M)))

    def put(kind: str, x: float, y: float, rot: int, **more) -> None:
        x, y = turned(x, y)
        at = cell(x, y)
        if over[at] or soft[at] or water[at] or house[at]:
            return
        new.append({"kind": kind, "x": round(x, 1), "y": round(y, 1), "rot": round(rot + math.degrees(pivot[2])) % 180, **more})

    for rows, cols in nd.find_objects(label):
        x, y, w, h = cols.start, rows.start, cols.stop - cols.start, rows.stop - rows.start
        yard = yard_of(g, x, y, w, h, d_road, free)
        if yard is None:
            continue
        yards += 1
        pivot[:] = [(x + w / 2) * CELL_M, (y + h / 2) * CELL_M, house_turn(road_at, x, y, w, h)]
        x0, y0, x1, y1, dx, dy = yard
        # Its neighbours keep a way through.
        free[max(0, y0 - 1):y1 + 1, max(0, x0 - 1):x1 + 1] = False
        n = mix(x, y, 96)
        kind = "low_wall" if n % 100 < 65 else "fence"
        left, top, right, foot = x0 * CELL_M + 2, y0 * CELL_M + 2, x1 * CELL_M - 2, y1 * CELL_M - 2
        lines = []
        if dy != 1:
            lines.append((left, top, right, top))
        if dy != -1:
            lines.append((left, foot, right, foot))
        if dx != 1:
            lines.append((left, top, left, foot))
        if dx != -1:
            lines.append((right, top, right, foot))
        gate = n // 128 % len(lines)
        for k, (ax, ay, bx, by) in enumerate(lines):
            # No wall right along the next house.
            mx, my = (ax + bx) / 2, (ay + by) / 2
            ox, oy = (0, math.copysign(16, my - (top + foot) / 2)) if ay == by else (math.copysign(16, mx - (left + right) / 2), 0)
            if any(house[cell(*turned(px + ox, py + oy))] for px, py in ((ax, ay), (mx, my), (bx, by))):
                continue
            length = math.hypot(bx - ax, by - ay)
            pieces = max(1, round(length / WALL_M))
            for q in range(pieces):
                if k == gate and q == pieces // 2:
                    continue
                t = (q + 0.5) / pieces
                put(kind, ax + (bx - ax) * t, ay + (by - ay) * t, 0 if ay == by else 90,
                    length=round(length / pieces, 1))
        # A shed in one corner, a car, crates, drums or hay in others.
        corners = [(left + 10, top + 9), (right - 10, foot - 9), (left + 10, foot - 9), (right - 10, top + 9)]
        if x1 - x0 < 2:
            corners = [((left + right) / 2, top + 9), ((left + right) / 2, foot - 9)]
        elif y1 - y0 < 2:
            corners = [(left + 10, (top + foot) / 2), (right - 10, (top + foot) / 2)]
        for k, (px, py) in enumerate(corners):
            r = mix(x + 3 * k, y - 5 * k, 97) % 100
            what = next((name for name, below in YARD_THINGS if r < below), None)
            if what:
                put(what, px, py, 0 if (r % 2 == 0) == (what != "car") or y1 - y0 < 2 else 90)
    # Rocks in the barest spots of the belts that need cover.
    bare = np.ones(house.shape, bool)
    for o in out + new:
        bare[cell(o["x"], o["y"])] = False
    bare = free & ~over & (reach(~bare) > 1.5)
    rocks = 0
    for y, x in np.argwhere(bare):
        n = mix(int(x), int(y), 95)
        if any(a <= x < b for a, b in belts) and n % 100 < BARE_ROCKS:
            rocks += 1
            out.append({"kind": "rock", "x": round((x + 0.2 + n // 128 % 7 * 0.1) * CELL_M, 1),
                        "y": round((y + 0.2 + n // 1024 % 7 * 0.1) * CELL_M, 1), "rot": n // 8192 % 180})
    print(f"  {rocks} rocks laid in bare spots")
    print(f"  {count} houses, {yards} with a yard; {cleared} objects cleared, {len(new)} put in yards")
    return out + new


def run(name: str, folder: str) -> None:
    g = Ground(name, folder)
    before = g.at(HOUSE)
    print(f"{name}: {before.sum()} cells of house")
    (build if name == "hegu" else redraw)(g)
    path = MAPS / name / "cover.json"
    objects = settle(g, before, json.loads(path.read_text(encoding="utf-8"))["objects"], BELTS.get(name, ()))
    Image.fromarray(g.t).save(MAPS / name / "terrain.png")
    write_cover(path, objects)
    print(f"  now {g.at(HOUSE).sum()} cells of house, {len(objects)} objects")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for m in sys.argv[2:] or ["hegu", "hewan"]:
        run(m, sys.argv[1])
