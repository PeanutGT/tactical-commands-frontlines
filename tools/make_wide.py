"""Builds maps/hegu (河谷, 384x128): the wide front of Phase 2.

Point-symmetric (180 degrees about the centre). The player HQ sits on a
terrace at the west end, the enemy at the east end, and a river with three
bridges and two fords runs north-south down the middle. Each half has, from
the HQ outwards:

  rear line     a village on the main road (a start point)
  middle line   two level-2 ridges with a pass between them; a town in the
                pass (a start point) and a point on each ridge
  forward line  a hill on the north flank, a farm village on the south flank
  river         bridge town in the centre (drawn once); the north and south
                bridges belong to the halves' flank roads

Three lanes run east-west (north road, main road, south road) with cross
roads behind each line, hedgerow belts and woods between the lines, and old
trench lines with wire on the forward slopes.

Height PNG greys: 0 / 85 / 170 / 255 are levels 0-3; 42 / 127 / 212 are ramp
cells up to level 1 / 2 / 3 (map.json "cliffs": "ramps").

    python tools/make_wide.py

maps/hegu is now built by tools/make_hegu_rework.py (map format v3, task 9);
running this script again brings back the old Phase 2 layout. The helpers
here (Canvas, plateau, ramp_out, town, ...) are shared with that script.
"""
from pathlib import Path
import math

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DST = ROOT / "maps" / "hegu"
W = 384
H = 128

PLAIN = (0, 200, 0)
FOREST = (0, 100, 0)
ROAD = (128, 128, 128)
WATER = (0, 0, 255)
BUILDING = (0, 0, 0)
POI = (255, 255, 0)
ENEMY_SPAWN = (255, 0, 0)
PLAYER_SPAWN = (0, 200, 255)
HQ = (255, 0, 255)
BRIDGE = (160, 82, 45)
FORD = (120, 170, 200)

NO_WORK = (0, 0, 0)
TRENCH = (139, 69, 19)
WIRE = (255, 255, 255)
MG_NEST = (255, 128, 0)
OBS_POST = (128, 0, 255)

LEVEL = [0, 85, 170, 255]
RAMP = [None, 42, 127, 212]  # RAMP[k]: ramp cell up to level k

KEEP = (POI, HQ, PLAYER_SPAWN, ENEMY_SPAWN)


def river_x(y: float) -> float:
    """Centre line of the river; odd about the map centre, so the river is
    its own 180-degree image."""
    t = (y + 0.5 - H / 2) / H
    return W / 2 + 7.0 * math.sin(t * 2.0 * math.pi)


class Canvas:
    def __init__(self) -> None:
        self.t = np.zeros((H, W, 3), np.uint8)
        self.t[:, :] = PLAIN
        self.h = np.zeros((H, W), np.uint8)
        self.w = np.zeros((H, W, 3), np.uint8)

    def turn(self) -> None:
        self.t = self.t[::-1, ::-1].copy()
        self.h = self.h[::-1, ::-1].copy()
        self.w = self.w[::-1, ::-1].copy()

    def inside(self, x: int, y: int) -> bool:
        return 0 <= x < W and 0 <= y < H

    def rect(self, x0: int, y0: int, w: int, hgt: int, col=None, grey=None, work=None) -> None:
        for y in range(y0, y0 + hgt):
            for x in range(x0, x0 + w):
                if self.inside(x, y):
                    if col is not None:
                        self.t[y, x] = col
                    if grey is not None:
                        self.h[y, x] = grey
                    if work is not None:
                        self.w[y, x] = work

    def disc(self, cx: float, cy: float, r: float, col=None, grey=None, only=None) -> None:
        for y in range(max(0, int(cy - r - 1)), min(H, int(cy + r + 2))):
            for x in range(max(0, int(cx - r - 1)), min(W, int(cx + r + 2))):
                if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                    cur = tuple(self.t[y, x])
                    if col is not None and (only is None or cur == only):
                        self.t[y, x] = col
                    if grey is not None:
                        self.h[y, x] = grey

    def blob(self, cx: float, cy: float, rx: float, ry: float, col, seed: int) -> None:
        """Irregular wood: an ellipse with a wobbly edge, only over plain."""
        for y in range(max(0, int(cy - ry - 2)), min(H, int(cy + ry + 3))):
            for x in range(max(0, int(cx - rx - 2)), min(W, int(cx + rx + 3))):
                dx = (x + 0.5 - cx) / rx
                dy = (y + 0.5 - cy) / ry
                a = math.atan2(dy, dx)
                edge = 1.0 + 0.18 * math.sin(3 * a + seed) + 0.1 * math.sin(7 * a + seed * 2)
                if dx * dx + dy * dy <= edge * edge and tuple(self.t[y, x]) == PLAIN:
                    self.t[y, x] = col

    def line(self, pts, col, width: int = 1, gaps=()) -> None:
        """Polyline of `col` over plain only (hedgerows); `gaps` are (x, y, r)
        circles left open for crossings."""
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
            for s in range(steps + 1):
                fx = x0 + (x1 - x0) * s / steps
                fy = y0 + (y1 - y0) * s / steps
                if any((fx - gx) ** 2 + (fy - gy) ** 2 <= gr * gr for gx, gy, gr in gaps):
                    continue
                for d in range(width):
                    x, y = int(fx) + d, int(fy)
                    if self.inside(x, y) and tuple(self.t[y, x]) == PLAIN:
                        self.t[y, x] = col

    def road(self, pts, width: int = 2) -> None:
        """Polyline of road; water under it becomes bridge deck."""
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
            for s in range(steps + 1):
                fx = x0 + (x1 - x0) * s / steps
                fy = y0 + (y1 - y0) * s / steps
                for dy in range(width):
                    for dx in range(width):
                        x, y = int(fx) + dx, int(fy) + dy
                        if not self.inside(x, y):
                            continue
                        cur = tuple(self.t[y, x])
                        if cur in (WATER, BRIDGE):
                            self.t[y, x] = BRIDGE
                        elif cur not in KEEP:
                            self.t[y, x] = ROAD

    def works_line(self, pts, work) -> None:
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
            for s in range(steps + 1):
                x = int(x0 + (x1 - x0) * s / steps)
                y = int(y0 + (y1 - y0) * s / steps)
                if self.inside(x, y) and tuple(self.t[y, x]) in (PLAIN, FOREST):
                    self.w[y, x] = work


