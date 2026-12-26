"""Builds the town, farm and factory buildings of the 3D view in Blender and
writes art/models/buildings.glb (one mesh per model and its plain "_lod", as
BuildingKinds and Scenery3D look them up). The first fifteen buildings are in
make_scenery.py, which also has the vertex data, parts and paints used here.

    blender -b --factory-startup -P tools/blender/make_buildings.py [-- <folder for pictures>]

Models are drawn here in the cells they take up on the map: a 2 x 2, b 3 x 2
(long side along x) and c 3 x 3 cells, fronts to the south (+z), centred on
the origin. Scenery3D stretches building models to their ground (LAID), so
they are written that much smaller. One metre of the real thing is M cells: cells
are 30 m on the maps grown 1.5 times, and vehicles are drawn 4.4 times life size.
A storey is 3 m, a door 2.1 m.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
import make_scenery as ms
from make_scenery import (BRICK, BRICK_D, CONCRETE, CONCRETE_D, DARK, EARTH, FRAME, GLASS, GRAVEL, HAY, HAY_D, LEAF, LEAF_A, LEAF_B, LEAF_C, METAL,
                          PLAIN, PLASTER, PLASTER_D, ROOF, ROOF_C, ROOF_D, ROOT, RUST, STONE, STONE_D, STONE_L, WALL, WOOD, WOOD_D, WOOD_L, Model, rgb)

OUT = ROOT / "art" / "models" / "buildings.glb"
M = 4.4 / 30.0
FLOOR = 3.0 * M
# Depth of the foundations: a slope climbs 0.75 under a building.
FOOT = 0.85
# Footprint on the map (cells) and how much Scenery3D stretches it (x, up, z).
GROUND = {"a": (2, 2), "b": (3, 2), "c": (3, 3)}
LAID = {"a": (2.0, 1.7, 2.0), "b": (1.5, 1.7, 2.0), "c": (1.5, 1.45, 1.5)}

CREAM, OCHRE, ROSE, SAGE, SKY = rgb("dccfae"), rgb("c9a56a"), rgb("bf8a76"), rgb("a3ab8c"), rgb("9fb0b8")
WHITE, SHEET, SHEET_D, STEEL = rgb("dedbd0"), rgb("9aa3a6"), rgb("767f83"), rgb("5f686c")
PAVING, TAR, GRASS, ROOFING = rgb("a19d93"), rgb("62625f"), rgb("7c8b50"), rgb("a8a297")
RED, BLUE, GREEN, YELLOW = rgb("a8402f"), rgb("4a6f8c"), rgb("4f6d50"), rgb("c79a35")
GLASS_L = rgb("52697a")
YARD = rgb("a39d90")


def blend(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def on_wall(x, z, side):
    """(along the wall, up, out from it) -> a point, for a wall facing `side`."""
    return {0: lambda u, v, o: (x + u, v, z + o), 1: lambda u, v, o: (x + o, v, z - u), 2: lambda u, v, o: (x - u, v, z - o), 3: lambda u, v, o: (x - o, v, z + u)}[side]


class Big(Model):
    """A model drawn in map cells."""

    # Sides whose windows and doors get bars, sills and steps close up.
    fine = (0, 1, 2, 3)

    def __init__(self, name, seed, size):
        super().__init__(name, seed)
        self.size = size
        self.paved = 0
        self.ground = [9.0, -9.0, 9.0, -9.0]

    def stands_on(self, x, z, lx, lz):
        g = self.ground
        self.ground = [min(g[0], x - lx / 2), max(g[1], x + lx / 2), min(g[2], z - lz / 2), max(g[3], z + lz / 2)]

    def foundation(self):
        """Under it all, out of sight on level ground: Scenery3D sets the
        model on the highest corner of a slope."""
        a, b, c, d = self.ground
        self.box((a + b) / 2, -FOOT, (c + d) / 2, b - a, FOOT - 0.012, d - c, STONE, top=PAVING)

    def make(self):
        kx, ky, kz = LAID[self.size]
        self.v = [type(p)((p.x / kx, p.y / kz, p.z / ky)) for p in self.v]
        return super().make()

    # -- parts --
    def block(self, x, z, lx, lz, h, col, y=0.0, part=WALL, base=STONE_D):
        if y == 0.0:
            self.stands_on(x, z, lx, lz)
            self.box(x, 0, z, lx + 0.03, 0.07, lz + 0.03, base)
        # In three courses: the shade at the foot and under the eaves stays there.
        low, high = min(0.2, h * 0.3), min(0.15, h * 0.25)
        a, b = lx / 2, lz / 2
        ring = [(x - a, z - b), (x + a, z - b), (x + a, z + b), (x - a, z + b)]
        for y0, y1 in ((0, low), (low, h - high), (h - high, h)):
            for k in range(4):
                n = (k + 1) % 4
                self.face([(ring[n][0], y + y0, ring[n][1]), (ring[k][0], y + y0, ring[k][1]), (ring[k][0], y + y1, ring[k][1]), (ring[n][0], y + y1, ring[n][1])], col, part, jit=0.0)
        self.face([(q[0], y + h, q[1]) for q in ring[::-1]], col, part)

    def pane(self, x, y, z, w, h, side, col=GLASS, frame=FRAME):
        """Flat window: 0 south, 1 east, 2 north, 3 west; y its sill."""
        for grow, off, c in (((0.022, 0.012, frame), (0.0, 0.018, col)) if frame else ((0.0, 0.014, col),)):
            a, lo, hi = w / 2 + grow, y - grow, y + h + grow
            p = [(-a, lo), (a, lo), (a, hi), (-a, hi)]
            q = {0: lambda u, v: (x + u, v, z + off), 1: lambda u, v: (x + off, v, z - u),
                 2: lambda u, v: (x - u, v, z - off), 3: lambda u, v: (x - off, v, z + u)}[side]
            self.face([q(u, v) for u, v in p], c, jit=0.1 if c is col else 0.02)
        if frame and side in self.fine and not ms.FAR:
            keep, self.casts = self.casts, False
            self.trim(x, y, z, w, h, side, col, frame)
            self.casts = keep

    def trim(self, x, y, z, w, h, side, col, frame):
        at = on_wall(x, z, side)

        def bar(u, v, a, b, o, c):
            self.face([at(u - a, v - b, o), at(u + a, v - b, o), at(u + a, v + b, o), at(u - a, v + b, o)], c, jit=0.02)

        def shelf(lo, hi, a, o, c):
            self.face([at(-a, lo, o), at(a, lo, o), at(a, hi, o), at(-a, hi, o)], c, jit=0.02)
            self.face([at(-a, hi, o), at(a, hi, o), at(a, hi, 0), at(-a, hi, 0)], c, jit=0.02)

        if col in (GLASS, GLASS_L):
            for k in range(1, max(2, round(w / 0.09))):
                bar((k / max(2, round(w / 0.09)) - 0.5) * w, y + h / 2, 0.007, h / 2, 0.024, frame)
            bar(0, y + h * 0.62, w / 2, 0.007, 0.024, frame)
            shelf(y - 0.045, y - 0.015, w / 2 + 0.04, 0.045, STONE_L)
            shelf(y + h + 0.02, y + h + 0.045, w / 2 + 0.035, 0.032, STONE_L)
        elif y < 0.1:
            shelf(0.0, 0.03, w / 2 + 0.05, 0.09, STONE)
            shelf(y + h + 0.02, y + h + 0.05, w / 2 + 0.06, 0.06, STONE_L)
            for s in (-1, 1):
                for v in (0.27, 0.7):
                    bar(s * w * 0.23, y + h * v, w * 0.16, h * 0.15, 0.024, blend(col, WHITE, 0.14))

    def wall_of(self, x, z, lx, lz, side):
        """Middle of a box's side, its length and the way along it."""
        return {0: (x, z + lz / 2, lx, 1, 0), 1: (x + lx / 2, z, lz, 0, -1), 2: (x, z - lz / 2, lx, -1, 0), 3: (x - lx / 2, z, lz, 0, 1)}[side]

    def windows(self, x, z, lx, lz, floors, y=0.14, w=0.17, h=0.21, every=0.36, sides=(0, 1, 2, 3), storey=FLOOR, col=GLASS, frame=FRAME, wall=PLASTER, skip=()):
        """Rows of windows round a box. From afar each storey is one band."""
        for side in sides:
            cx, cz, length, ux, uz = self.wall_of(x, z, lx, lz, side)
            n = max(1, round((length - 0.08) / every))
            for f in range(floors):
                if ms.FAR:
                    self.pane(cx, y + f * storey, cz, length - 0.12, h, side, blend(col, wall, 0.45), None)
                    continue
                for k in range(n):
                    if (f, side, k) in skip:
                        continue
                    u = ((k + 0.5) / n - 0.5) * (length - 0.08)
                    self.pane(cx + ux * u, y + f * storey, cz + uz * u, w, h, side, col, frame)

    def bands(self, x, z, lx, lz, floors, y=0.14, h=0.24, sides=(0, 1, 2, 3), storey=FLOOR, col=GLASS_L):
        """Windows in long strips, with posts close up."""
        for side in sides:
            cx, cz, length, ux, uz = self.wall_of(x, z, lx, lz, side)
            for f in range(floors):
                self.pane(cx, y + f * storey, cz, length - 0.1, h, side, col, None)
                if ms.FAR:
                    continue
                n = round(length / 0.3)
                for k in range(1, n):
                    u = (k / n - 0.5) * (length - 0.1)
                    self.box(cx + ux * u, y + f * storey, cz + uz * u, 0.045 if ux else 0.04, h, 0.04 if ux else 0.045, WHITE)

    def entry(self, x, z, side=0, w=0.17, h=0.31, col=WOOD_D):
        self.pane(x, 0.02, z, w, h, side, col, STONE_L)

    def shutter(self, x, z, w, h, side=0, col=SHEET, y=0.02):
        """Roller door."""
        self.pane(x, y, z, w, h, side, col, STEEL)
        if ms.FAR:
            return
        for k in range(1, 5):
            self.pane(x, y + h * k / 5, z + (0.004 if side == 0 else 0), w, 0.012, side, STEEL, None)

    def level(self, x, z, lx, lz, y, col, n=3):
        """Level ground or roof: a narrow border takes the shade of what
        stands round it, so that the rest stays light."""
        def cuts(mid, length):
            rim = min(0.1, length * 0.2)
            a = mid - length / 2
            return [a] + [a + rim + (length - 2 * rim) * k / n for k in range(n + 1)] + [a + length]
        xs, zs = cuts(x, lx), cuts(z, lz)
        for a, b in zip(xs, xs[1:]):
            for c, d in zip(zs, zs[1:]):
                self.face([(a, y, d), (b, y, d), (b, y, c), (a, y, c)], col, jit=0.02)

    def flat(self, x, y, z, lx, lz, col=ROOFING, edge=CONCRETE, lip=0.07):
        self.level(x, z, lx, lz, y + 0.008, col, 1 if ms.FAR else 3)
        t = 0.05
        for s in (-1, 1):
            self.box(x, y - 0.02, z + s * (lz / 2 - t / 2 + 0.012), lx + 0.024, lip + 0.02, t, edge)
            self.box(x + s * (lx / 2 - t / 2 + 0.012), y - 0.02, z, t, lip + 0.02, lz - 2 * t + 0.024, edge)

    def pitched(self, x, y, z, lx, lz, rise, wall, along="x", courses=6, over=0.06, **kw):
        self.gable(x, y, z, lx, lz, rise, over=over, courses=courses, wall=wall, along=along, **kw)

    def units(self, y, *spots):
        """Machines on a roof."""
        if ms.FAR:
            return
        for x, z in spots:
            self.box(x, y, z, 0.2, 0.12, 0.17, SHEET, top=SHEET_D)

    def yard(self, x, z, lx, lz, col=PAVING):
        """Level ground, each piece over the one before."""
        self.paved += 1
        self.stands_on(x, z, lx, lz)
        self.level(x, z, lx, lz, 0.004 + 0.012 * self.paved, col, 2 if ms.FAR else 4)

    def fence_round(self, lx, lz, h=0.16, col=STEEL, gate=0.5):
        for s in (-1, 1):
            self.box(s * lx / 2, 0, 0, 0.02, h, lz, col)
        self.box(0, 0, -lz / 2, lx, h, 0.02, col)
        for s in (-1, 1):
            self.box(s * (lx + gate) / 4, 0, lz / 2, (lx - gate) / 2, h, 0.02, col)

    def tree(self, x, z, r=0.17, h=0.5):
        if not ms.FAR:
            self.prism(x, 0, z, 0.03, h * 0.6, 5, WOOD_D)
        self.blob(x, h * 0.75, z, r, r * 1.15, r, [LEAF_B, LEAF_A, LEAF_C], LEAF, sub=0 if ms.FAR else 1, rough=0.14, sway=0.25)

    def hedge(self, x, z, lx, lz, h=0.13):
        self.box(x, 0, z, lx, h, lz, LEAF_C, LEAF, top=LEAF_A, jit=0.12)

    def tank(self, x, z, r, h, col=WHITE, dome=0.05, y=0.0, n=16):
        n = 8 if ms.FAR else n
        self.prism(x, y, z, r, h, n, col, lid=False)
        self.prism(x, y + h, z, r, dome, n, blend(col, SHEET, 0.3), top=0.15)
        if not ms.FAR:
            for k in (0.33, 0.66):
                self.prism(x, y + h * k, z, r * 1.012, 0.014, n, blend(col, STEEL, 0.35), lid=False)

    def stack(self, x, z, r, h, col=BRICK, ring=STONE_L, y=0.0, top=0.7):
        n = 7 if ms.FAR else 12
        self.prism(x, y, z, r, h, n, col, top=top, lid_col=DARK)
        for k in (0.8, 0.93):
            q = r * (1 - (1 - top) * k)
            self.prism(x, y + h * k, z, q * 1.05, h * 0.04, n, ring, top=0.98)

    def pipe(self, a, b, t=0.035, col=SHEET):
        keep = ms.FAR
        ms.FAR = False
        self.beam(a, b, t, col)
        ms.FAR = keep

    def saw(self, x, y, z, lx, lz, teeth, rise, wall):
        """Saw-tooth roof, its glass to the north."""
        step = lz / teeth
        for k in range(teeth):
            z1 = z + lz / 2 - k * step
            z0 = z1 - step
            a, b = x - lx / 2, x + lx / 2
            self.face([(a, y, z1), (b, y, z1), (b, y + rise, z0), (a, y + rise, z0)], SHEET, jit=0.03)
            self.face([(b, y, z0), (a, y, z0), (a, y + rise, z0), (b, y + rise, z0)], GLASS_L)
            self.face([(b, y, z1), (b, y, z0), (b, y + rise, z0)], wall, WALL)
            self.face([(a, y, z0), (a, y, z1), (a, y + rise, z0)], wall, WALL)
            if not ms.FAR:
                for i in range(1, 5):
                    u = a + (b - a) * i / 5
                    self.beam((u, y + 0.01, z1), (u, y + rise + 0.01, z0), 0.022, SHEET_D)

    def balconies(self, x, z, n, gap, floors, side=0, y=FLOOR, w=0.34, col=WHITE):
        """Balconies one above the other in `n` columns on the wall through (x, z)."""
        if ms.FAR:
            return
        for k in range(n):
            u = (k - (n - 1) / 2) * gap
            for f in range(floors):
                q = y + f * FLOOR
                if side in (0, 2):
                    s = 1 if side == 0 else -1
                    self.box(x + u, q, z + s * 0.07, w, 0.025, 0.14, CONCRETE_D, bottom=True)
                    self.box(x + u, q + 0.025, z + s * 0.135, w, 0.11, 0.014, col)
                else:
                    s = 1 if side == 1 else -1
                    self.box(x + s * 0.07, q, z + u, 0.14, 0.025, w, CONCRETE_D, bottom=True)
                    self.box(x + s * 0.135, q + 0.025, z + u, 0.014, 0.11, w, col)

    def awning(self, x, z, w, col, y=0.36):
        """Shop front with its blind, on a south wall."""
        self.pane(x, 0.05, z, w, 0.28, 0, GLASS_L, WOOD_D)
        self.face([(x - w / 2 - 0.02, y - 0.05, z + 0.17), (x + w / 2 + 0.02, y - 0.05, z + 0.17), (x + w / 2 + 0.02, y + 0.03, z + 0.01), (x - w / 2 - 0.02, y + 0.03, z + 0.01)], col, jit=0.02)


