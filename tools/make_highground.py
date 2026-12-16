"""Builds maps/gaotai (高台, 192x192): a high-ground map with explicit ramps.

Point-symmetric (180 degrees about the centre), HQs in opposite corners
(player south-west, enemy north-east). Everything for the player half is
drawn once, the arrays are turned 180 degrees and the same half is drawn
again for the enemy; the centre and the two flank hills sit on the line
between the halves.

Height PNG greys: 0 / 85 / 170 / 255 are levels 0-3; 42 / 127 / 212 are ramp
cells up to level 1 / 2 / 3 (map.json "cliffs": "ramps": any other step
between levels is a cliff).

    python tools/make_highground.py
"""
from pathlib import Path
import math

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DST = ROOT / "maps" / "gaotai"
N = 192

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

LEVEL = [0, 85, 170, 255]
RAMP = [None, 42, 127, 212]  # RAMP[k]: ramp cell up to level k

# Player HQ corner; the stream arcs around it at this radius.
CORNER = (0.0, 191.0)
STREAM_R = 95.0


class Canvas:
    def __init__(self) -> None:
        self.t = np.zeros((N, N, 3), np.uint8)
        self.t[:, :] = PLAIN
        self.h = np.zeros((N, N), np.uint8)

    def turn(self) -> None:
        self.t = self.t[::-1, ::-1].copy()
        self.h = self.h[::-1, ::-1].copy()

    def is_(self, x: int, y: int, col) -> bool:
        return tuple(self.t[y, x]) == col

    def rect(self, x0: int, y0: int, w: int, hgt: int, col=None, grey=None) -> None:
        for y in range(y0, y0 + hgt):
            for x in range(x0, x0 + w):
                if 0 <= x < N and 0 <= y < N:
                    if col is not None:
                        self.t[y, x] = col
                    if grey is not None:
                        self.h[y, x] = grey

    def disc(self, cx: float, cy: float, r: float, col=None, grey=None, keep=(), only=None) -> None:
        for y in range(max(0, int(cy - r - 1)), min(N, int(cy + r + 2))):
            for x in range(max(0, int(cx - r - 1)), min(N, int(cx + r + 2))):
                if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                    cur = tuple(self.t[y, x])
                    if col is not None and cur not in keep and (only is None or cur == only):
                        self.t[y, x] = col
                    if grey is not None:
                        self.h[y, x] = grey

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
                        if not (0 <= x < N and 0 <= y < N):
                            continue
                        cur = tuple(self.t[y, x])
                        if cur in (WATER, BRIDGE):
                            self.t[y, x] = BRIDGE
                        elif cur not in (POI, HQ, PLAYER_SPAWN, ENEMY_SPAWN):
                            self.t[y, x] = ROAD


def arc(r: float, deg: float):
    a = math.radians(deg)
    return CORNER[0] + r * math.cos(a), CORNER[1] - r * math.sin(a)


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
            if ix + iy >= cut:
                c.h[y, x] = LEVEL[level]


def mound(c: Canvas, cx: float, cy: float, r: float) -> None:
    """A soft level-1 hill: ramp all round, so it is walkable from anywhere."""
    c.disc(cx, cy, r, grey=RAMP[1])
    c.disc(cx, cy, r - 2, grey=LEVEL[1])


def village(c: Canvas, cx: int, cy: int) -> None:
    for ox, oy in [(-7, -7), (3, -8), (-8, 3), (4, 4), (-2, 6), (6, -2)]:
        c.rect(cx + ox, cy + oy, 3, 3, col=BUILDING)


def heights_half(c: Canvas) -> None:
    # Home terrace (level 1) in the corner, two ramps out.
    plateau(c, 0, 148, 44, 44, 1, cut=0)
    for y in range(148, 160):
        for x in range(32, 44):
            if (x - 32) + (159 - y) >= 12:
                c.h[y, x] = LEVEL[0]
    ramp_out(c, 44, 168, 2, 5, 1, 0, 1)    # east
    ramp_out(c, 12, 147, 5, 2, 0, -1, 1)   # north
    # North-west flank hill (level 2) on the dividing line; south ramp faces
    # the player, east ramp faces the enemy.
    plateau(c, 24, 22, 26, 26, 2, cut=6)
    ramp_out(c, 34, 48, 5, 1, 0, 1, 2)     # south
    ramp_out(c, 50, 33, 1, 5, 1, 0, 2)     # east
    # Centre plateau ramps: west and north here, east and south from the turn.
    ramp_out(c, 81, 94, 1, 4, -1, 0, 2)
    ramp_out(c, 94, 81, 4, 1, 0, -1, 2)
    # Peak ramp (level 2 -> 3), north here, south from the turn.
    ramp_out(c, 94, 90, 4, 1, 0, -1, 3, bottom=2)
    # A soft mound overlooking the ford.
    mound(c, 52, 136, 7)


def terrain_half(c: Canvas, side_spawn) -> None:
    # Stream arc around the home corner, three cells wide.
    for y in range(N):
        for x in range(N):
            d = math.hypot(x + 0.5 - CORNER[0], y + 0.5 - CORNER[1])
            if STREAM_R - 1.5 <= d <= STREAM_R + 1.5 and c.h[y, x] == 0:
                c.t[y, x] = WATER
    fx, fy = arc(STREAM_R, 45)
    c.disc(fx, fy, 3.2, col=FORD, keep=(PLAIN, FOREST, ROAD))
    # Forests (player half).
    for fx_, fy_, r in [(70, 150, 6), (28, 118, 5), (60, 96, 5), (100, 128, 6), (12, 70, 6),
                        (128, 176, 6), (40, 62, 4), (75, 182, 5), (6, 112, 4)]:
        c.disc(fx_, fy_, r, col=FOREST, only=PLAIN)
    # Villages.
    village(c, 111, 151)
    village(c, 40, 80)
    # Roads: HQ -> east ramp -> bridge -> village -> SE hill; HQ -> north ramp
    # -> bridge -> village -> NW hill; a track from the ford to the centre.
    c.road([(26, 170), (60, 170), arc(STREAM_R, 18), (111, 150), (126, 156), (137, 156)])
    c.road([(14, 165), (14, 128), arc(STREAM_R, 72), (40, 80), (36, 58), (36, 30), (60, 35), (80, 40)])
    c.road([(52, 170), (52, 145), (fx, fy), (79, 105), (80, 96)], width=1)
    # Points: two at home, two villages, the NW hill; the centre is drawn once.
    for px, py in [(50, 176), (14, 132), (110, 151), (39, 79), (35, 33)]:
        c.rect(px, py, 4, 4, col=POI)
    # Spawn zone on the terrace, HQ at its inner corner.
    c.rect(0, 166, 26, 26, col=side_spawn)
    c.rect(18, 168, 4, 5, col=HQ)


def main() -> None:
    c = Canvas()
    # Centre plateau (level 2) and peak (level 3) are symmetric already.
    plateau(c, 82, 82, 28, 28, 2, cut=6)
    plateau(c, 91, 91, 10, 10, 3, cut=2)
    heights_half(c)
    c.turn()
    heights_half(c)
    c.turn()
    terrain_half(c, PLAYER_SPAWN)
    c.turn()
    terrain_half(c, ENEMY_SPAWN)
    c.turn()
    c.rect(94, 94, 4, 4, col=POI)
    DST.mkdir(exist_ok=True)
    Image.fromarray(c.t).save(DST / "terrain.png")
    Image.fromarray(np.dstack([c.h, c.h, c.h])).save(DST / "height.png")
    print("wrote", DST)


if __name__ == "__main__":
    main()