def ramp_out(c: Canvas, x0: int, y0: int, w: int, hgt: int, dx: int, dy: int, top: int,
             bottom: int = 0) -> None:
    """A ramp strip leaving a level-`top` edge down to level `bottom`: `w` x
    `hgt` cells starting at (x0, y0) next to the edge, stepping outwards by
    (dx, dy) per row. Each level down takes two rows of ramp cells."""
    rows = []
    for k in range(top, bottom, -1):
        rows += [RAMP[k], RAMP[k]]
    for i, grey in enumerate(rows):
        c.rect(x0 + dx * i, y0 + dy * i, w, hgt, grey=grey)


def plateau(c: Canvas, x0: int, y0: int, w: int, hgt: int, level: int, cut: int = 4) -> None:
    """Rectangle of one level with its corners cut off diagonally."""
    for y in range(y0, y0 + hgt):
        for x in range(x0, x0 + w):
            ix = min(x - x0, x0 + w - 1 - x)
            iy = min(y - y0, y0 + hgt - 1 - y)
            if ix + iy >= cut and c.inside(x, y):
                c.h[y, x] = LEVEL[level]


def mound(c: Canvas, cx: float, cy: float, r: float) -> None:
    """A soft level-1 hill: ramp all round, so it is walkable from anywhere."""
    c.disc(cx, cy, r, grey=RAMP[1])
    c.disc(cx, cy, r - 2, grey=LEVEL[1])


def town(c: Canvas, cx: int, cy: int, blocks) -> None:
    """Houses as 3x3 (or given) blocks around a centre; streets stay open."""
    for b in blocks:
        ox, oy = b[0], b[1]
        bw = b[2] if len(b) > 2 else 3
        bh = b[3] if len(b) > 3 else 3
        for y in range(cy + oy, cy + oy + bh):
            for x in range(cx + ox, cx + ox + bw):
                if c.inside(x, y) and tuple(c.t[y, x]) in (PLAIN, FOREST):
                    c.t[y, x] = BUILDING


SMALL_VILLAGE = [(-7, -6), (3, -7), (-8, 3), (4, 4), (-2, 6), (6, -2)]
TOWN = [(-11, -9, 4, 3), (-5, -10), (4, -9, 4, 3), (10, -6), (-12, -2), (-10, 5, 3, 4),
        (-4, 6, 4, 3), (5, 5), (11, 3, 3, 4), (-6, -5, 2, 2), (6, -4, 2, 2)]
FARM = [(-6, -5, 4, 3), (3, -6), (-5, 4), (4, 3, 4, 3)]