# --- Country ----------------------------------------------------------------------

def silos_a(m):
    m.yard(0, 0, 1.7, 1.6, EARTH)
    for x in (-0.5, 0.12):
        m.prism(x, 0, -0.35, 0.28, 1.15, 8 if ms.FAR else 14, SHEET, lid=False)
        m.prism(x, 1.15, -0.35, 0.3, 0.2, 8 if ms.FAR else 14, SHEET_D, top=0.1)
        if not ms.FAR:
            for k in range(1, 6):
                m.prism(x, k * 0.19, -0.35, 0.284, 0.012, 14, STEEL, lid=False)
    m.pipe((-0.5, 1.36, -0.35), (0.6, 1.36, -0.35), 0.05, STEEL)
    m.pipe((0.6, 0.0, -0.35), (0.6, 1.4, -0.35), 0.07, STEEL)
    m.block(-0.2, 0.42, 1.2, 0.6, 0.42, rgb("8a4a38"))
    m.pitched(-0.2, 0.42, 0.42, 1.2, 0.6, 0.24, rgb("8a4a38"))
    m.shutter(-0.4, 0.72, 0.36, 0.34, col=WOOD_D)
    m.entry(0.15, 0.72)


def stable_a(m):
    m.yard(0, 0.35, 1.65, 0.95, EARTH)
    m.block(0, -0.4, 1.6, 0.7, 0.44, WOOD, base=STONE)
    m.pitched(0, 0.44, -0.4, 1.6, 0.7, 0.32, WOOD, over=0.09)
    for x in (-0.57, -0.19, 0.19, 0.57):
        m.pane(x, 0.02, -0.05, 0.22, 0.34, 0, DARK, WOOD_L)
    m.windows(0, -0.4, 1.6, 0.7, 1, y=0.2, w=0.12, h=0.12, sides=(1, 2, 3), wall=WOOD)
    if not ms.FAR:
        for x in (-0.8, -0.27, 0.27, 0.8):
            m.box(x, 0, 0.78, 0.03, 0.2, 0.03, WOOD_D)
        for y in (0.08, 0.16):
            m.box(0, y, 0.78, 1.6, 0.02, 0.02, WOOD_L)
    m.lying(0.5, 0.1, 0.45, 0.1, 0.24, 10, HAY, HAY_D)
    m.lying(0.5, 0.1, 0.24, 0.1, 0.24, 10, HAY, HAY_D)
    m.box(-0.45, 0, 0.45, 0.4, 0.08, 0.12, STONE, top=GLASS)


def windmill_a(m):
    n = 8 if ms.FAR else 12
    m.yard(0, 0, 1.3, 1.3, GRASS)
    m.prism(0, 0, 0, 0.5, 1.5, n, CREAM, WALL, top=0.68)
    m.prism(0, 0.5, 0, 0.6, 0.03, n, WOOD_D)
    m.prism(0, 1.5, 0, 0.38, 0.32, n, WOOD_D, top=0.12)
    m.entry(0, 0.5)
    for y in (0.75, 1.12):
        m.pane(0, y, 0.5 - y * 0.107 + 0.01, 0.13, 0.17, 0)
    hub = (0, 1.52, 0.46)
    m.pipe((0, 1.52, 0.1), hub, 0.07, WOOD_D)
    for k in range(4):
        a = math.radians(33 + 90 * k)
        c, s = math.cos(a), math.sin(a)
        m.pipe(hub, (c * 0.82, 1.52 + s * 0.82, 0.46), 0.03, WOOD_D)
        q = [(0.14, 0.01), (0.82, 0.01), (0.82, 0.17), (0.14, 0.17)]
        p = [(c * u - s * v, 1.52 + s * u + c * v, 0.47) for u, v in q]
        m.face(p, WHITE)
        m.face([(x, y, z - 0.014) for x, y, z in p[::-1]], WHITE)


def cowshed_b(m):
    m.block(0, -0.2, 2.6, 0.95, 0.45, STONE_L)
    m.pitched(0, 0.45, -0.2, 2.6, 0.95, 0.4, STONE_L, courses=7)
    for k in range(4):
        x = -0.96 + k * 0.64
        m.shutter(x, 0.275, 0.34, 0.33, col=GREEN)
    m.windows(0, -0.2, 2.6, 0.95, 1, y=0.2, w=0.14, h=0.12, sides=(1, 2, 3), wall=STONE_L)
    # Lean-to for the hay.
    for x in (-1.2, -0.7, -0.2):
        m.box(x, 0, 0.75, 0.04, 0.36, 0.04, WOOD_D)
    m.face([(-1.28, 0.34, 0.8), (-0.12, 0.34, 0.8), (-0.12, 0.45, 0.27), (-1.28, 0.45, 0.27)], RUST)
    for x in (-1.0, -0.72, -0.44):
        m.lying(x, 0.11, 0.55, 0.11, 0.22, 9, HAY, HAY_D)
    m.prism(1.05, 0, 0.62, 0.2, 0.75, 8 if ms.FAR else 12, CONCRETE)
    m.prism(1.05, 0.75, 0.62, 0.21, 0.14, 8 if ms.FAR else 12, SHEET_D, top=0.1)


def longfarm_b(m):
    m.block(0, -0.1, 2.6, 0.9, 0.6, PLASTER_D)
    m.pitched(0, 0.6, -0.1, 2.6, 0.9, 0.52, PLASTER_D, courses=8)
    m.windows(-0.66, -0.1, 1.28, 0.9, 1, sides=(0, 2, 3), wall=PLASTER_D, skip=((0, 0, 1),))
    m.entry(-0.86, 0.35)
    m.shutter(0.5, 0.35, 0.44, 0.46, col=WOOD_D)
    m.shutter(1.02, 0.35, 0.3, 0.34, col=WOOD_D)
    if not ms.FAR:
        for k in range(9):
            for z in (0.36, -0.56):
                m.box(0.05 + k * 0.155, 0.46, z, 0.03, 0.14, 0.03, WOOD_D)
    m.chimney(-0.9, 0.95, -0.15, 0.32)
    m.chimney(-0.1, 0.95, -0.15, 0.28)
    m.yard(0.75, 0.65, 1.1, 0.5, EARTH)
    m.box(-0.75, 0, 0.75, 1.0, 0.12, 0.05, STONE)


def greenhouse_b(m):
    pale = rgb("9db3b0")
    m.yard(0, 0, 2.7, 1.65, EARTH)
    for z in (-0.52, 0.02):
        m.box(0, 0, z, 2.0, 0.24, 0.46, pale)
        m.gable(0, 0.24, z, 2.0, 0.46, 0.2, over=0.0, courses=1, wall=pale, part=PLAIN, col=rgb("b8cbc8"), wall_part=PLAIN)
        if not ms.FAR:
            for k in range(11):
                x = -1.0 + k * 0.2
                for s in (-1, 1):
                    m.beam((x, 0.0, z + s * 0.235), (x, 0.25, z + s * 0.235), 0.018, WHITE)
                    m.beam((x, 0.25, z + s * 0.235), (x, 0.46, z), 0.018, WHITE)
    for z in (0.45, 0.6, 0.75):
        m.hedge(-0.25, z, 1.5, 0.07, 0.07)
    m.block(1.15, -0.25, 0.36, 0.8, 0.4, BRICK)
    m.pitched(1.15, 0.4, -0.25, 0.36, 0.8, 0.18, BRICK, along="z", courses=4)
    m.entry(1.15, 0.15)


def dairy_c(m):
    red = rgb("8a4a38")
    m.yard(0.1, 0.3, 2.3, 1.9, EARTH)
    m.block(0, -0.9, 2.6, 0.8, 0.5, red)
    m.pitched(0, 0.5, -0.9, 2.6, 0.8, 0.42, red, courses=7)
    m.block(-0.9, 0.42, 0.8, 1.6, 0.6, CREAM)
    m.pitched(-0.9, 0.6, 0.36, 0.8, 1.75, 0.42, CREAM, along="z", courses=6)
    m.windows(-0.9, 0.42, 0.8, 1.6, 1, wall=CREAM)
    for x in (-0.2, 0.4, 1.0):
        m.shutter(x, -0.5, 0.36, 0.36, col=WOOD_D)
    m.windows(0, -0.9, 2.6, 0.8, 1, y=0.24, w=0.12, h=0.12, sides=(1, 2), wall=red)
    for z in (0.15, 0.75):
        m.prism(1.05, 0, z, 0.25, 1.2, 8 if ms.FAR else 13, SHEET, lid=False)
        m.prism(1.05, 1.2, z, 0.26, 0.17, 8 if ms.FAR else 13, WHITE, top=0.2)
    m.chimney(-0.9, 0.9, 0.7, 0.35)
    m.box(0.3, 0, 1.2, 1.3, 0.1, 0.05, STONE)
    m.lying(0.35, 0.11, 0.8, 0.11, 0.24, 10, HAY, HAY_D)


# --- Houses with gardens ------------------------------------------------------------

def bungalow_a(m):
    m.block(-0.2, -0.3, 1.3, 0.72, 0.44, CREAM)
    m.block(-0.5, 0.3, 0.68, 0.6, 0.44, CREAM)
    m.hip(-0.2, 0.44, -0.3, 1.3, 0.72, 0.26, over=0.08, courses=4)
    m.pitched(-0.5, 0.44, 0.2, 0.68, 0.82, 0.24, CREAM, along="z", courses=4)
    m.windows(-0.2, -0.3, 1.3, 0.72, 1, sides=(1, 2, 3), wall=CREAM)
    m.pane(-0.5, 0.1, 0.6, 0.34, 0.24, 0, GLASS_L)
    m.pane(0.25, 0.12, 0.06, 0.3, 0.22, 0)
    m.entry(-0.02, 0.06)
    # Car port and drive.
    m.yard(0.64, 0.35, 0.42, 1.0)
    m.box(0.64, 0.36, -0.1, 0.44, 0.04, 0.62, SHEET_D, bottom=True)
    for z in (0.16, -0.36):
        m.box(0.83, 0, z, 0.035, 0.36, 0.035, WOOD_L)
    m.hedge(-0.85, 0.2, 0.09, 1.2)
    m.tree(0.12, 0.62, 0.15, 0.42)


def villa_a(m):
    w = WHITE
    m.block(0, -0.2, 1.3, 0.95, 0.92, w)
    m.hip(0, 0.92, -0.2, 1.3, 0.95, 0.4, over=0.09, courses=6)
    m.windows(0, -0.2, 1.3, 0.95, 2, sides=(1, 2, 3), wall=w)
    m.block(-0.35, 0.34, 0.44, 0.24, 0.92, w)
    m.pitched(-0.35, 0.92, 0.2, 0.44, 0.52, 0.24, w, along="z", courses=4)
    for y in (0.14, 0.58):
        m.pane(-0.35, y, 0.46, 0.26, 0.22, 0)
    for x in (0.18, 0.48):
        m.pane(x, 0.58, 0.275, 0.17, 0.21, 0)
    # Veranda.
    m.box(0.26, 0.4, 0.42, 0.78, 0.035, 0.32, ROOF_C, ROOF, bottom=True)
    for x in (-0.08, 0.26, 0.6):
        m.box(x, 0, 0.55, 0.035, 0.4, 0.035, WHITE)
    m.entry(0.18, 0.275)
    m.pane(0.48, 0.12, 0.275, 0.17, 0.24, 0)
    m.chimney(0.4, 1.1, -0.35, 0.3)
    m.hedge(-0.42, 0.82, 0.8, 0.09)
    m.hedge(0.55, 0.82, 0.55, 0.09)
    m.tree(0.76, -0.62, 0.13, 0.5)


def semis_b(m):
    for s, c in ((-1, CREAM), (1, ROSE)):
        x = s * 0.55
        m.block(x, -0.15, 1.09, 0.95, 0.9, c)
        m.windows(x, -0.15, 1.09, 0.95, 2, sides=(1 if s > 0 else 3, 2), wall=c)
        m.pane(x - s * 0.24, 0.12, 0.325, 0.32, 0.24, 0)
        for dx in (-0.26, 0.26):
            m.pane(x + dx, 0.58, 0.325, 0.19, 0.21, 0)
        m.entry(x + s * 0.24, 0.325)
        m.box(x + s * 0.24, 0.36, 0.4, 0.3, 0.03, 0.18, ROOF_C, ROOF)
        m.pitched(x, 0.9, -0.15, 1.09, 0.95, 0.42, c, over=0.02, courses=6)
        m.yard(x + s * 0.24, 0.62, 0.2, 0.56)
        m.hedge(x - s * 0.18, 0.86, 0.56, 0.08)
    m.chimney(0, 1.2, -0.2, 0.3)
    m.box(0, 0, 0.6, 0.03, 0.14, 0.5, WOOD_L)
    m.tree(-1.28, 0.6, 0.14, 0.45)


def garage_house_b(m):
    c = SAGE
    m.block(-0.35, -0.15, 1.5, 0.95, 0.9, c)
    m.pitched(-0.35, 0.9, -0.15, 1.5, 0.95, 0.48, c, courses=7)
    m.windows(-0.35, -0.15, 1.5, 0.95, 2, wall=c, skip=((0, 0, 2),))
    m.entry(-0.17, 0.325)
    m.box(-0.17, 0.37, 0.41, 0.34, 0.03, 0.2, ROOF_C, ROOF)
    m.block(0.85, -0.1, 0.84, 0.8, 0.46, c)
    m.pitched(0.85, 0.46, -0.1, 0.84, 0.8, 0.3, c, courses=5)
    m.shutter(0.85, 0.3, 0.58, 0.34, col=WHITE)
    m.yard(0.85, 0.62, 0.62, 0.6)
    m.chimney(-0.8, 1.15, -0.2, 0.3)
    m.hedge(-0.75, 0.84, 1.1, 0.08)
    m.tree(-1.22, 0.45, 0.15, 0.5)


def gardens_c(m):
    m.yard(0, 0, 2.6, 2.6, GRASS)
    for x, z, c, along in ((-0.68, -0.72, PLASTER, "x"), (0.7, 0.35, OCHRE, "z")):
        lx, lz = (1.1, 0.8) if along == "x" else (0.8, 1.1)
        m.block(x, z, lx, lz, 0.88, c)
        m.pitched(x, 0.88, z, lx, lz, 0.4, c, along=along, courses=6)
        m.windows(x, z, lx, lz, 2, wall=c, skip=((0, 0, 1),))
        m.entry(x + (0.0 if along == "x" else 0.18), z + lz / 2)
        m.chimney(x + 0.2, 1.1, z - 0.1, 0.3)
    m.block(0.85, -0.95, 0.6, 0.5, 0.4, CONCRETE)
    m.flat(0.85, 0.4, -0.95, 0.6, 0.5)
    m.shutter(0.85, -0.7, 0.4, 0.31)
    m.yard(-0.68, 0.45, 0.2, 1.6)
    m.yard(0.85, -0.45, 0.4, 0.5)
    m.hedge(-0.02, 0.3, 0.08, 1.9)
    m.hedge(-0.95, 1.27, 0.4, 0.08)
    m.hedge(0.6, 1.27, 1.2, 0.08)
    for x, z in ((-1.1, 0.75), (-0.33, 0.6), (0.1, -1.05)):
        m.tree(x, z, 0.17, 0.52)
    for k in range(4):
        m.hedge(-1.05, 0.05 + k * 0.12, 0.35, 0.05, 0.05)


def manor_c(m):
    c = CREAM
    m.yard(0, 0.75, 2.5, 1.1, rgb("a89c80"))
    m.block(0, -0.6, 1.7, 0.95, 1.0, c)
    m.hip(0, 1.0, -0.6, 1.7, 0.95, 0.5, over=0.08, courses=7)
    m.windows(0, -0.6, 1.7, 0.95, 2, wall=c, skip=((0, 0, 2),), h=0.25)
    for s in (-1, 1):
        m.block(s * 1.05, -0.35, 0.5, 1.3, 0.62, c)
        m.hip(s * 1.05, 0.62, -0.35, 0.5, 1.3, 0.28, over=0.06, courses=5)
        m.windows(s * 1.05, -0.35, 0.5, 1.3, 1, wall=c, h=0.25)
        m.chimney(s * 0.5, 1.3, -0.6, 0.34)
        m.hedge(s * 0.72, 0.8, 0.8, 0.3, 0.1)
        m.tree(s * 1.1, 1.1, 0.15, 0.55)
    m.block(0, -0.06, 0.6, 0.16, 1.0, c)
    m.pitched(0, 1.0, -0.2, 0.6, 0.42, 0.22, c, along="z", courses=4)
    m.pane(0, 0.6, 0.02, 0.22, 0.27, 0)
    m.entry(0, 0.02, w=0.22)
    m.box(0, 0, 0.12, 0.5, 0.06, 0.22, STONE_L)
    m.prism(0, 0, 0.8, 0.16, 0.07, 10, STONE_L, lid_col=GLASS_L)


# --- Town ---------------------------------------------------------------------------

def corner_a(m):
    c = OCHRE
    h = 3 * FLOOR + 0.05
    m.block(0, 0, 1.6, 1.5, h, c)
    m.hip(0, h, 0, 1.6, 1.5, 0.42, over=0.07, courses=6)
    m.windows(0, 0, 1.6, 1.5, 2, y=0.62, wall=c)
    m.windows(0, 0, 1.6, 1.5, 1, sides=(2, 3), wall=c)
    m.box(0, 0.47, 0, 1.64, 0.035, 1.54, STONE_L)
    m.awning(-0.46, 0.75, 0.5, RED)
    m.awning(0.46, 0.75, 0.5, RED)
    m.entry(0, 0.75, w=0.2)
    m.pane(0.8, 0.05, 0.4, 0.4, 0.28, 1, GLASS_L, WOOD_D)
    m.windows(0, -0.3, 1.6, 0.8, 1, sides=(1,), wall=c)
    m.chimney(0.4, h + 0.2, -0.3, 0.32)