def heights_half(c: Canvas) -> None:
    # Home terrace (level 1) at the west end; ramps east, north-east, south-east.
    plateau(c, 0, 40, 30, 48, 1, cut=6)
    ramp_out(c, 30, 58, 1, 12, 1, 0, 1)    # east, main road
    ramp_out(c, 14, 39, 6, 1, 0, -1, 1)    # north
    ramp_out(c, 14, 88, 6, 1, 0, 1, 1)     # south
    # Middle line: north and south ridges (level 2) with the pass between.
    plateau(c, 98, 24, 16, 32, 2, cut=5)
    plateau(c, 98, 72, 16, 30, 2, cut=5)
    ramp_out(c, 97, 32, 1, 5, -1, 0, 2)    # north ridge, west (home side)
    ramp_out(c, 114, 46, 1, 5, 1, 0, 2)    # north ridge, east (forward)
    ramp_out(c, 103, 23, 5, 1, 0, -1, 2)   # north ridge, north end
    ramp_out(c, 97, 90, 1, 5, -1, 0, 2)    # south ridge, west
    ramp_out(c, 114, 76, 1, 5, 1, 0, 2)    # south ridge, east
    ramp_out(c, 103, 102, 5, 1, 0, 1, 2)   # south ridge, south end
    # Forward line: north flank hill (level 2 with a level-1 shoulder).
    plateau(c, 148, 4, 22, 22, 1, cut=4)
    plateau(c, 152, 8, 14, 14, 2, cut=3)
    ramp_out(c, 156, 22, 5, 1, 0, 1, 2, bottom=1)   # top, south
    ramp_out(c, 156, 26, 5, 1, 0, 1, 1)             # shoulder, south
    ramp_out(c, 147, 12, 1, 5, -1, 0, 1)            # shoulder, west
    # Soft mounds: one over the south farm, one between the lines.
    mound(c, 140, 112, 6)
    mound(c, 66, 30, 6)
    mound(c, 80, 78, 5)
    mound(c, 176, 70, 5)
    mound(c, 132, 66, 4)
    mound(c, 40, 118, 5)


def river(c: Canvas) -> None:
    for y in range(H):
        x0 = river_x(y)
        for x in range(int(x0) - 4, int(x0) + 5):
            if abs(x + 0.5 - x0) <= 2.2 and c.inside(x, y):
                c.t[y, x] = WATER