def walkup_a(m):
    c = rgb("c4b59a")
    h = 4 * FLOOR + 0.05
    m.block(0, -0.05, 1.55, 1.4, h, c)
    m.windows(0, -0.05, 1.55, 1.4, 4, wall=c, skip=((0, 0, 2), (0, 0, 1)))
    m.balconies(0, 0.65, 2, 1.0, 3)
    m.balconies(-0.775, -0.05, 1, 0, 3, side=3)
    m.entry(0, 0.65, w=0.24)
    m.box(0, 0.36, 0.73, 0.4, 0.03, 0.18, CONCRETE_D)
    m.flat(0, h, -0.05, 1.55, 1.4)
    m.box(0.3, h, -0.3, 0.4, 0.2, 0.36, CONCRETE)
    m.units(h, (-0.4, 0.2), (-0.4, -0.3))


def narrow_a(m):
    for x, floors, c, rise in ((-0.41, 4, ROSE, 0.5), (0.41, 3, SKY, 0.46)):
        h = floors * FLOOR + 0.04
        m.block(x, 0, 0.81, 1.5, h, c)
        m.pitched(x, h, 0, 0.81, 1.5, rise, c, along="z", over=0.02, courses=6)
        m.windows(x, 0, 0.81, 1.5, floors - 1, y=0.58, sides=(0, 2), wall=c)
        m.windows(x, 0, 0.81, 1.5, floors, sides=(3 if x < 0 else 1,), wall=c)
        m.pane(x, h + 0.08, 0.75, 0.13, 0.16, 0)
        m.pane(x - 0.14, 0.08, 0.75, 0.32, 0.26, 0, GLASS_L, WOOD_D)
        m.entry(x + 0.22, 0.75)
        m.chimney(x + 0.2, h + rise * 0.4, -0.4, rise * 0.6 + 0.12)


def town_row_b(m):
    x = -1.3
    for w, floors, c, shop in ((0.62, 3, CREAM, GREEN), (0.7, 4, BRICK, None), (0.62, 3, SKY, RED), (0.66, 3, OCHRE, BLUE)):
        h = floors * FLOOR + m.rng.uniform(0.0, 0.1)
        mid = x + w / 2
        m.block(mid, -0.05, w - 0.004, 1.35, h, c)
        m.pitched(mid, h, -0.05, w - 0.004, 1.35, 0.44, c, over=0.01, courses=6)
        m.windows(mid, -0.05, w, 1.35, floors - 1, y=0.6, every=0.29, w=0.15, sides=(0,), wall=c)
        m.windows(mid, -0.05, w, 1.35, floors, every=0.29, w=0.15, sides=(2,), wall=c)
        if shop:
            m.awning(mid - 0.08, 0.625, 0.36, shop)
        else:
            m.pane(mid - 0.12, 0.12, 0.625, 0.2, 0.23, 0)
        m.entry(mid + w / 2 - 0.12, 0.625, w=0.14)
        m.chimney(x + 0.06, h + 0.2, -0.2, 0.34)
        x += w
    m.windows(0, -0.05, 2.6, 1.35, 3, sides=(1, 3), wall=CREAM)


def mansard_b(m):
    c = rgb("cdbf9f")
    h = 3 * FLOOR + 0.06
    m.block(0, -0.02, 2.55, 1.45, h, c)
    m.windows(0, -0.02, 2.55, 1.45, 3, wall=c, h=0.25, skip=((0, 0, 3),))
    for f in (1, 2):
        m.box(0, f * FLOOR + 0.03, -0.02, 2.59, 0.03, 1.49, STONE_L)
    m.box(0, h, -0.02, 2.65, 0.05, 1.55, STONE_L)
    m.box(0, h + 0.05, -0.02, 2.55, 0.4, 1.45, ROOF_C, ROOF, taper=0.86, top=ROOF_D)
    for k in range(6):
        x = -1.0 + k * 0.4
        for z, side in ((0.68, 0), (-0.72, 2)):
            m.box(x, h + 0.08, z - (0.06 if side == 0 else -0.06), 0.22, 0.27, 0.16, c)
            m.pane(x, h + 0.12, z + (0.02 if side == 0 else -0.02), 0.13, 0.17, side)
    for x in (-0.8, 0.05, 0.85):
        m.box(x, h + 0.42, -0.1, 0.13, 0.26, 0.4, BRICK, top=DARK)
    m.entry(0.17, 0.705, w=0.26)


def court_c(m):
    c, d = rgb("c9b08a"), ROSE
    h = 3 * FLOOR + 0.04
    m.yard(0, 0, 1.3, 1.3)
    for z, col in ((-0.95, c), (0.95, d)):
        m.block(0, z, 2.65, 0.75, h, col)
        m.pitched(0, h, z, 2.65, 0.75, 0.36, col, over=0.03, courses=5)
        m.windows(0, z, 2.65, 0.75, 3, wall=col, skip=((0, 0, 3), (0, 0, 4)) if z > 0 else ())
    for x, col in ((-0.95, SAGE), (0.95, CREAM)):
        m.block(x, 0, 0.75, 1.2, h - 0.1, col)
        m.pitched(x, h - 0.1, 0, 0.75, 1.5, 0.34, col, along="z", over=0.03, courses=5)
        m.windows(x, 0, 0.75, 1.15, 3, sides=(1, 3), wall=col)
    m.pane(0.0, 0.0, 1.325, 0.42, 0.4, 0, DARK, STONE_L)
    m.awning(-0.85, 1.325, 0.55, GREEN)
    for x, z in ((-0.7, -0.95), (0.6, -0.95), (0.95, 0.4), (-0.4, 0.95)):
        m.chimney(x, h + 0.15, z - 0.1, 0.36)
    m.tree(0.1, 0.05, 0.22, 0.6)


def flats_c(m):
    c = rgb("bfae92")
    h = 4 * FLOOR + 0.05
    m.yard(0.43, 0.45, 1.74, 1.7, GRASS)
    m.block(0, -0.85, 2.6, 0.9, h, c)
    m.block(-0.87, 0.45, 0.86, 1.7, h, c)
    m.flat(0, h, -0.85, 2.6, 0.9)
    m.flat(-0.87, h, 0.47, 0.86, 1.72)
    m.windows(0, -0.85, 2.6, 0.9, 4, sides=(1, 2, 3), wall=c)
    m.windows(0.44, -0.85, 1.7, 0.9, 4, sides=(0,), wall=c, skip=((0, 0, 2),))
    m.windows(-0.87, 0.45, 0.86, 1.7, 4, sides=(0, 1, 3), wall=c)
    m.balconies(0.45, -0.4, 2, 0.95, 3)
    m.balconies(-1.3, 0.45, 2, 0.8, 3, side=3)
    m.entry(0.45, -0.4, w=0.24)
    m.yard(0.45, 0.4, 0.22, 1.5)
    m.box(-0.6, h, -0.9, 0.36, 0.2, 0.4, CONCRETE)
    m.units(h, (0.3, -0.9), (0.7, -0.75), (-0.9, 0.6))
    m.tree(1.0, 0.3, 0.2, 0.6)
    m.tree(0.95, 0.95, 0.17, 0.5)


# --- Tall blocks ----------------------------------------------------------------------

def tower_a(m):
    c = rgb("c3bcab")
    h = 8 * FLOOR + 0.05
    m.box(0, 0, 0, 1.75, 0.1, 1.75, CONCRETE_D, top=PAVING)
    m.block(0, 0, 1.4, 1.4, h, c)
    m.windows(0, 0, 1.4, 1.4, 8, y=0.17, every=0.4, wall=c, skip=((0, 0, 1),))
    m.balconies(0, 0.7, 1, 0, 7, w=0.5, col=BLUE)
    m.balconies(0, -0.7, 1, 0, 7, side=2, w=0.5, col=BLUE)
    m.entry(0, 0.7, w=0.3, col=GLASS_L)
    m.flat(0, h, 0, 1.4, 1.4)
    m.box(0.1, h, -0.15, 0.55, 0.28, 0.5, CONCRETE)
    m.units(h, (-0.4, 0.35), (0.42, 0.4))
    m.pipe((0.2, h + 0.28, -0.2), (0.2, h + 0.75, -0.2), 0.02, STEEL)


def point_a(m):
    c, d = rgb("b77a5c"), WHITE
    h = 7 * FLOOR + 0.05
    m.block(0, 0, 1.0, 1.55, h, c)
    m.block(0, 0, 1.55, 1.0, h - 0.12, d)
    m.windows(0, 0, 1.0, 1.55, 7, every=0.42, sides=(0, 2), wall=c, skip=((0, 0, 1),))
    m.windows(0, 0, 1.55, 1.0, 7, every=0.42, sides=(1, 3), wall=d)
    for s in (-1, 1):
        m.windows(s * 0.64, 0, 0.28, 1.0, 7, w=0.12, sides=(0, 2), wall=d)
    m.balconies(0.775, 0, 1, 0, 6, side=1, w=0.6, col=OCHRE)
    m.balconies(-0.775, 0, 1, 0, 6, side=3, w=0.6, col=OCHRE)
    m.entry(0.23, 0.775, w=0.28, col=GLASS_L)
    m.flat(0, h, 0, 1.0, 1.55)
    m.box(0, h, -0.2, 0.44, 0.25, 0.5, CONCRETE)
    m.prism(0, h + 0.25, -0.2, 0.17, 0.2, 8, SHEET)


def slab_b(m):
    c = rgb("cbc6b8")
    h = 7 * FLOOR + 0.05
    m.block(0, -0.1, 2.6, 0.95, h, c)
    m.windows(0, -0.1, 2.6, 0.95, 7, sides=(0, 2), every=0.38, wall=c, skip=((0, 0, 1), (0, 0, 5)))
    m.windows(0, -0.1, 2.6, 0.95, 7, sides=(1, 3), every=0.9, wall=c)
    for x in (-0.65, 0.65):
        # Stairwells.
        m.box(x, 0, 0.42, 0.34, h + 0.14, 0.16, ROSE, WALL)
        for f in range(1, 7):
            m.pane(x, f * FLOOR + 0.02, 0.5, 0.14, 0.26, 0, GLASS_L, None)
        m.entry(x, 0.5, w=0.24)
    m.balconies(0, 0.375, 2, 0.45, 6, w=0.38, col=SKY)
    for x in (-1.08, 1.08):
        m.balconies(x, 0.375, 1, 0, 6, w=0.38, col=SKY)
    m.flat(0, h, -0.1, 2.6, 0.95)
    m.units(h, (-0.9, -0.1), (0.05, -0.2), (0.95, -0.1))
    m.box(0.3, h, -0.1, 0.3, 0.2, 0.3, CONCRETE)
    m.yard(0, 0.72, 2.5, 0.36)


def stepped_b(m):
    c, d = rgb("b9a78c"), rgb("a89a86")
    for x, floors, col in ((-0.87, 5, d), (0, 8, c), (0.87, 6, d)):
        h = floors * FLOOR + 0.05
        lz = 1.3 if x else 1.5
        m.block(x, 0, 0.86, lz, h, col)
        m.windows(x, 0, 0.86, lz, floors, sides=(0, 2), wall=col, skip=((0, 0, 0), (0, 0, 1)) if x == 0 else ())
        for side in (1, 3):
            low = 0 if (x > 0) == (side == 1) and x else (5 if side == 3 else 6)
            if x == 0 or low == 0:
                m.windows(x, 0, 0.86, lz, floors - low, y=0.14 + low * FLOOR, sides=(side,), wall=col)
        if x:
            m.balconies(x, lz / 2, 1, 0, floors - 1, w=0.6)
        m.flat(x, h, 0, 0.86, lz)
        m.units(h, (x - 0.12, -0.3))
    m.box(0.05, 8 * FLOOR + 0.05, 0.2, 0.4, 0.22, 0.4, CONCRETE)
    m.entry(0, 0.75, w=0.36, col=GLASS_L)
    m.box(0, 0.37, 0.82, 0.6, 0.04, 0.22, CONCRETE_D, bottom=True)


def twins_c(m):
    m.block(0, 0, 2.65, 2.55, 0.5, STONE_L)
    m.bands(0, 0, 2.65, 2.55, 1, y=0.08, h=0.32)
    m.flat(0, 0.5, 0, 2.65, 2.55, PAVING)
    for x, z, floors, c in ((-0.6, -0.5, 7, rgb("c3bcab")), (0.65, 0.45, 6, rgb("b9a78c"))):
        h = floors * FLOOR
        m.block(x, z, 1.05, 1.15, h, c, y=0.5)
        m.windows(x, z, 1.05, 1.15, floors, y=0.62, every=0.34, wall=c)
        m.balconies(x, z + 0.575, 1, 0, floors - 1, y=0.5 + FLOOR, w=0.5, col=SAGE)
        m.flat(x, 0.5 + h, z, 1.05, 1.15)
        m.box(x, 0.5 + h, z - 0.1, 0.4, 0.24, 0.4, CONCRETE)
        m.units(0.5 + h, (x + 0.3, z + 0.35))
    for x, z in ((-0.8, 0.75), (0.75, -0.75)):
        m.blob(x, 0.6, z, 0.2, 0.16, 0.2, [LEAF_B, LEAF_A, LEAF_C], LEAF, sub=0 if ms.FAR else 1)


def big_block_c(m):
    c = rgb("bdb29d")
    h = 6 * FLOOR + 0.05
    m.yard(0, 0.36, 1.2, 1.87)
    m.block(0, -0.95, 2.65, 0.75, h, c)
    m.windows(0, -0.95, 2.65, 0.75, 6, sides=(1, 2, 3), wall=c)
    m.windows(0, -0.95, 1.15, 0.75, 6, sides=(0,), wall=c, skip=((0, 0, 1),))
    m.entry(0, -0.575, w=0.3)
    m.flat(0, h, -0.95, 2.65, 0.75)
    for s in (-1, 1):
        x = s * 0.95
        m.block(x, 0.36, 0.75, 1.87, h - FLOOR, c)
        m.windows(x, 0.36, 0.75, 1.87, 5, sides=(0, 1, 3), wall=c)
        m.balconies(x + s * 0.375, 0.4, 2, 0.8, 4, side=1 if s > 0 else 3, col=ROSE)
        m.flat(x, h - FLOOR, 0.36, 0.75, 1.87)
        m.units(h - FLOOR, (x, 0.0), (x, 0.7))
        m.tree(s * 0.3, 0.75, 0.16, 0.5)
    m.box(-0.4, h, -0.95, 0.4, 0.22, 0.36, CONCRETE)
    m.units(h, (0.35, -0.9), (0.7, -1.0))


# --- Industry ---------------------------------------------------------------------------

def tanks_a(m):
    m.yard(0, 0, 1.75, 1.75, YARD)
    for s in (-1, 1):
        m.box(s * 0.86, 0, 0, 0.05, 0.14, 1.77, CONCRETE)
        m.box(0, 0, s * 0.86, 1.77, 0.14, 0.05, CONCRETE)
    m.tank(-0.4, -0.35, 0.4, 0.72)
    m.tank(0.45, -0.42, 0.33, 0.6)
    m.tank(-0.45, 0.48, 0.28, 0.55, rgb("b6b9b2"))
    m.box(0.45, 0, 0.45, 0.4, 0.34, 0.3, BRICK, top=SHEET_D)
    m.entry(0.45, 0.6, w=0.13)
    for a, b in (((-0.4, 0.1, 0.05), (0.45, 0.1, 0.05)), ((0.45, 0.1, -0.1), (0.45, 0.1, 0.32)), ((-0.45, 0.1, 0.05), (-0.45, 0.1, 0.25))):
        m.pipe(a, b, 0.05, YELLOW)
    if not ms.FAR:
        for k in range(8):
            a = 0.4 + k * 0.17
            m.box(-0.4 + 0.43 * math.cos(a), 0.08 + k * 0.08, -0.35 + 0.43 * math.sin(a), 0.09, 0.015, 0.09, STEEL)


def cement_a(m):
    m.yard(0, 0, 1.7, 1.7, YARD)
    for x in (-0.55, 0.0):
        for z in (-0.5, 0.05):
            m.prism(x, 0, z, 0.27, 1.65, 7 if ms.FAR else 14, CONCRETE, lid_col=CONCRETE_D)
    m.block(-0.275, -0.225, 0.95, 0.75, 0.32, SHEET, y=1.65, part=PLAIN)
    m.windows(-0.275, -0.225, 0.95, 0.75, 1, y=1.74, h=0.12, w=0.13, every=0.24, wall=SHEET)
    m.box(-0.275, 1.97, -0.225, 0.98, 0.03, 0.78, SHEET_D)
    # Conveyor up from the hopper.
    m.pipe((0.62, 0.3, 0.55), (0.02, 1.75, -0.1), 0.13, SHEET_D)
    m.box(0.62, 0, 0.55, 0.36, 0.36, 0.36, RUST, taper=1.2)
    m.block(-0.45, 0.6, 0.7, 0.4, 0.4, BRICK)
    m.box(-0.45, 0.4, 0.6, 0.76, 0.03, 0.46, SHEET_D)
    m.windows(-0.45, 0.6, 0.7, 0.4, 1, wall=BRICK, sides=(0, 3))
    m.blob(0.55, 0.0, -0.5, 0.26, 0.24, 0.3, [rgb("b8b3a4"), GRAVEL], sub=0 if ms.FAR else 1, flat=0.0)


def substation_a(m):
    m.yard(0, 0, 1.7, 1.7, YARD)
    m.fence_round(1.75, 1.75, 0.2)
    for x in (-0.5, 0.1):
        m.box(x, 0, 0.1, 0.36, 0.34, 0.3, GREEN)
        if not ms.FAR:
            for k in range(6):
                m.box(x - 0.14 + k * 0.056, 0.04, 0.28, 0.02, 0.26, 0.08, STEEL)
        for d in (-0.1, 0, 0.1):
            m.prism(x + d, 0.34, 0.1, 0.022, 0.13, 6, RED)
    for z in (-0.25, -0.65):
        for x in (-0.7, 0.4):
            m.pipe((x, 0, z), (x, 0.95, z), 0.05, SHEET)
        m.pipe((-0.75, 0.93, z), (0.45, 0.93, z), 0.055, SHEET)
        for k in range(5):
            m.prism(-0.55 + k * 0.2, 0.8, z, 0.02, 0.1, 5, RUST)
    for k in range(5):
        x = -0.55 + k * 0.2
        m.pipe((x, 0.8, -0.65), (x, 0.8, -0.25), 0.012, DARK)
        m.pipe((x, 0.8, -0.25), (x * 0.9, 0.47, 0.1), 0.012, DARK)
    m.block(0.62, 0.3, 0.36, 0.7, 0.42, BRICK)
    m.flat(0.62, 0.42, 0.3, 0.36, 0.7)
    m.entry(0.62, 0.65, w=0.15, col=STEEL)
    m.pane(-0.25, 0.1, 0.875, 0.14, 0.1, 0, YELLOW, None)


def boiler_a(m):
    m.block(-0.15, 0.05, 1.3, 1.35, 0.95, BRICK)
    m.box(-0.15, 0.95, 0.05, 1.36, 0.05, 1.41, STONE_L)
    m.box(-0.15, 1.0, 0.05, 0.6, 0.18, 1.2, SHEET, top=SHEET_D)
    m.windows(-0.15, 0.05, 1.3, 1.35, 1, y=0.42, w=0.2, h=0.42, every=0.4, col=GLASS_L, frame=STONE_L, wall=BRICK)
    m.shutter(-0.15, 0.725, 0.36, 0.36)
    m.stack(0.7, -0.6, 0.16, 2.7)
    m.pipe((0.4, 0.7, -0.5), (0.68, 0.7, -0.6), 0.16, SHEET_D)
    m.blob(0.7, 0, 0.35, 0.17, 0.2, 0.35, [rgb("5a5550"), rgb("45413d")], sub=0 if ms.FAR else 1, flat=0.0)


def saw_hall_b(m):
    c = rgb("a7836a")
    m.block(0, -0.05, 2.6, 1.6, 0.62, c)
    m.saw(0, 0.62, -0.05, 2.62, 1.6, 4, 0.3, c)
    m.windows(0, -0.05, 2.6, 1.6, 1, y=0.24, w=0.3, h=0.24, every=0.45, col=GLASS_L, frame=STONE_L, wall=c, skip=((0, 0, 4), (0, 0, 1)))
    m.shutter(0.68, 0.75, 0.5, 0.46)
    m.entry(-0.68, 0.75)
    m.box(0.68, 0.5, 0.82, 0.62, 0.03, 0.16, SHEET_D)
    m.stack(-1.05, -0.55, 0.075, 1.5, SHEET, STEEL, top=0.95)


def depot_b(m):
    c = rgb("9fa7a2")
    m.block(0, -0.25, 2.65, 1.2, 0.72, c, part=PLAIN)
    m.gable(0, 0.72, -0.25, 2.65, 1.2, 0.2, over=0.05, courses=1, wall=c, part=PLAIN, col=SHEET, wall_part=PLAIN)
    if not ms.FAR:
        for k in range(14):
            x = -1.24 + k * 0.19
            for s in (-1, 1):
                m.beam((x, 0.735, -0.25 + s * 0.6), (x, 0.935, -0.25), 0.02, SHEET_D)
    m.box(0, 0, 0.47, 2.5, 0.12, 0.26, CONCRETE)
    for k in range(4):
        x = -0.95 + k * 0.63
        m.shutter(x, 0.35, 0.42, 0.36, col=[BLUE, SHEET, SHEET, RED][k], y=0.12)
        m.box(x, 0.02, 0.61, 0.4, 0.07, 0.025, DARK)
    m.box(0, 0.56, 0.5, 2.55, 0.03, 0.34, SHEET_D, bottom=True)
    m.windows(0, -0.25, 2.65, 1.2, 1, y=0.46, w=0.34, h=0.12, every=0.5, sides=(1, 2, 3), wall=c)
    m.yard(0, 0.74, 2.6, 0.28, TAR)
    for x, col in ((-1.0, RED), (1.05, GREEN)):
        m.box(x, 0, 0.76, 0.4, 0.2, 0.18, col)