def terrain_half(c: Canvas, spawn) -> None:
    # Reed bank on this half's (west) side of the river, broken every few
    # cells so infantry can reach the water's edge.
    for y in range(H):
        x = int(river_x(y) - 3.6)
        if c.inside(x, y) and tuple(c.t[y, x]) == PLAIN and y % 7 not in (0, 1):
            c.t[y, x] = FOREST
            if y % 3 == 0 and tuple(c.t[y, x - 1]) == PLAIN:
                c.t[y, x - 1] = FOREST
    # Woods between the lines (irregular), more on the flanks.
    for i, (fx, fy, rx, ry) in enumerate([
            (46, 16, 9, 6), (44, 110, 8, 6), (78, 52, 5, 4), (82, 98, 6, 5),
            (128, 22, 7, 5), (126, 100, 6, 7), (134, 60, 4, 4), (172, 48, 5, 7),
            (166, 86, 6, 5), (180, 112, 5, 4), (12, 8, 6, 4), (14, 120, 7, 4)]):
        c.blob(fx, fy, rx, ry, FOREST, i + 3)
    # Copses: small cover for a squad or two all over the open field.
    for i, (fx, fy) in enumerate([
            (36, 50), (38, 78), (64, 44), (62, 84), (86, 30), (84, 120), (120, 36),
            (122, 90), (148, 50), (150, 76), (164, 56), (178, 76), (168, 118), (100, 4),
            (60, 4), (132, 4), (176, 6), (110, 122), (24, 30), (26, 98), (180, 96)]):
        c.blob(fx, fy, 2.5 + (i % 3) * 0.7, 2.0 + (i % 2) * 0.8, FOREST, i + 20)
    # Orchards by the villages: rows of trees with lanes between.
    for ox, oy in [(60, 72), (112, 50), (156, 112)]:
        for k in range(4):
            c.line([(ox, oy + k * 2), (ox + 7, oy + k * 2)], FOREST, 1)
    # Hedgerow belts across the field (bocage), with gaps for the roads.
    c.line([(72, 6), (74, 40), (71, 60)], FOREST, 1, gaps=[(73, 18, 3), (72, 52, 3)])
    c.line([(72, 70), (74, 92), (72, 122)], FOREST, 1, gaps=[(73, 82, 3), (72, 108, 3)])
    c.line([(140, 30), (138, 50)], FOREST, 1, gaps=[(139, 40, 2)])
    c.line([(140, 76), (142, 96)], FOREST, 1, gaps=[(141, 86, 2)])
    c.line([(150, 40), (176, 40)], FOREST, 1, gaps=[(162, 40, 3)])
    c.line([(146, 92), (172, 94)], FOREST, 1, gaps=[(158, 93, 3)])
    c.line([(40, 36), (60, 36)], FOREST, 1, gaps=[(50, 36, 3)])
    c.line([(40, 92), (60, 92)], FOREST, 1, gaps=[(50, 92, 3)])
    # A ford north of the centre (the other half's ford lies south of it).
    c.disc(river_x(40), 40.5, 2.6, col=FORD, only=WATER)
    # A pond on the south flank behind the forward line.
    c.disc(118, 118, 4.5, col=WATER, only=PLAIN)

    # Roads. Main road: HQ -> east ramp -> rear village -> pass town -> the
    # bridge town at the centre (meets the other half's main road there).
    c.road([(16, 63), (40, 63), (54, 63), (88, 64), (106, 63), (130, 62), (160, 63), (192, 63)], 2)
    # North road: HQ north ramp -> north wood edge -> past the north ridge ->
    # north hill foot -> north bridge.
    c.road([(16, 38), (16, 22), (40, 20), (73, 18), (96, 14), (120, 12), (144, 28),
            (170, 30), (river_x(20) + 4, 20)], 2)
    # South road: HQ south ramp -> farm village -> south bridge.
    c.road([(16, 90), (16, 104), (44, 102), (72, 108), (100, 112), (128, 108), (150, 104),
            (172, 108), (river_x(108) + 4, 108)], 2)
    # Cross roads behind each line (north-south), tracks one cell wide.
    c.road([(54, 20), (54, 63), (54, 102)], 1)
    c.road([(92, 14), (92, 112)], 1)
    c.road([(144, 28), (139, 63), (150, 104)], 1)
    # Tracks up the ridges and the hill.
    c.road([(116, 48), (130, 50), (139, 52)], 1)
    c.road([(116, 78), (130, 80), (140, 80)], 1)
    c.road([(158, 28), (158, 40), (160, 63)], 1)

    # Settlements.
    town(c, 54, 63, SMALL_VILLAGE)       # rear village
    town(c, 106, 63, TOWN)               # pass town
    town(c, 150, 104, FARM)              # south farm
    town(c, 30, 20, [(-3, -3), (2, 2)])  # hamlets off the flank roads
    town(c, 32, 104, [(-3, -2), (2, 2)])
    town(c, 176, 30, [(-2, -3), (2, 1)])
    town(c, 166, 72, [(-3, -2), (1, 1), (-2, 3)])

    # Points: rear village, the pass town, both ridges, north hill, farm.
    for px, py in [(53, 58), (105, 66), (104, 38), (104, 86), (157, 13), (149, 103)]:
        c.rect(px, py, 4, 4, col=POI)

    # Old works on the forward slopes: trench lines on both ridges facing
    # east, wire before the pass, an observation post on the north hill, a
    # machine-gun nest on the south ridge.
    c.works_line([(115, 28), (116, 44)], TRENCH)
    c.works_line([(115, 82), (116, 98)], TRENCH)
    c.works_line([(120, 56), (120, 70)], WIRE)
    c.works_line([(168, 22), (170, 34)], TRENCH)
    c.rect(160, 10, 1, 1, work=OBS_POST)
    c.rect(110, 94, 1, 1, work=MG_NEST)

    # Spawn zone on the terrace, HQ near its east edge.
    c.rect(2, 48, 18, 32, col=spawn)
    c.rect(20, 61, 4, 5, col=HQ)


def main() -> None:
    c = Canvas()
    heights_half(c)
    c.turn()
    heights_half(c)
    c.turn()
    river(c)
    terrain_half(c, PLAYER_SPAWN)
    c.turn()
    terrain_half(c, ENEMY_SPAWN)
    c.turn()
    # Bridge town around the centre bridge, drawn once (symmetric blocks).
    cx, cy = W // 2, H // 2
    for ox, oy in [(-14, -8), (-12, 3), (-8, -10), (-9, 6)]:
        for sx, sy in [(ox, oy), (-ox - 3, -oy - 3)]:
            town(c, cx, cy, [(sx, sy)])
    c.rect(cx - 2, cy - 2, 4, 4, col=POI)
    DST.mkdir(exist_ok=True)
    Image.fromarray(c.t).save(DST / "terrain.png")
    Image.fromarray(np.dstack([c.h, c.h, c.h])).save(DST / "height.png")
    Image.fromarray(c.w).save(DST / "works.png")
    print("wrote", DST)


if __name__ == "__main__":
    main()