def chem_b(m):
    m.yard(0, 0, 2.7, 1.75, YARD)
    for x, z, r, h in ((-1.05, -0.45, 0.13, 2.1), (-0.72, -0.45, 0.1, 1.7), (-0.42, -0.5, 0.15, 1.3)):
        m.prism(x, 0, z, r, h, 7 if ms.FAR else 12, SHEET, lid=False)
        m.prism(x, h, z, r, 0.1, 7 if ms.FAR else 12, SHEET_D, top=0.3)
        if not ms.FAR:
            for k in range(1, 5):
                m.prism(x, h * k / 5, z, r + 0.05, 0.02, 10, YELLOW if k == 4 else STEEL)
    for x in (0.25, 0.85):
        m.blob(x, 0.42, -0.45, 0.27, 0.27, 0.27, [WHITE, WHITE, SHEET], sub=1 if ms.FAR else 2, rough=0.0, jit=0.01)
        for k in range(4):
            a = math.tau * (k + 0.5) / 4
            m.pipe((x + 0.24 * math.cos(a), 0, -0.45 + 0.24 * math.sin(a)), (x + 0.2 * math.cos(a), 0.42, -0.45 + 0.2 * math.sin(a)), 0.03, STEEL)
    # Pipe rack along the front.
    for k in range(6):
        x = -1.25 + k * 0.5
        for z in (0.02, 0.24):
            m.pipe((x, 0, z), (x, 0.5, z), 0.035, STEEL)
        m.pipe((x, 0.48, 0.0), (x, 0.48, 0.26), 0.035, STEEL)
    for z, col in ((0.05, SHEET), (0.13, YELLOW), (0.21, SHEET)):
        m.pipe((-1.28, 0.52, z), (1.28, 0.52, z), 0.045, col)
    for x in (-1.05, -0.42, 0.25, 0.85):
        m.pipe((x, 0.52, 0.08), (x, 0.52, -0.3), 0.04, SHEET)
    m.block(-0.55, 0.6, 1.2, 0.42, 0.46, BRICK)
    m.flat(-0.55, 0.46, 0.6, 1.2, 0.42)
    m.windows(-0.55, 0.6, 1.2, 0.42, 1, wall=BRICK, sides=(0, 1, 3))
    for x in (0.55, 0.95):
        m.lying(x, 0.17, 0.6, 0.13, 0.34, 10, WHITE)


def power_c(m):
    # Cooling tower.
    n = 10 if ms.FAR else 20
    x, z = -0.72, -0.68
    rings = [(0.62, 0.0), (0.5, 0.6), (0.42, 1.2), (0.4, 1.6), (0.44, 2.05)]
    for (r0, y0), (r1, y1) in zip(rings, rings[1:]):
        m.prism(x, y0, z, r0, y1 - y0, n, WHITE, top=r1 / r0, lid=False, jit=0.02)
    ring = [(x + 0.44 * math.cos(math.tau * k / n), 2.05, z + 0.44 * math.sin(math.tau * k / n)) for k in range(n)]
    deep = [(x + 0.4 * math.cos(math.tau * k / n), 1.85, z + 0.4 * math.sin(math.tau * k / n)) for k in range(n)]
    for k in range(n):
        w = (k + 1) % n
        m.face([ring[k], ring[w], deep[w], deep[k]], CONCRETE_D)
    m.face(deep[::-1], DARK)
    m.prism(x, 0, z, 0.63, 0.1, n, CONCRETE_D, lid=False)
    # Boiler and turbine halls.
    c = rgb("a3aaa8")
    m.block(0.7, -0.55, 1.1, 1.2, 1.5, c, part=PLAIN)
    m.flat(0.7, 1.5, -0.55, 1.1, 1.2)
    m.bands(0.7, -0.55, 1.1, 1.2, 3, y=0.3, h=0.14)
    m.box(0.7, 1.12, -0.55, 1.13, 0.12, 1.23, BLUE)
    m.block(0.3, 0.68, 1.95, 0.95, 0.8, BRICK)
    m.flat(0.3, 0.8, 0.68, 1.95, 0.95)
    m.windows(0.3, 0.68, 1.95, 0.95, 1, y=0.34, w=0.2, h=0.34, every=0.38, col=GLASS_L, frame=STONE_L, wall=BRICK, sides=(0, 1, 3))
    m.shutter(-0.1, 1.155, 0.34, 0.3)
    m.units(0.8, (0.0, 0.6), (0.6, 0.7))
    m.stack(-1.0, 0.45, 0.15, 3.2, rgb("b9b2a4"), RED)
    m.pipe((-0.9, 0.55, 0.5), (-0.65, 0.55, 0.6), 0.16, SHEET_D)
    m.yard(-0.95, 0.75, 0.75, 1.1, YARD)


def steel_c(m):
    c = rgb("8f6a55")
    m.block(-0.2, -0.3, 2.2, 1.9, 0.9, c)
    m.gable(-0.2, 0.9, -0.3, 2.2, 1.9, 0.3, over=0.05, courses=2, wall=c, part=PLAIN, col=SHEET_D)
    m.box(-0.2, 1.1, -0.3, 1.8, 0.24, 0.42, GLASS_L, top=SHEET_D)
    m.windows(-0.2, -0.3, 2.2, 1.9, 1, y=0.46, w=0.3, h=0.3, every=0.44, col=GLASS_L, frame=STEEL, wall=c)
    m.shutter(-0.65, 0.65, 0.5, 0.42)
    m.shutter(0.3, 0.65, 0.5, 0.42)
    for z in (-0.95, -0.35):
        m.stack(1.12, z, 0.13, 2.5)
    # Yard crane.
    m.yard(-0.1, 1.0, 2.4, 0.62, YARD)
    for x in (-1.2, 1.1):
        for z in (0.78, 1.26):
            m.pipe((x, 0, z), (x, 0.78, z), 0.06, YELLOW)
        m.pipe((x, 0.78, 0.74), (x, 0.78, 1.3), 0.07, YELLOW)
    m.box(-0.05, 0.8, 1.02, 2.36, 0.09, 0.09, YELLOW, bottom=True)
    m.box(0.35, 0.68, 1.02, 0.16, 0.14, 0.16, STEEL, bottom=True)
    m.pipe((0.35, 0.3, 1.02), (0.35, 0.7, 1.02), 0.015, DARK)
    for k in range(4):
        m.box(-0.65, 0.02 + k * 0.05, 1.02, 0.8, 0.045, 0.3 - k * 0.05, RUST if k % 2 else STEEL)
    m.box(1.15, 0, 0.35, 0.4, 0.5, 0.6, SHEET, top=SHEET_D)


def refinery_c(m):
    m.yard(0, 0, 2.7, 2.7, YARD)
    m.tank(-0.8, -0.8, 0.46, 0.7)
    m.tank(0.2, -0.88, 0.4, 0.62)
    m.tank(-0.85, 0.15, 0.36, 0.55, rgb("b6b9b2"))
    for x, z, r, h in ((0.95, -0.9, 0.14, 2.3), (1.15, -0.5, 0.1, 1.8), (0.85, -0.45, 0.12, 1.4)):
        m.prism(x, 0, z, r, h, 7 if ms.FAR else 12, SHEET, lid=False)
        m.prism(x, h, z, r, 0.1, 7 if ms.FAR else 12, SHEET_D, top=0.3)
        if not ms.FAR:
            for k in range(1, 6):
                m.prism(x, h * k / 6, z, r + 0.05, 0.02, 10, STEEL)
    # Flare.
    m.pipe((1.2, 0, 0.35), (1.2, 2.7, 0.35), 0.05, RED)
    for d in ((-0.35, 0.0), (0.05, 0.4)):
        m.pipe((1.2, 1.7, 0.35), (1.2 + d[0], 0, 0.35 + d[1]), 0.012, DARK)
    # Heater: a box on legs under a stack.
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.pipe((0.35 + sx * 0.3, 0, 0.1 + sz * 0.2), (0.35 + sx * 0.3, 0.2, 0.1 + sz * 0.2), 0.05, STEEL)
    m.box(0.35, 0.2, 0.1, 0.75, 0.5, 0.5, RUST, bottom=True, taper=0.9)
    m.prism(0.35, 0.7, 0.1, 0.1, 0.9, 8, SHEET_D, lid_col=DARK)
    for z, col in ((0.55, SHEET), (0.64, YELLOW), (0.73, SHEET)):
        m.pipe((-1.25, 0.4, z), (1.25, 0.4, z), 0.05, col)
    for k in range(6):
        x = -1.2 + k * 0.48
        m.pipe((x, 0, 0.64), (x, 0.38, 0.64), 0.04, STEEL)
    m.pipe((-0.85, 0.4, 0.3), (-0.85, 0.4, 0.6), 0.05, SHEET)
    m.pipe((0.95, 0.4, -0.8), (0.95, 0.4, 0.6), 0.05, SHEET)
    m.block(-0.55, 1.08, 1.3, 0.42, 0.46, BRICK)
    m.flat(-0.55, 0.46, 1.08, 1.3, 0.42)
    m.windows(-0.55, 1.08, 1.3, 0.42, 1, wall=BRICK)
    for x in (0.45, 0.85):
        m.lying(x, 0.17, 1.05, 0.13, 0.34, 10, WHITE)


# --- Shops and offices ----------------------------------------------------------------------

def petrol_a(m):
    m.yard(0, 0, 1.75, 1.7, TAR)
    m.block(0.05, -0.55, 1.4, 0.55, 0.45, WHITE)
    m.flat(0.05, 0.45, -0.55, 1.4, 0.55)
    m.pane(-0.1, 0.06, -0.275, 0.85, 0.3, 0, GLASS_L, RED)
    m.entry(0.55, -0.275)
    m.windows(0.05, -0.55, 1.4, 0.55, 1, sides=(2,), wall=WHITE)
    m.box(-0.05, 0.62, 0.3, 1.5, 0.12, 0.85, WHITE, bottom=True)
    m.box(-0.05, 0.65, 0.3, 1.52, 0.06, 0.87, RED)
    for x in (-0.5, 0.4):
        m.box(x, 0, 0.3, 0.07, 0.62, 0.07, SHEET)
        m.box(x, 0, 0.3, 0.2, 0.04, 0.6, CONCRETE)
        for z in (0.12, 0.48):
            m.box(x, 0.04, z, 0.09, 0.22, 0.12, RED, top=WHITE)
    m.box(0.8, 0, 0.75, 0.05, 0.9, 0.05, SHEET)
    m.box(0.8, 0.9, 0.75, 0.08, 0.26, 0.24, RED)


def office_a(m):
    c = rgb("b7b6ae")
    h = 5 * FLOOR + 0.05
    m.block(0, 0, 1.6, 1.5, h, c)
    m.bands(0, 0, 1.6, 1.5, 4, y=0.58)
    m.bands(0, 0, 1.6, 1.5, 1, y=0.06, h=0.32, sides=(0, 1, 3))
    m.box(0, 0.38, 0.84, 0.56, 0.04, 0.26, SHEET_D, bottom=True)
    m.pane(0, 0.02, 0.775, 0.3, 0.32, 0, DARK, WHITE)
    m.flat(0, h, 0, 1.6, 1.5)
    m.box(0.25, h, -0.25, 0.55, 0.22, 0.5, CONCRETE)
    m.units(h, (-0.45, 0.35), (-0.45, -0.05), (-0.45, -0.4), (0.4, 0.4))


def shop_a(m):
    c = BRICK
    m.block(0, -0.1, 1.5, 1.2, 0.95, c)
    m.box(0, 0.95, -0.1, 1.56, 0.12, 1.26, STONE_L, top=GRAVEL)
    m.awning(-0.36, 0.5, 0.56, GREEN)
    m.awning(0.42, 0.5, 0.44, GREEN)
    m.entry(0.08, 0.5)
    m.box(0, 0.45, 0.515, 1.4, 0.1, 0.03, CREAM)
    m.windows(0, -0.1, 1.5, 1.2, 1, y=0.62, wall=c)
    m.windows(0, -0.1, 1.5, 1.2, 1, sides=(1, 2, 3), wall=c)
    m.yard(0, 0.68, 1.6, 0.36)
    if not ms.FAR:
        for x, col in ((-0.5, RED), (-0.25, OCHRE), (0.45, OCHRE)):
            m.box(x, 0, 0.75, 0.17, 0.09, 0.12, WOOD_L, top=col)


def market_b(m):
    c = rgb("c8c2b2")
    m.block(0, -0.3, 2.65, 1.15, 0.6, c)
    m.flat(0, 0.6, -0.3, 2.65, 1.15)
    m.pane(-0.3, 0.05, 0.275, 1.7, 0.36, 0, GLASS_L, STEEL)
    m.box(-0.3, 0.44, 0.4, 1.9, 0.035, 0.26, RED, bottom=True)
    m.box(0.95, 0.42, 0.29, 0.5, 0.36, 0.06, RED)
    m.pane(0.95, 0.52, 0.322, 0.3, 0.15, 0, WHITE, None)
    m.windows(0, -0.3, 2.65, 1.15, 1, y=0.32, w=0.26, h=0.14, every=0.5, sides=(1, 3), wall=c)
    m.shutter(0.8, -0.875, 0.4, 0.36, side=2)
    m.units(0.6, (-0.9, -0.4), (-0.4, -0.5), (0.1, -0.4), (0.6, -0.5))
    m.yard(0, 0.62, 2.65, 0.6, TAR)
    if not ms.FAR:
        for k in range(8):
            m.face([(-1.2 + k * 0.33, 0.018, 0.88), (-1.18 + k * 0.33, 0.018, 0.88), (-1.18 + k * 0.33, 0.018, 0.55), (-1.2 + k * 0.33, 0.018, 0.55)], WHITE)


def hotel_b(m):
    c = rgb("d3bd94")
    h = 5 * FLOOR + 0.05
    m.block(0, -0.1, 2.5, 1.2, h, c)
    m.windows(0, -0.1, 2.5, 1.2, 4, y=0.58, wall=c)
    m.windows(0, -0.1, 2.5, 1.2, 1, sides=(1, 2, 3), wall=c)
    m.bands(0, -0.1, 2.5, 1.2, 1, y=0.06, h=0.3, sides=(0,))
    m.box(0, FLOOR, -0.1, 2.54, 0.04, 1.24, STONE_L)
    for f in (2, 3, 4):
        if not ms.FAR:
            m.box(0, f * FLOOR + 0.02, 0.56, 2.3, 0.025, 0.12, CONCRETE_D, bottom=True)
            m.box(0, f * FLOOR + 0.045, 0.612, 2.3, 0.09, 0.012, STEEL)
    m.box(0, 0.38, 0.72, 0.7, 0.05, 0.44, RED, bottom=True)
    for x in (-0.3, 0.3):
        m.box(x, 0, 0.88, 0.04, 0.38, 0.04, STONE_L)
    m.box(0, 0, 0.72, 0.4, 0.02, 0.44, RED)
    m.box(0, h, -0.1, 2.6, 0.06, 1.3, STONE_L, top=GRAVEL)
    m.box(-0.6, h + 0.06, -0.2, 0.5, 0.22, 0.5, CONCRETE)
    m.box(0.4, h + 0.06, 0.3, 1.1, 0.25, 0.04, RED)
    m.units(h + 0.06, (0.3, -0.3), (0.7, -0.3))


def hall_c(m):
    """Covered market: a wide round roof between low aisles."""
    c = rgb("b5795f")
    m.block(0, 0, 2.6, 2.4, 0.55, c)
    m.flat(0, 0.55, 0, 2.6, 2.4, SHEET, STONE_L)
    n = 6 if ms.FAR else 12
    arc = [(math.cos(math.pi * k / n) * 0.75, 0.62 + math.sin(math.pi * k / n) * 0.62) for k in range(n + 1)]
    for (x0, y0), (x1, y1) in zip(arc, arc[1:]):
        lit = abs((x0 + x1) / 2) < 0.3
        m.face([(x0, y0, 1.2), (x0, y0, -1.2), (x1, y1, -1.2), (x1, y1, 1.2)], GLASS_L if lit else SHEET, jit=0.02)
    for z, turn in ((1.2, 1), (-1.2, -1)):
        m.face([(x, y, z) for x, y in arc][::turn], GLASS_L)
        for (x0, y0), (x1, y1) in zip(arc, arc[1:]):
            m.pipe((x0, y0, z), (x1, y1, z), 0.05, STONE_L)
        for k in range(2, n - 1, 2):
            m.beam((arc[k][0], 0.6, z), (arc[k][0], arc[k][1], z), 0.03, STONE_L)
    for x in (-0.95, 0.95):
        m.awning(x, 1.2, 0.5, GREEN)
    m.pane(0, 0.02, 1.2, 0.6, 0.42, 0, DARK, STONE_L)
    for z in (-0.8, -0.27, 0.27, 0.8):
        for x, side in ((-1.3, 3), (1.3, 1)):
            m.pane(x, 0.1, z, 0.3, 0.28, side, GLASS_L, STONE_L)
    m.windows(0, 0, 2.6, 2.4, 1, sides=(2,), wall=c)


def offices_c(m):
    c = rgb("aeb1ab")
    m.yard(0.55, 0.65, 1.5, 1.3)
    m.block(-0.75, 0, 1.1, 2.6, 5 * FLOOR + 0.05, c)
    m.bands(-0.75, 0, 1.1, 2.6, 5)
    m.flat(-0.75, 5 * FLOOR + 0.05, 0, 1.1, 2.6)
    m.block(0.55, -0.75, 1.5, 1.05, 3 * FLOOR + 0.05, WHITE)
    m.bands(0.55, -0.75, 1.5, 1.05, 3, sides=(0, 1, 2))
    m.flat(0.55, 3 * FLOOR + 0.05, -0.75, 1.5, 1.05)
    m.box(0.1, 0, -0.1, 0.7, 0.5, 0.4, GLASS_L, top=SHEET_D)
    m.box(-0.75, 5 * FLOOR + 0.05, -0.4, 0.6, 0.24, 0.6, CONCRETE)
    m.units(5 * FLOOR + 0.05, (-0.95, 0.4), (-0.55, 0.4), (-0.95, 0.8), (-0.55, 0.8))
    m.units(3 * FLOOR + 0.05, (0.4, -0.7), (0.8, -0.7))
    m.pipe((-0.6, 2.4, -0.4), (-0.6, 3.1, -0.4), 0.025, STEEL)
    for x, z in ((0.35, 0.95), (1.05, 0.95), (1.05, 0.3)):
        m.tree(x, z, 0.16, 0.5)


# --- For everybody ------------------------------------------------------------------------------

def chapel_a(m):
    c = STONE_L
    m.block(0.05, 0, 1.3, 0.75, 0.62, c)
    m.pitched(0.05, 0.62, 0, 1.3, 0.75, 0.55, c, courses=7)
    m.box(-0.62, 0, 0, 0.12, 1.3, 0.5, c, WALL)
    m.box(-0.62, 1.3, 0, 0.12, 0.26, 0.24, c, WALL)
    m.box(-0.62, 1.56, 0, 0.16, 0.05, 0.3, STONE_D)
    m.pane(-0.68, 1.34, 0, 0.12, 0.17, 3, DARK, None)
    m.pane(-0.56, 1.34, 0, 0.12, 0.17, 1, DARK, None)
    m.pane(-0.68, 0.02, 0, 0.2, 0.36, 3, WOOD_D, STONE_D)
    m.windows(0.05, 0, 1.3, 0.75, 1, y=0.2, w=0.11, h=0.3, every=0.3, sides=(0, 2), frame=STONE_D, wall=c)
    m.box(-0.62, 1.61, 0, 0.02, 0.17, 0.02, DARK)
    m.box(-0.62, 1.7, 0, 0.02, 0.02, 0.09, DARK)
    for x, z in ((-0.3, 0.68), (0.0, 0.72), (0.3, 0.66), (0.6, 0.72), (0.15, -0.68), (0.5, -0.7)):
        m.box(x, 0, z, 0.08, 0.13, 0.03, STONE)
    m.tree(0.75, -0.6, 0.14, 0.55)


def fire_a(m):
    c = BRICK
    m.block(0.15, 0, 1.3, 1.3, 0.88, c)
    m.flat(0.15, 0.88, 0, 1.3, 1.3)
    for x in (-0.16, 0.46):
        m.shutter(x, 0.65, 0.48, 0.46, col=RED)
    m.windows(0.15, 0, 1.3, 1.3, 1, y=0.58, wall=c)
    m.windows(0.15, 0, 1.3, 1.3, 1, sides=(1, 2), wall=c)
    m.block(-0.68, -0.35, 0.4, 0.44, 2.0, c)
    m.hip(-0.68, 2.0, -0.35, 0.4, 0.44, 0.18, over=0.05, courses=2)
    for side in (0, 1, 2, 3):
        cx, cz, _l, _a, _b = m.wall_of(-0.68, -0.35, 0.4, 0.44, side)
        m.pane(cx, 1.62, cz, 0.2, 0.24, side, DARK, STONE_L)
    m.yard(0.15, 0.78, 1.3, 0.24)
    m.units(0.88, (0.4, -0.3), (0.0, -0.3))


def water_tower_a(m):
    n = 8 if ms.FAR else 14
    m.yard(0, 0, 1.2, 1.2, GRASS)
    m.prism(0, 0, 0, 0.32, 1.7, n, BRICK, WALL, top=0.85)
    m.prism(0, 1.7, 0, 0.28, 0.16, n, STONE_L, top=1.75, lid=False)
    m.prism(0, 1.86, 0, 0.49, 0.62, n, CREAM, WALL)
    m.prism(0, 2.46, 0, 0.53, 0.04, n, STONE_D)
    m.prism(0, 2.5, 0, 0.5, 0.3, n, ROOF_C, ROOF, top=0.1)
    m.entry(0, 0.31)
    for y in (0.6, 1.1):
        m.pane(0, y, 0.33 - y * 0.028, 0.1, 0.16, 0)
    if not ms.FAR:
        for k in range(n):
            a = math.tau * (k + 0.5) / n
            m.box(0.485 * math.cos(a), 2.1, 0.485 * math.sin(a), 0.07, 0.16, 0.07, DARK)


def town_hall_b(m):
    c = rgb("d2c6a8")
    h = 2 * FLOOR + 0.14
    m.block(0, -0.15, 2.5, 1.05, h, c)
    m.hip(0, h, -0.15, 2.5, 1.05, 0.44, over=0.07, courses=7)
    m.windows(0, -0.15, 2.5, 1.05, 2, y=0.18, h=0.25, storey=0.48, wall=c, frame=STONE_L, skip=((0, 0, 3), (1, 0, 3)))
    m.block(0, 0.32, 0.7, 0.3, h + 0.05, c)
    m.pitched(0, h + 0.05, 0.12, 0.7, 0.72, 0.26, c, along="z", courses=4)
    for x in (-0.28, -0.1, 0.1, 0.28):
        m.prism(x, 0.08, 0.56, 0.035, 0.52, 7, WHITE)
    m.box(0, 0.6, 0.53, 0.74, 0.06, 0.16, STONE_L, bottom=True)
    m.box(0, 0, 0.6, 0.8, 0.04, 0.36, STONE_L)
    m.box(0, 0.04, 0.56, 0.74, 0.04, 0.24, STONE_L)
    m.pane(0, 0.1, 0.47, 0.22, 0.36, 0, WOOD_D, STONE_L)
    m.pane(0, 0.7, 0.47, 0.22, 0.22, 0, GLASS, STONE_L)
    # Clock tower.
    m.box(0, h, -0.2, 0.46, 0.95, 0.46, c, WALL)
    m.box(0, h + 0.95, -0.2, 0.54, 0.05, 0.54, STONE_L)
    m.prism(0, h + 1.0, -0.2, 0.33, 0.5, 4, ROOF_C, ROOF, top=0.0, turn=math.pi / 4)
    for side in (0, 1, 2, 3):
        cx, cz, _l, _a, _b = m.wall_of(0, -0.2, 0.46, 0.46, side)
        m.pane(cx, h + 0.62, cz, 0.24, 0.24, side, WHITE, DARK)
    if not ms.FAR:
        m.beam((0, h + 0.74, 0.055), (0, h + 0.84, 0.055), 0.016, DARK)
        m.beam((0, h + 0.74, 0.055), (0.06, h + 0.7, 0.055), 0.016, DARK)
    for x in (-0.95, 0.95):
        m.chimney(x, h + 0.2, -0.2, 0.32)
        m.tree(x, 0.65, 0.14, 0.42)


def station_b(m):
    c = rgb("b98f6b")
    m.block(0, -0.15, 1.0, 0.85, 0.98, c)
    m.pitched(0, 0.98, -0.15, 1.0, 0.85, 0.4, c, along="z", courses=6)
    m.windows(0, -0.15, 1.0, 0.85, 1, y=0.6, wall=c, frame=STONE_L)
    m.pane(0, 1.05, 0.275, 0.17, 0.17, 0, WHITE, DARK)
    m.pane(-0.26, 0.05, 0.275, 0.2, 0.34, 0, WOOD_D, STONE_L)
    m.pane(0.26, 0.05, 0.275, 0.2, 0.34, 0, WOOD_D, STONE_L)
    for s in (-1, 1):
        m.block(s * 0.9, -0.15, 0.8, 0.7, 0.52, c)
        m.pitched(s * 0.9, 0.52, -0.15, 0.8, 0.7, 0.3, c, courses=5)
        m.windows(s * 0.9, -0.15, 0.8, 0.7, 1, wall=c, frame=STONE_L)
        m.chimney(s * 0.95, 0.7, -0.2, 0.26)
    # Platform and its roof; the track behind it.
    m.box(0, 0, 0.55, 2.7, 0.07, 0.4, CONCRETE)
    m.box(0, 0.42, 0.55, 2.4, 0.035, 0.44, SHEET_D, bottom=True)
    for k in range(5):
        m.box(-1.1 + k * 0.55, 0.07, 0.68, 0.035, 0.36, 0.035, GREEN)
    m.yard(0, 0.86, 2.7, 0.2, YARD)
    for z in (0.81, 0.91):
        m.box(0, 0.015, z, 2.7, 0.03, 0.018, RUST)


def hospital_c(m):
    c = WHITE
    h = 4 * FLOOR + 0.05
    m.yard(0, 0.9, 2.6, 0.8)
    m.block(0, -0.75, 2.65, 0.95, h, c)
    m.windows(0, -0.75, 2.65, 0.95, 4, wall=c, sides=(1, 2, 3))
    m.windows(0, -0.75, 2.65, 0.95, 4, wall=c, sides=(0,), skip=tuple((f, 0, 3) for f in range(4)))
    m.flat(0, h, -0.75, 2.65, 0.95)
    m.block(0, 0.1, 0.95, 0.85, h - FLOOR, c)
    m.windows(0, 0.1, 0.95, 0.85, 3, wall=c, sides=(1, 3))
    m.windows(0, 0.1, 0.95, 0.85, 2, y=0.58, wall=c, sides=(0,))
    m.flat(0, h - FLOOR, 0.1, 0.95, 0.85)
    m.pane(0, 0.03, 0.525, 0.5, 0.32, 0, GLASS_L, SHEET)
    m.box(0, 0.38, 0.72, 0.9, 0.05, 0.44, BLUE, bottom=True)
    for x in (-0.4, 0.4):
        m.box(x, 0, 0.88, 0.04, 0.38, 0.04, SHEET)
    # Landing pad on the roof: an H.
    m.prism(-0.7, h + 0.01, -0.75, 0.38, 0.05, 8 if ms.FAR else 16, TAR)
    y = h + 0.066
    for a, b, d, e in ((-0.87, -0.8, -0.95, -0.55), (-0.6, -0.53, -0.95, -0.55), (-0.8, -0.6, -0.785, -0.715)):
        m.face([(a, y, e), (b, y, e), (b, y, d), (a, y, d)], WHITE)
    m.box(0.35, h, -0.8, 0.5, 0.24, 0.45, CONCRETE)
    m.units(h, (0.85, -0.6), (0.85, -0.95))
    m.box(0.85, 0.02, 0.95, 0.34, 0.2, 0.18, WHITE, top=BLUE)
    for x in (-1.05, -0.75):
        m.tree(x, 0.5, 0.15, 0.5)


def school_c(m):
    c = rgb("c79c74")
    h = 2 * FLOOR + 0.06
    m.yard(0.1, 0.5, 2.3, 1.6, TAR)
    m.block(0, -0.9, 2.65, 0.75, h, c)
    m.pitched(0, h, -0.9, 2.65, 0.75, 0.36, c, courses=6)
    m.windows(0, -0.9, 2.65, 0.75, 2, w=0.22, h=0.25, wall=c, skip=((0, 0, 3),))
    m.block(-1.0, 0.35, 0.65, 1.75, h, c)
    m.pitched(-1.0, h, 0.3, 0.65, 1.85, 0.32, c, along="z", courses=6)
    m.windows(-1.0, 0.4, 0.65, 1.65, 2, w=0.22, h=0.25, wall=c, sides=(0, 1, 3))
    m.block(0.95, 0.05, 0.75, 1.1, 0.7, CREAM)
    m.flat(0.95, 0.7, 0.05, 0.75, 1.1)
    m.windows(0.95, 0.05, 0.75, 1.1, 1, y=0.4, w=0.24, h=0.18, wall=CREAM)
    m.entry(-0.0, -0.525, w=0.26)
    m.box(0, h + 0.3, -0.9, 0.26, 0.3, 0.26, c, WALL)
    m.prism(0, h + 0.6, -0.9, 0.22, 0.2, 4, ROOF_C, ROOF, top=0.0, turn=math.pi / 4)
    m.box(0.2, 0, 1.28, 1.6, 0.16, 0.04, STONE)
    for x, z in ((0.75, 1.0), (1.1, 1.0)):
        m.tree(x, z, 0.15, 0.5)
    if not ms.FAR:
        for a, b in (((-0.45, 0.9), (0.45, 0.9)), ((-0.45, 0.0), (0.45, 0.0))):
            m.face([(a[0], 0.018, a[1] + 0.012), (b[0], 0.018, a[1] + 0.012), (b[0], 0.018, a[1] - 0.012), (a[0], 0.018, a[1] - 0.012)], WHITE)


# --------------------------------------------------------------------------------------------

KINDS = [
    ("rural", (silos_a, stable_a, windmill_a, cowshed_b, longfarm_b, greenhouse_b, dairy_c)),
    ("low", (bungalow_a, villa_a, semis_b, garage_house_b, gardens_c, manor_c)),
    ("mid", (corner_a, walkup_a, narrow_a, town_row_b, mansard_b, court_c, flats_c)),
    ("high", (tower_a, point_a, slab_b, stepped_b, twins_c, big_block_c)),
    ("industry", (tanks_a, cement_a, substation_a, boiler_a, saw_hall_b, depot_b, chem_b, power_c, steel_c, refinery_c)),
    ("commerce", (petrol_a, office_a, shop_a, market_b, hotel_b, hall_c, offices_c)),
    ("civic", (chapel_a, fire_a, water_tower_a, town_hall_b, station_b, hospital_c, school_c)),
]


def build(make, seed, far):
    ms.FAR = far
    name = make.__name__
    m = Big(name + ("_lod" if far else ""), seed, name[-1])
    make(m)
    m.foundation()
    ms.FAR = False
    return m


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs, rows, seed = [], [], 200
    for kind, makes in KINDS:
        row = []
        for make in makes:
            seed += 1
            for far in (False, True):
                m = build(make, seed, far)
                gx, gz = GROUND[m.size]
                out = max(max(abs(p.x) - gx / 2, abs(p.y) - gz / 2) for p in m.v)
                top = max(p.z for p in m.v)
                o = m.make()
                obs.append(o)
                if not far:
                    row.append((o, m.size))
                    print("MODEL %-9s %-15s %.1f high (%4.1f m), %.2f inside its ground" % (kind, o.name, top, top / M, -out), end="")
                print("  %5d tris" % sum(len(p.vertices) - 2 for p in o.data.polygons), end="\n" if far else "")
        rows.append((kind, row))
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    print("wrote", OUT, OUT.stat().st_size // 1024, "KB,", len(obs), "models")
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args:
        pictures(obs, rows, Path(args[0]))


def pictures(obs, rows, folder):
    """One picture of each kind, to look at."""
    sc = bpy.context.scene
    mat = bpy.data.materials.new("paint")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    at = nt.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Col"
    g = nt.nodes.new("ShaderNodeGamma")
    g.inputs["Gamma"].default_value = 2.2
    nt.links.new(at.outputs["Color"], g.inputs["Color"])
    nt.links.new(g.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    for o in obs:
        o.data.materials.append(mat)
        o.hide_render = True
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 4
    sun.rotation_euler = (math.radians(40), math.radians(-25), 0)
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.65, 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 8
    sc.view_settings.view_transform = "Standard"
    tilt = math.radians(48)
    for kind, row in rows:
        x = 0.0
        for o, size in row:
            o.hide_render = False
            gx, _gz = GROUND[size]
            kx, ky, kz = LAID[size]
            o.scale = (kx, kz, ky)
            o.location = (x + gx / 2, 0, 0)
            x += gx + 0.35
        x -= 0.35
        cam.data.ortho_scale = x + 0.6
        cam.rotation_euler = (tilt, 0, 0)
        cam.location = (x / 2, -20 * math.sin(tilt), 20 * math.cos(tilt) + 0.7)
        sc.render.resolution_x = 1800
        sc.render.resolution_y = int(1800 * 4.6 / (x + 0.6))
        sc.render.filepath = str(folder / f"{kind}.png")
        bpy.ops.render.render(write_still=True)
        for o, _size in row:
            o.hide_render = True


if __name__ == "__main__":
    main()
