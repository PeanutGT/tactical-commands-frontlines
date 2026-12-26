"""Builds what stands round the landmarks of 合議城 in Blender and writes
art/models/sites.glb: outbuildings of the fort, lock, clock tower, council,
gear works, station and observatory, and the gardens, tracks, lamps and boats
between them. tools/heyi_sites.py lays them out.

    blender -b --factory-startup -P tools/blender/make_sites.py [-- <picture.png>]

Sizes and parts as in make_buildings.py; besides its a, b and c there are
n (2 x 1 cells) and t (1 x 1). Models ending in _p take up no cells: flat or
thin things that units pass over, y = 0 on the ground (or on the water).
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
import make_scenery as ms
import make_buildings as mb
import make_landmarks as ml
import detail as dt
from mathutils import Matrix, Vector
from make_buildings import blend, CREAM, FLOOR, GLASS_L, GRASS, PAVING, RED, ROOFING, SHEET, SHEET_D, STEEL, TAR, WHITE, YELLOW, rgb
from make_scenery import (BRICK, BRICK_D, CONCRETE, CONCRETE_D, DARK, GRAVEL, LEAF, LEAF_A, LEAF_C, METAL, ROOF_D, ROOT, RUST, STONE, STONE_D, STONE_L,
                          WALL, WOOD, WOOD_D, WOOD_L)
from make_landmarks import COPPER, FEDERATION, FORT, FORT_D, GOLD, LEAGUE, LEGION

OUT = ROOT / "art" / "models" / "sites.glb"
mb.GROUND.update({"n": (2, 1), "t": (1, 1)})
mb.LAID.update({"n": (1.0, 1.7, 1.0), "t": (1.0, 1.0, 1.0)})
COAL, BED = rgb("2c2b2a"), rgb("6b5138")
FLOWERS = (rgb("b8433f"), rgb("d9b24a"), rgb("8c5a94"), rgb("d8d2c4"))


def sides(ms_n, far_n):
    return far_n if ms.FAR else ms_n


OLIVE, OLIVE_D, BRASS, SANDY = rgb("6b6f4c"), rgb("55583c"), rgb("b08d45"), rgb("b7ab90")
STATUE, STATUE_D, SKYLIT, WATER, TURF, TURF_L = rgb("6a8a7c"), rgb("527062"), rgb("8298a5"), rgb("4f7f93"), rgb("72804c"), rgb("7d8a55")


def tube(a, b, r, m, n, col):
    """Round bar from a to b, both ends closed."""
    va, vb = Vector(a), Vector(b)
    d = vb - va
    keep = m.m.copy()
    m.m = m.m @ Matrix.Translation(va) @ d.to_track_quat("Y", "Z").to_matrix().to_4x4()
    m.prism(0, 0, 0, r, d.length, n, col, jit=0.03)
    m.face([(r * math.cos(math.tau * k / n), 0, r * math.sin(math.tau * k / n)) for k in range(n)], col, jit=0.03)
    m.m = keep


def wheel(m, x, y, z, r):
    """Iron wheel with its axle along z."""
    tube((x, y, z - 0.018), (x, y, z + 0.018), r, m, 12, DARK)
    tube((x, y, z - 0.024), (x, y, z + 0.024), r * 0.72, m, 10, STEEL)
    tube((x, y, z - 0.03), (x, y, z + 0.03), r * 0.25, m, 6, DARK)


def girder(m, x, y, z, length, col):
    """Rolled beam lying along x."""
    for v, w, h in ((0.0, 0.085, 0.014), (0.014, 0.022, 0.05), (0.064, 0.085, 0.014)):
        m.box(x, y + v, z, length, h, w, col, jit=0.08)


@dt.near
def bench(m, x, z):
    for k in range(3):
        m.box(x, 0.07, z - 0.035 + k * 0.045, 0.42, 0.014, 0.036, WOOD_L, bottom=True)
    for k in range(2):
        m.box(x, 0.105 + k * 0.05, z - 0.075, 0.42, 0.036, 0.014, WOOD_L)
    for s in (-1, 1):
        m.box(x + s * 0.17, 0, z, 0.022, 0.07, 0.11, DARK)
        m.box(x + s * 0.17, 0.07, z - 0.065, 0.022, 0.12, 0.018, DARK)
        m.box(x + s * 0.2, 0.12, z, 0.022, 0.014, 0.12, DARK, bottom=True)


@dt.near
def flower_box(m, x, y, z, w=0.2):
    """On a wall that looks south."""
    m.box(x, y - 0.03, z + 0.045, w, 0.045, 0.06, WOOD_D, bottom=True)
    for k in range(5):
        m.box(x + (k - 2) * w * 0.19, y + 0.015, z + 0.045 + 0.01 * (k % 2), 0.036, 0.035, 0.045, FLOWERS[(k + round(abs(x) * 10)) % 4] if k % 2 else LEAF_A)


@dt.near
def tracery(m, x, y, z, w, h, side):
    """Stone bars of a tall arched window."""
    at = ml.on_wall(x, z, side)
    for u, v, a, b in ((0, y + h * 0.42, 0.009, h * 0.42), (0, y + h * 0.3, w / 2, 0.008), (0, y + h * 0.62, w / 2, 0.008)):
        m.face([at(u - a, v - b, 0.028), at(u + a, v - b, 0.028), at(u + a, v + b, 0.028), at(u - a, v + b, 0.028)], STONE_L, jit=0.0)
    m.face([at(p, q, o) for p, q, o in ((-w / 2 - 0.04, y - 0.01, 0.05), (w / 2 + 0.04, y - 0.01, 0.05), (w / 2 + 0.04, y + 0.025, 0.02), (-w / 2 - 0.04, y + 0.025, 0.02))], STONE, jit=0.0)


# --- Fort -------------------------------------------------------------------

def barracks_b(m):
    """Vaulted quarters of the garrison, a gallery along the front."""
    m.fine = (0, 1, 2, 3)
    h = 2 * FLOOR
    m.block(0, -0.12, 2.75, 1.3, h, FORT)
    m.pitched(0, h, -0.12, 2.75, 1.3, 0.38, FORT, over=0.07, courses=9)
    for k in range(6):
        x = -1.14 + k * 0.456
        ml.arch(m, x, 0.02, 0.53, 0.26, 0.38, 0, DARK, STONE_L)
        m.pane(x, FLOOR + 0.13, 0.53, 0.15, 0.2, 0)
        m.pane(x, FLOOR + 0.13, -0.77, 0.15, 0.2, 2)
        m.pane(x, 0.13, -0.77, 0.15, 0.2, 2)
    for s in (1, 3):
        x = 1.375 if s == 1 else -1.375
        for z in (-0.42, 0.18):
            m.pane(x, FLOOR + 0.13, z, 0.15, 0.2, s)
        ml.arch(m, x, 0.02, -0.12, 0.2, 0.34, s, WOOD_D)
        ml.arch(m, x, h + 0.08, -0.12, 0.12, 0.16, s, DARK)
    m.box(0, FLOOR, 0.6, 2.8, 0.035, 0.18, STONE_L, bottom=True)
    m.box(0, 0, 0.72, 2.7, 0.03, 0.4, PAVING)
    for x in (-0.9, 0.0, 0.9):
        m.chimney(x, h + 0.2, -0.3, 0.38)
    dt.quoins(m, 0, -0.12, 2.75, 1.3, h)
    dt.bricks(m, 0, -0.12, 2.75, 1.3, h, FORT)
    dt.drain(m, 0, -0.12, 2.75, 1.3, h)
    dt.rail(m, (-1.38, 0.68), (1.38, 0.68), FLOOR + 0.035, 0.12, DARK)
    for x in (-0.68, 0.0, 0.68):
        dt.dormer(m, x, h + 0.07, 0.34, FORT)
        dt.skylight(m, x, h, -0.12, 1.3, 0.38, 0.45, s=-1)
    for k in range(7):
        x = -1.368 + k * 0.456
        if not ms.FAR:
            m.box(x, 0, 0.67, 0.05, FLOOR, 0.05, STONE_L)
    dt.lamp(m, -0.91, 0.36, 0.53)
    dt.lamp(m, 0.91, 0.36, 0.53)
    dt.barrels(m, (1.2, 0.8), (1.1, 0.86), y=0.03)
    dt.crates(m, (-1.2, 0.82), (-1.03, 0.85), y=0.03)


def magazine_a(m):
    """Powder store under a mound of earth, blast walls before its door."""
    m.stands_on(0, 0, 1.8, 1.8)
    dt.mound(m, 0, -0.14, 0.94, 0.8, 0.66)
    m.block(0, 0.52, 0.9, 0.5, 0.52, FORT_D)
    m.flat(0, 0.52, 0.52, 0.9, 0.5, STONE_D, STONE_L)
    ml.arch(m, 0, 0.02, 0.77, 0.34, 0.4, 0, WOOD_D)
    for s in (-1, 1):
        ml.solid(m, [(s * 0.62 - 0.2, 0.5), (s * 0.62 + 0.2, 0.5), (s * 0.62 + 0.2, 0.68), (s * 0.62 - 0.2, 0.68)], 0, 0.32, FORT, STONE_L, batter=0.06)
        m.prism(s * 0.33, 0.5, -0.2, 0.05, 0.26, sides(8, 5), METAL)
        m.prism(s * 0.33, 0.76, -0.2, 0.075, 0.04, sides(8, 5), SHEET_D, top=0.2)
    if ms.FAR:
        return
    dt.quoins(m, 0, 0.52, 0.9, 0.5, 0.52)
    dt.bricks(m, 0, 0.52, 0.9, 0.5, 0.52, FORT_D, sides=(0, 1, 3))
    # Iron door: straps, ring, and the powder sign over it.
    for y in (0.1, 0.2, 0.3):
        m.pane(0, y, 0.777, 0.3, 0.016, 0, METAL, None)
    m.pane(0, 0.02, 0.779, 0.01, 0.34, 0, DARK, None)
    m.pane(0, 0.45, 0.775, 0.13, 0.05, 0, YELLOW, DARK)
    dt.lamp(m, -0.27, 0.42, 0.77)
    m.box(0, 0, 0.86, 0.5, 0.025, 0.16, PAVING)
    dt.barrels(m, (0.36, 0.84), (0.47, 0.83), (0.42, 0.75))
    dt.sacks(m, -0.4, 0.84)
    for x, z in ((-0.7, -0.6), (0.62, -0.7), (0.75, 0.05), (-0.1, -0.85)):
        dt.bush(m, x, z, 0.08)
    m.box(0, 0.5, -0.45, 0.16, 0.2, 0.16, FORT, top=STONE_L)


def gun_t(m):
    """Old fortress gun on its turntable."""
    m.stands_on(0, 0, 0.9, 0.9)
    n = sides(24, 8)
    m.prism(0, 0, 0, 0.46, 0.05, n, STONE_L)
    m.prism(0, 0.05, 0, 0.42, 0.03, n, STONE)
    m.prism(0, 0.08, 0, 0.32, 0.04, n, STEEL)
    for s in (-1, 1):
        ml.solid(m, [(s * 0.13 - 0.025, -0.28), (s * 0.13 + 0.025, -0.28), (s * 0.13 + 0.025, 0.18), (s * 0.13 - 0.025, 0.18)], 0.12, 0.2, OLIVE, OLIVE_D, batter=0.25)
    tube((0, 0.27, -0.26), (0, 0.33, 0.12), 0.085, m, 10, METAL)
    tube((0, 0.33, 0.12), (0, 0.4, 0.6), 0.05, m, 10, METAL)
    tube((0, 0.395, 0.56), (0, 0.405, 0.64), 0.066, m, 10, DARK)
    if ms.FAR:
        return
    tube((0, 0.265, -0.31), (0, 0.27, -0.26), 0.1, m, 10, STEEL)
    tube((0.0, 0.25, 0.1), (0.0, 0.33, 0.36), 0.026, m, 6, SHEET)
    # Shield in two halves, sights, hand wheels, shells in their rack.
    for s in (-1, 1):
        m.box(s * 0.16, 0.16, 0.17, 0.17, 0.27, 0.02, OLIVE, bottom=True)
        m.prism(s * 0.18, 0.24, -0.1, 0.01, 0.01, 6, DARK)
        ml.cog(m, s * 0.16, 0.24, -0.12, 0.06, 1 if s > 0 else 3, STEEL, teeth=8, t=0.02)
    for k in range(12):
        a = math.tau * k / 12
        m.box(0.37 * math.cos(a), 0.08, 0.37 * math.sin(a), 0.025, 0.015, 0.025, DARK)
    for k in range(4):
        m.prism(-0.3 + 0.05 * k, 0.05, -0.33, 0.018, 0.08, 6, BRASS)
        m.prism(-0.3 + 0.05 * k, 0.13, -0.33, 0.018, 0.04, 6, METAL, top=0.1)
    m.box(0.27, 0.05, -0.3, 0.14, 0.07, 0.1, OLIVE_D)


# --- Lock and river ---------------------------------------------------------

def lockhouse_a(m):
    """The keeper's house, its gauge board and lifebelt."""
    m.fine = (0, 1, 2, 3)
    c, h = CREAM, 2 * FLOOR
    m.block(-0.2, -0.15, 1.3, 1.05, h, c)
    m.hip(-0.2, h, -0.15, 1.3, 1.05, 0.42, over=0.06, courses=8)
    m.windows(-0.2, -0.15, 1.3, 1.05, 2, wall=c, skip=((0, 0, 1),))
    m.entry(-0.2, 0.375, w=0.2)
    m.block(0.7, -0.2, 0.5, 0.8, 0.45, BRICK)
    m.flat(0.7, 0.45, -0.2, 0.5, 0.8)
    m.yard(0, 0.65, 1.8, 0.5)
    m.box(0.55, 0, 0.75, 0.05, 0.75, 0.05, WHITE)
    m.pane(0.55, 0.1, 0.78, 0.1, 0.6, 0, WHITE, DARK)
    m.chimney(-0.5, h + 0.15, -0.3, 0.36)
    if ms.FAR:
        return
    for k in range(9):
        m.pane(0.535 if k % 2 else 0.55, 0.13 + k * 0.062, 0.79, 0.035 if k % 2 else 0.07, 0.016, 0, RED if k > 6 else DARK, None)
    dt.quoins(m, -0.2, -0.15, 1.3, 1.05, h, s=0.085)
    dt.ledge(m, -0.2, -0.15, 1.3, 1.05, FLOOR - 0.01, out=0.02, h=0.03)
    dt.drain(m, -0.2, -0.15, 1.3, 1.05, h)
    dt.bricks(m, 0.7, -0.2, 0.5, 0.8, 0.45, BRICK, sides=(0, 1, 2))
    # Porch, lifebelt, boat hook, bench and flower boxes.
    for s in (-1, 1):
        m.box(-0.2 + s * 0.17, 0, 0.55, 0.03, 0.36, 0.03, WHITE)
    m.pitched(-0.2, 0.36, 0.47, 0.42, 0.24, 0.12, WHITE, along="z", over=0.02, courses=2)
    at = ml.on_wall(0.7, 0.2, 0)
    for k in range(12):
        a, b = math.tau * k / 12, math.tau * (k + 1) / 12
        m.face([at(r * math.cos(t), 0.25 + r * math.sin(t), 0.03) for r, t in ((0.045, a), (0.09, a), (0.09, b), (0.045, b))], WHITE if k % 3 == 0 else RED, jit=0.0)
    m.beam((0.88, 0.02, 0.28), (0.88, 0.62, 0.23), 0.016, WOOD_L)
    bench(m, -0.62, 0.52)
    for x in (-0.63, 0.23):
        flower_box(m, x, FLOOR + 0.1, 0.375)
    m.prism(0.7, 0.45, -0.35, 0.1, 0.22, 10, SHEET, lid_col=SHEET_D)
    dt.rail(m, (-0.88, 0.88), (0.88, 0.88), 0.016, 0.16, WHITE)
    dt.barrels(m, (0.8, 0.6), (0.7, 0.62), y=0.016)


def crane_a(m):
    """Slewing quay crane with a lattice jib."""
    m.stands_on(0, 0, 1.3, 1.3)
    m.yard(0, 0, 1.6, 1.6, CONCRETE)
    foot = [(-0.42, -0.42), (0.42, -0.42), (0.42, 0.42), (-0.42, 0.42)]
    for x, z in foot:
        m.pipe((x, 0, z), (x * 0.6, 0.8, z * 0.6), 0.07, YELLOW)
        m.box(x, 0, z, 0.15, 0.08, 0.15, STEEL)
    m.box(0, 0.8, 0, 0.7, 0.07, 0.7, STEEL, bottom=True)
    m.block(0, -0.1, 0.5, 0.62, 0.42, YELLOW, y=0.87)
    m.pane(0, 1.0, 0.21, 0.36, 0.2, 0, GLASS_L)
    tip = (0.12, 1.95, 0.95)
    if ms.FAR:
        m.pipe((0, 1.1, 0.2), tip, 0.07, YELLOW)
    m.pipe((0, 1.42, -0.3), tip, 0.02, STEEL)
    m.pipe(tip, (0.12, 1.1, 0.95), 0.015, DARK)
    m.box(0.12, 1.02, 0.95, 0.08, 0.1, 0.08, RED)
    if ms.FAR:
        return
    m.fine = (0, 1, 3)
    # Bracing of the legs, jib of four rails, winch house, load on its hook.
    for (a, b), (c, d) in zip(foot, foot[1:] + foot[:1]):
        m.beam((a, 0.05, b), (c * 0.72, 0.55, d * 0.72), 0.025, YELLOW)
        m.beam((c, 0.05, d), (a * 0.72, 0.55, b * 0.72), 0.025, YELLOW)
    n = 8

    def rail(u, v, t):
        k = 1 - 0.75 * t
        return (u * 0.09 * k + tip[0] * t, 1.08 + v * 0.09 * k + (tip[1] - 1.08) * t, 0.2 + (tip[2] - 0.2) * t)

    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    for c in corners:
        m.beam(rail(*c, 0), rail(*c, 1), 0.02, YELLOW)
    for k in range(n):
        for i in range(4):
            c, d = corners[i], corners[(i + 1) % 4]
            m.beam(rail(*c, k / n), rail(*d, (k + 1) / n), 0.011, YELLOW)
    m.pitched(0, 1.29, -0.1, 0.5, 0.62, 0.12, YELLOW, along="z", over=0.03, courses=2, col=SHEET, part=ms.PLAIN)
    for s, x in ((1, 0.25), (3, -0.25)):
        m.pane(x, 1.0, 0.05, 0.2, 0.18, s, GLASS_L)
    m.box(0, 0.92, -0.46, 0.4, 0.26, 0.12, CONCRETE_D)
    dt.rail(m, (-0.34, 0.34), (0.34, 0.34), 0.87, 0.12, YELLOW)
    dt.rail(m, (0.34, 0.34), (0.34, -0.34), 0.87, 0.12, YELLOW)
    dt.rail(m, (-0.34, -0.34), (-0.34, 0.34), 0.87, 0.12, YELLOW)
    dt.ladder(m, -0.27, 0.27, 0.02, 0.8)
    dt.crates(m, (0.55, 0.62), (0.68, 0.55), (0.6, 0.45), (-0.62, -0.6), y=0.016)
    dt.barrels(m, (-0.66, 0.6), (-0.55, 0.66), y=0.016)
    for x in (-0.75, 0.75):
        m.prism(x, 0.016, 0.72, 0.035, 0.1, 8, DARK, lid_col=YELLOW)


def jetty_p(m):
    """Landing stage on piles, two boats tied up."""
    m.box(0, 0.10, 0, 2.6, 0.05, 0.42, WOOD_L, bottom=True)
    if not ms.FAR:
        for k in range(12):
            m.box(-1.2 + k * 0.218, 0.152, 0, 0.012, 0.004, 0.42, WOOD_D)
    for k in range(5):
        for z in (-0.2, 0.2):
            m.prism(-1.2 + k * 0.6, -0.35, z, 0.03, 0.65, 6, WOOD_D)
    for x, z, col in ((-0.6, 0.46, RED), (0.55, -0.48, LEAGUE)):
        hull = [(x - 0.42, z - 0.1), (x + 0.26, z - 0.13), (x + 0.5, z), (x + 0.26, z + 0.13), (x - 0.42, z + 0.1)]
        ml.solid(m, hull, -0.02, 0.13, col, WOOD_L, batter=-0.08)
        m.box(x - 0.12, 0.11, z, 0.22, 0.12, 0.16, WHITE, top=SHEET)


def wreck_p(m):
    """Girders of the blown bridge lying in the river."""
    for a, b in (((-1.2, -0.2, 0.3), (0.2, 0.28, -0.2)), ((-1.0, -0.2, -0.2), (0.4, 0.22, 0.3)), ((0.3, -0.2, -0.4), (1.2, 0.2, 0.2))):
        m.pipe(a, b, 0.09, RUST)
    for t in (0.2, 0.45, 0.7):
        m.pipe((-1.2 + 1.4 * t, -0.2 + 0.48 * t, 0.3 - 0.5 * t), (-1.0 + 1.4 * t, -0.2 + 0.42 * t, -0.2 + 0.5 * t), 0.045, RUST)
    m.box(0.9, -0.2, -0.45, 0.6, 0.32, 0.4, CONCRETE_D, taper=0.8)
    m.box(-0.7, -0.2, 0.65, 0.42, 0.28, 0.36, CONCRETE, taper=0.75)


def tollhouse_a(m):
    """Guard house of a bridgehead, its barrier up."""
    m.fine = (0, 1, 2, 3)
    h = 2 * FLOOR
    m.block(-0.25, -0.1, 1.1, 1.0, h, STONE_L)
    m.hip(-0.25, h, -0.1, 1.1, 1.0, 0.45, over=0.06, col=ROOF_D, courses=8)
    m.windows(-0.25, -0.1, 1.1, 1.0, 2, wall=STONE_L, skip=((0, 0, 1),))
    ml.arch(m, -0.25, 0.02, 0.4, 0.24, 0.38, 0, WOOD_D)
    m.box(0.62, 0, 0.55, 0.12, 0.3, 0.12, STEEL)
    for k in range(6):
        m.pipe((0.62 + 0.03 * k, 0.28 + 0.14 * k, 0.55), (0.65 + 0.03 * k, 0.42 + 0.14 * k, 0.55), 0.045, RED if k % 2 else WHITE)
    ml.banner(m, -0.6, 0.55, 0.42, 0.18, 0.3, LEGION)
    if ms.FAR:
        return
    dt.quoins(m, -0.25, -0.1, 1.1, 1.0, h, STONE, s=0.09)
    dt.bricks(m, -0.25, -0.1, 1.1, 1.0, h, STONE_L, thick=7, w=0.12, t=0.05)
    dt.ledge(m, -0.25, -0.1, 1.1, 1.0, FLOOR - 0.01, STONE, 0.025)
    dt.drain(m, -0.25, -0.1, 1.1, 1.0, h, sides=(0,))
    dt.pots(m, -0.5, h + 0.1, -0.3)
    dt.lamp(m, -0.07, 0.36, 0.4)
    # Sentry box in stripes, sandbags, spiked posts.
    for k in range(5):
        m.box(0.62, k * 0.08, 0.12, 0.2, 0.08, 0.2, RED if k % 2 else WHITE, jit=0.0)
    m.pane(0.62, 0.02, 0.22, 0.11, 0.28, 0, DARK, None)
    m.prism(0.62, 0.4, 0.12, 0.16, 0.13, 4, ROOF_D, top=0.0, turn=math.pi / 4)
    for r in range(3):
        for k in range(5 - r):
            m.blob(-0.68 + (k + r * 0.5) * 0.12, 0.03 + r * 0.05, 0.75, 0.066, 0.03, 0.045, [dt.SACK], sub=0, rough=0.08)
    for x in (0.1, 0.32):
        m.box(x, 0, 0.72, 0.07, 0.17, 0.07, STONE, top=STONE_L, taper=0.8)
    m.beam((0.1, 0.13, 0.72), (0.32, 0.13, 0.72), 0.016, DARK)


# --- Clock tower and council --------------------------------------------------

def nave_b(m):
    """Assembly hall of the river guild: buttressed brick, tall windows."""
    h = 0.95
    m.block(0.1, 0, 2.5, 1.15, h, BRICK, base=STONE)
    m.pitched(0.1, h, 0, 2.5, 1.15, 0.75, BRICK, over=0.05, courses=13)
    for k in range(5):
        x = -0.95 + k * 0.52
        for z, s in ((0.575, 0), (-0.575, 2)):
            ml.arch(m, x, 0.2, z, 0.2, 0.6, s, GLASS_L, STONE_L)
            tracery(m, x, 0.2, z, 0.2, 0.6, s)
        if k < 4:
            for s in (-1, 1):
                m.box(x + 0.26, 0, s * 0.68, 0.1, 0.5, 0.22, BRICK_D, top=STONE_L, taper=0.9)
                m.box(x + 0.26, 0.5, s * 0.64, 0.09, 0.3, 0.13, BRICK_D, top=STONE_L, taper=0.7)
    ml.arch(m, 1.35, 0.02, 0.0, 0.34, 0.6, 1, WOOD_D, STONE_L)
    m.prism(-0.9, h + 0.6, 0, 0.12, 0.3, 8, STONE_L)
    m.prism(-0.9, h + 0.9, 0, 0.15, 0.55, 8, COPPER, top=0.03)
    m.yard(1.32, 0, 0.28, 0.8)
    if ms.FAR:
        return
    m.fine = (0, 1, 2, 3)
    dt.bricks(m, 0.1, 0, 2.5, 1.15, h, BRICK, thick=11)
    dt.quoins(m, 0.1, 0, 2.5, 1.15, h)
    dt.ledge(m, 0.1, 0, 2.5, 1.15, h - 0.07, STONE_L, 0.03, 0.04)
    for k in range(4):
        x = -0.95 + 0.26 + k * 0.52
        for s in (-1, 1):
            if s > 0:
                dt.dormer(m, x, h + 0.13, 0.42, BRICK, 0.16, 0.12, 0.26)
            else:
                dt.skylight(m, x, h, 0, 1.15, 0.75, 0.4, 0.12, 0.16, s=-1)
    # Round window over the door, weather cock, gable crosses, pinnacles.
    ml.clock(m, 1.35, h + 0.27, 0, 0.17, 1, glass=GLASS_L)
    for x in (1.38, -1.18):
        m.box(x, h + 0.75, 0, 0.03, 0.16, 0.03, STONE_L)
        m.box(x, h + 0.84, 0, 0.03, 0.03, 0.1, STONE_L)
        for z in (-0.56, 0.56):
            m.prism(x, h, z, 0.055, 0.14, 4, STONE_L, turn=math.pi / 4)
            m.prism(x, h + 0.14, z, 0.055, 0.16, 4, COPPER, top=0.0, turn=math.pi / 4)
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        m.box(-0.9 + 0.112 * math.cos(a), h + 0.68, 0.112 * math.sin(a), 0.045, 0.15, 0.045, DARK)
    m.beam((-0.9, h + 1.42, 0), (-0.9, h + 1.62, 0), 0.014, GOLD)
    m.box(-0.87, h + 1.6, 0, 0.12, 0.05, 0.012, GOLD, bottom=True)
    dt.lamp(m, 1.35, 0.55, 0.26, 1)
    dt.lamp(m, 1.35, 0.55, -0.26, 1)
    for k in range(9):
        dt.bush(m, -1.12 + k * 0.28, 0.86 if k % 2 else 0.88, 0.06)


def wing_b(m):
    """Offices of the council behind a colonnade."""
    m.fine = (0, 1, 2, 3)
    h = 2 * FLOOR + 0.1
    m.block(0, -0.2, 2.75, 1.15, h, STONE_L)
    m.flat(0, h, -0.2, 2.75, 1.15, ROOFING, STONE)
    m.windows(0, -0.2, 2.75, 1.15, 2, sides=(1, 2, 3), wall=STONE_L)
    m.windows(0, -0.2, 2.75, 1.15, 1, y=0.62, sides=(0,), wall=STONE_L)
    m.box(0, 0, 0.6, 2.75, 0.05, 0.5, PAVING)
    for k in range(9):
        x = -1.28 + k * 0.32
        m.prism(x, 0.05, 0.72, 0.045, 0.44, sides(10, 4), WHITE, WALL, top=0.86)
        if not ms.FAR:
            m.box(x, 0.05, 0.72, 0.12, 0.035, 0.12, STONE)
            m.box(x, 0.455, 0.72, 0.11, 0.035, 0.11, WHITE)
    m.box(0, 0.49, 0.58, 2.75, 0.07, 0.42, STONE_L, bottom=True)
    m.prism(0, h, -0.2, 0.36, 0.05, sides(18, 8), STONE)
    m.prism(0, h + 0.05, -0.2, 0.3, 0.17, sides(18, 8), STONE_L)
    ml.dome(m, 0, h + 0.22, -0.2, 0.3, 0.26, COPPER, ribs=ml.COPPER_D)
    for x, c in ((-0.9, LEAGUE), (0.9, FEDERATION)):
        ml.banner(m, x, 0.58, 0.4, 0.2, 0.36, c)
    if ms.FAR:
        return
    m.prism(0, h + 0.47, -0.2, 0.06, 0.1, 8, GOLD, top=0.6)
    for k in range(9):
        a = math.tau * k / 9
        m.box(0.29 * math.cos(a), h + 0.08, -0.2 + 0.29 * math.sin(a), 0.06, 0.11, 0.06, DARK)
    dt.pilasters(m, 0, -0.2, 2.75, 1.15, h - 0.05, STONE, 8, 2)
    dt.quoins(m, 0, -0.2, 2.75, 1.15, h, STONE)
    dt.ledge(m, 0, -0.2, 2.75, 1.15, h - 0.08, WHITE, 0.045, 0.05)
    dt.ledge(m, 0, -0.2, 2.75, 1.15, FLOOR + 0.06, WHITE, 0.022)
    dt.bricks(m, 0, -0.2, 2.75, 1.15, h, STONE_L, thick=5, w=0.14, t=0.05)
    # Balustrade over the columns, urns on the parapet, doors behind.
    dt.rail(m, (-1.35, 0.76), (1.35, 0.76), 0.56, 0.1, WHITE, every=0.1, t=0.022)
    for k in range(7):
        x = -1.32 + k * 0.44
        m.box(x, h + 0.05, 0.36, 0.09, 0.06, 0.09, STONE)
        m.prism(x, h + 0.11, 0.36, 0.025, 0.07, 6, WHITE, top=2.0)
    for x in (-0.64, 0.0, 0.64):
        ml.arch(m, x, 0.05, 0.375, 0.17, 0.34, 0, WOOD_D, WHITE)
    for x in (-0.96, -0.32, 0.32, 0.96):
        m.pane(x, 0.12, 0.375, 0.15, 0.22, 0)
    for x in (-0.85, 0.85):
        m.box(x, h + 0.008, -0.2, 0.5, 0.05, 0.4, STONE)
        m.pitched(x, h + 0.058, -0.2, 0.46, 0.36, 0.13, GLASS_L, courses=1, over=0.0, col=GLASS_L, part=ms.PLAIN, wall_part=ms.PLAIN)
        for k in range(1, 5):
            u = x - 0.23 + 0.092 * k
            for s in (-1, 1):
                m.beam((u, h + 0.075, -0.2 + s * 0.18), (u, h + 0.2, -0.2), 0.012, WHITE)
    for x, z in ((-0.45, -0.55), (0.5, -0.5), (1.2, -0.4), (-1.2, 0.0)):
        dt.pots(m, x, h, z, 0.15, 0.1, 0.2)
    dt.lamp(m, -0.16, 0.36, 0.375)
    dt.lamp(m, 0.16, 0.36, 0.375)


def statue_t(m):
    """Rider on a plinth, his sabre raised."""
    m.stands_on(0, 0, 0.9, 0.9)
    m.box(0, 0, 0, 0.94, 0.04, 0.94, PAVING)
    m.box(0, 0.04, 0, 0.72, 0.04, 0.84, STONE_L)
    m.box(0, 0.08, 0, 0.46, 0.46, 0.7, STONE_L, taper=0.88)
    m.box(0, 0.54, 0, 0.46, 0.05, 0.68, STONE)
    y = 0.59
    c, d = STATUE, STATUE_D
    legs = (((-0.07, 0.3, 0.17), (-0.07, 0.17, 0.33), (-0.07, 0.07, 0.27)), ((0.07, 0.28, 0.18), (0.07, 0.14, 0.2), (0.07, 0.0, 0.18)),
            ((-0.07, 0.28, -0.18), (-0.07, 0.14, -0.23), (-0.07, 0.0, -0.17)), ((0.07, 0.28, -0.18), (0.07, 0.14, -0.27), (0.07, 0.0, -0.23)))
    if ms.FAR:
        for a, _b, e in legs:
            m.pipe((a[0], y + a[1], a[2]), (e[0], y + e[1], e[2]), 0.05, d)
    else:
        for a, b, e in legs:
            tube((a[0], y + a[1], a[2]), (b[0], y + b[1], b[2]), 0.032, m, 6, c)
            tube((b[0], y + b[1], b[2]), (e[0], y + e[1], e[2]), 0.02, m, 6, d)
            m.box(e[0], y + e[1], e[2] + 0.01, 0.045, 0.03, 0.055, d)
    sub = 0 if ms.FAR else 2
    m.blob(0, y + 0.31, -0.01, 0.1, 0.105, 0.27, [c, c, d], sub=sub, rough=0.02)
    m.blob(0, y + 0.33, -0.18, 0.105, 0.11, 0.12, [c, c, d], sub=min(sub, 1), rough=0.02)
    tube((0, y + 0.34, 0.17), (0, y + 0.55, 0.32), 0.062, m, sides(8, 5), c)
    tube((0, y + 0.56, 0.29), (0, y + 0.49, 0.46), 0.042, m, sides(8, 5), c)
    # Rider.
    m.blob(0, y + 0.56, -0.05, 0.075, 0.15, 0.06, [c, c, d], sub=min(sub, 1), rough=0.02)
    m.blob(0, y + 0.76, -0.04, 0.045, 0.055, 0.05, [c, c, d], sub=min(sub, 1), rough=0.02)
    m.pipe((0.07, y + 0.64, -0.04), (0.17, y + 0.8, 0.06), 0.035, c)
    m.pipe((0.17, y + 0.8, 0.06), (0.26, y + 1.06, 0.2), 0.016, GOLD)
    if ms.FAR:
        return
    for s in (-1, 1):
        tube((s * 0.07, y + 0.45, -0.03), (s * 0.12, y + 0.3, 0.09), 0.033, m, 6, c)
        tube((s * 0.12, y + 0.3, 0.09), (s * 0.12, y + 0.15, 0.03), 0.026, m, 6, d)
        m.box(s * 0.025, y + 0.59, 0.27, 0.018, 0.05, 0.02, d)
        m.pane(s * 0.215, 0.2, 0, 0.36, 0.18, 1 if s > 0 else 3, GOLD, STONE)
    tube((-0.07, y + 0.64, -0.04), (-0.05, y + 0.5, 0.14), 0.024, m, 6, c)
    m.prism(0, y + 0.79, -0.04, 0.062, 0.02, 8, d)
    m.prism(0, y + 0.81, -0.04, 0.042, 0.05, 8, c, top=0.8)
    # Mane, tail, cloak and saddle cloth.
    m.beam((0, y + 0.42, 0.17), (0, y + 0.6, 0.27), 0.03, d)
    tube((0, y + 0.36, -0.28), (0, y + 0.12, -0.36), 0.03, m, 5, d)
    m.face([(-0.08, y + 0.68, -0.09), (-0.13, y + 0.36, -0.25), (0.13, y + 0.36, -0.25), (0.08, y + 0.68, -0.09)], d)
    m.box(0, y + 0.36, -0.03, 0.22, 0.045, 0.18, d)
    m.pane(0, 0.2, 0.327, 0.24, 0.16, 0, GOLD, STONE)
    for x in (-0.42, 0.42):
        for z in (-0.42, 0.42):
            m.prism(x, 0.04, z, 0.03, 0.14, 6, STONE_D)
            m.prism(x, 0.18, z, 0.035, 0.03, 6, STONE_L, top=0.3)
    q = [(-0.42, -0.42), (0.42, -0.42), (0.42, 0.42), (-0.42, 0.42)]
    for (a, b), (e, f) in zip(q, q[1:] + q[:1]):
        mx, mz = (a + e) / 2, (b + f) / 2
        m.beam((a, 0.16, b), (mx, 0.1, mz), 0.014, DARK)
        m.beam((mx, 0.1, mz), (e, 0.16, f), 0.014, DARK)
    for k in range(9):
        a = math.pi * (k + 0.5) / 9
        m.box(0.15 * math.cos(a), 0.08, 0.36 + 0.05 * math.sin(a), 0.05, 0.03, 0.04, m.rng.choice(FLOWERS))


def flags_p(m):
    """Flags of the three powers."""
    n = 1 if ms.FAR else 6
    for x, c in ((-0.7, LEAGUE), (0.0, FEDERATION), (0.7, LEGION)):
        m.prism(x, 0, 0, 0.12, 0.03, sides(10, 6), STONE)
        m.prism(x, 0.03, 0, 0.08, 0.05, sides(10, 6), STONE_L)
        m.pipe((x, 0, 0), (x, 1.25, 0), 0.025, WHITE)
        m.prism(x, 1.25, 0, 0.028, 0.045, 6, GOLD, top=0.5)
        for k in range(n):
            a, b = k / n, (k + 1) / n
            p = [(x + 0.012 + 0.45 * t, 0.05 * t * math.sin(t * 7.0), -0.05 * t * t) for t in (a, b)]
            for v0, v1, col in ((0.88, 0.95, c), (0.95, 1.13, c), (1.13, 1.2, c if k else GOLD)) if n > 1 else ((0.88, 1.2, c),):
                q = [(p[0][0], v0 + p[0][2], p[0][1]), (p[1][0], v0 + p[1][2], p[1][1]), (p[1][0], v1 + p[1][2], p[1][1]), (p[0][0], v1 + p[0][2], p[0][1])]
                m.face(q, col, jit=0.02)
                m.face([(u, v, w - 0.004) for u, v, w in q[::-1]], col, jit=0.02)
        if not ms.FAR:
            m.pane(x + 0.24, 0.97, 0.052, 0.1, 0.1, 0, GOLD, None)
            m.beam((x - 0.03, 0.1, 0.02), (x - 0.02, 1.2, 0.0), 0.007, DARK)


def lamps_p(m):
    """Three street lamps, the benches between them, a bin and planters."""
    for x in (-1.2, 0.0, 1.2):
        m.prism(x, 0, 0, 0.06, 0.05, 8, DARK)
        m.prism(x, 0.05, 0, 0.04, 0.1, 8, DARK, top=0.6)
        m.pipe((x, 0, 0), (x, 0.62, 0), 0.022, DARK)
        if ms.FAR:
            m.prism(x, 0.62, 0, 0.05, 0.1, 6, dt.LAMP, top=1.3)
            continue
        # Two lanterns on a curved arm.
        for s in (-1, 1):
            m.beam((x, 0.56, 0), (x + s * 0.1, 0.62, 0), 0.014, DARK)
            m.prism(x + s * 0.11, 0.6, 0, 0.03, 0.08, 6, dt.LAMP, top=1.35)
            m.prism(x + s * 0.11, 0.68, 0, 0.052, 0.035, 6, DARK, top=0.15)
        m.prism(x, 0.62, 0, 0.02, 0.07, 6, GOLD, top=0.1)
    for x in (-0.6, 0.6):
        if ms.FAR:
            m.box(x, 0.06, 0, 0.42, 0.03, 0.12, WOOD_L)
        else:
            bench(m, x, 0)
    if ms.FAR:
        return
    for x in (-0.25, 0.95):
        m.prism(x, 0, 0.0, 0.035, 0.1, 8, OLIVE_D, top=1.15, lid_col=DARK)
    for x in (-0.95, 0.25):
        m.box(x, 0, 0, 0.17, 0.09, 0.17, STONE, top=BED, taper=1.12)
        dt.bush(m, x, 0, 0.075, 0.08)
        for k in range(4):
            m.box(x + m.rng.uniform(-0.05, 0.05), 0.16, m.rng.uniform(-0.05, 0.05), 0.03, 0.03, 0.03, m.rng.choice(FLOWERS))


# --- Gardens ------------------------------------------------------------------

def bed(m, pts, col):
    """Flower bed in a stone edge."""
    ml.solid(m, pts, 0.0, 0.05, STONE_L, BED)
    cx, cz = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)

    def inner(k):
        return [(cx + (x - cx) * k, cz + (z - cz) * k) for x, z in pts]
    ml.solid(m, inner(0.86), 0.05, 0.04, LEAF_C, ms.LEAF_B if ms.FAR else LEAF_A, part=LEAF)
    if ms.FAR:
        ml.solid(m, inner(0.55), 0.09, 0.02, col, col)
        return
    # Rows of flowers, one colour outside and another within.
    other = FLOWERS[(FLOWERS.index(col) + 1) % len(FLOWERS)]
    for r, c, n in ((0.76, col, 5), (0.4, other, 3)):
        q = inner(r)
        for a, b in zip(q, q[1:] + q[:1]):
            for k in range(max(1, min(n, round(math.dist(a, b) / 0.12)))):
                t = (k + 0.5) / max(1, min(n, round(math.dist(a, b) / 0.12)))
                m.prism(a[0] + (b[0] - a[0]) * t, 0.09, a[1] + (b[1] - a[1]) * t, 0.036, m.rng.uniform(0.035, 0.06), 6, c, top=0.7, jit=0.14)


def ring(r0, r1, a0, a1, n):
    """Outline of a piece of a ring, corner by corner, clockwise from above."""
    n = max(2, n // 2) if ms.FAR else n
    at = [a0 + (a1 - a0) * k / n for k in range(n + 1)]
    return [(r1 * math.cos(a), r1 * math.sin(a)) for a in at] + [(r0 * math.cos(a), r0 * math.sin(a)) for a in at[::-1]]


def garden_p(m):
    """Square of lawns and beds round a small fountain, clipped hedges outside."""
    # Paths between the lawns only: ground hidden under them would shade it.
    for x, z, lx, lz in ((0, 0, 0.5, 2.9), (-0.85, 0, 1.2, 0.5), (0.85, 0, 1.2, 0.5)):
        m.level(x, z, lx, lz, 0.012, SANDY, 5)
    for x in (-1, 1):
        for z in (-1, 1):
            m.level(x * 0.8, z * 0.8, 1.1, 1.1, 0.02, STONE_L, 2)
            m.level(x * 0.8, z * 0.8, 1.05, 1.05, 0.03, TURF, 2)
            m.hedge(x * 0.8, z * 1.36, 1.05, 0.1, 0.12)
            m.hedge(x * 1.36, z * 0.8, 0.1, 1.05, 0.12)
            c = [(x * 0.8 - 0.3, z * 0.8 - 0.3), (x * 0.8 + 0.3, z * 0.8 - 0.3), (x * 0.8 + 0.3, z * 0.8 + 0.3), (x * 0.8 - 0.3, z * 0.8 + 0.3)]
            bed(m, c, FLOWERS[(x + 1) // 2 + z + 1 - (z + 1) // 2])
            if ms.FAR:
                continue
            # Clipped cones and balls at the corners, stripes mown in the lawn.
            for u, v, ball in ((1.36, 1.36, False), (1.36, 0.26, True), (0.26, 1.36, True)):
                m.box(x * u, 0.012, z * v, 0.13, 0.08, 0.13, STONE, top=BED)
                if ball:
                    dt.bush(m, x * u, z * v, 0.075, 0.09)
                else:
                    m.prism(x * u, 0.09, z * v, 0.085, 0.3, 8, LEAF_C, LEAF, top=0.0, jit=0.1)
            for v in (-0.45, 0.39):
                m.level(x * 0.8, z * 0.8 + v, 1.04, 0.13, 0.034, TURF_L, 1)
            m.at(x * 0.36, 0.0, z * 0.36, 45 if x * z < 0 else -45)
            bench(m, 0, 0)
            m.at()
    n = sides(24, 8)
    m.prism(0, 0, 0, 0.34, 0.09, n, STONE_L)
    m.prism(0, 0.09, 0, 0.29, 0.006, n, WATER)
    m.prism(0, 0.09, 0, 0.06, 0.16, sides(8, 5), STONE, top=0.7)
    m.prism(0, 0.25, 0, 0.05, 0.05, sides(14, 6), STONE_L, top=2.6, lid_col=WATER)
    if not ms.FAR:
        m.prism(0, 0.3, 0, 0.018, 0.12, 6, WHITE, top=0.2)
        for k in range(8):
            a = math.tau * k / 8
            m.beam((0.12 * math.cos(a), 0.29, 0.12 * math.sin(a)), (0.19 * math.cos(a), 0.1, 0.19 * math.sin(a)), 0.01, WHITE)


def plaza_p(m):
    """Ring of beds, trees in tubs and lamps for the great square; its middle
    and four ways to it stay open."""
    n = sides(48, 20)
    m.casts = False
    for r, col, y in ((4.3, STONE_L, 0.008), (4.18, rgb("8f8577"), 0.012), (2.3, STONE_L, 0.016), (2.18, rgb("b09a80"), 0.02), (1.35, STONE_L, 0.024)):
        m.face([(r * math.cos(-math.tau * k / n), y, r * math.sin(-math.tau * k / n)) for k in range(n)], col, jit=0.0)
    # Rays of pale stone, as on a compass card.
    for k in range(16):
        a, w = math.tau * k / 16, 0.05 if k % 2 else 0.09
        r = 2.1 if k % 2 else 4.1
        m.face([(1.35 * math.cos(a - w), 0.028, 1.35 * math.sin(a - w)), (r * math.cos(a), 0.028, r * math.sin(a)), (1.35 * math.cos(a + w), 0.028, 1.35 * math.sin(a + w))][::-1], STONE_L, jit=0.0)
    m.casts = True
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        bed(m, ring(3.1, 3.65, a - 0.24, a + 0.24, 6), FLOWERS[k % 4])
        x, z = 2.75 * math.cos(a), 2.75 * math.sin(a)
        m.pipe((x, 0, z), (x, 0.66, z), 0.03, DARK)
        for s in (-0.1, 0.1):
            m.prism(x + s, 0.62, z, 0.045, 0.1, 6, rgb("e8d9a0"), top=1.2)
    for k in range(16):
        a = math.tau * (k + 0.5) / 16
        x, z = 4.0 * math.cos(a), 4.0 * math.sin(a)
        m.box(x, 0, z, 0.2, 0.13, 0.2, STONE_D)
        m.tree(x, z, 0.16, 0.42)


def stars_p(m):
    """Star chart laid in the ground: circles, twelve hours and a gnomon."""
    n = sides(40, 16)
    m.casts = False
    for r, col, y in ((1.45, rgb("37506b"), 0.01), (1.3, STONE_L, 0.014), (1.24, rgb("37506b"), 0.018), (0.7, GOLD, 0.022), (0.66, rgb("2c4058"), 0.026)):
        m.face([(r * math.cos(-math.tau * k / n), y, r * math.sin(-math.tau * k / n)) for k in range(n)], col, jit=0.0)
    for k in range(12):
        a = math.tau * k / 12
        m.box(1.0 * math.cos(a), 0.018, 1.0 * math.sin(a), 0.07, 0.012, 0.07, GOLD if k % 3 == 0 else WHITE)
    for k in range(8):
        a, r = math.tau * k / 8, 0.6 if k % 2 == 0 else 0.35
        m.face([(0.12 * math.cos(a - 0.6), 0.032, 0.12 * math.sin(a - 0.6)), (r * math.cos(a), 0.032, r * math.sin(a)), (0.12 * math.cos(a + 0.6), 0.032, 0.12 * math.sin(a + 0.6))][::-1], WHITE, jit=0.0)
    m.pipe((0, 0, 0.1), (0, 0.62, -0.32), 0.035, GOLD)


# --- Station and works ----------------------------------------------------------

def trainshed_c(m):
    """Glass vault over two platforms."""
    r, n = 1.32, sides(14, 6)
    m.stands_on(0, 0, 2.8, 2.9)
    m.level(0, 0, 2.8, 2.9, 0.01, GRAVEL)
    for x in (-0.95, 0.0, 0.95):
        m.box(x, 0, 0, 0.42, 0.1, 2.9, PAVING)
        if not ms.FAR:
            for s in (-1, 1):
                m.box(x + s * 0.19, 0.1, 0, 0.02, 0.004, 2.88, YELLOW)
    for x in (-0.47, 0.47):
        track(m, x, -1.45, 1.45)
    p = [(r * math.cos(math.pi * k / n), 0.45 + 0.9 * math.sin(math.pi * k / n)) for k in range(n + 1)]
    bays = sides(6, 1)
    for k in range(n):
        (a, b), (c, d) = p[k], p[k + 1]
        glass = 2 <= k < n - 2
        for i in range(bays):
            z0, z1 = -1.4 + 2.8 * i / bays, -1.4 + 2.8 * (i + 1) / bays
            col = blend(GLASS_L, SKYLIT, m.rng.uniform(0.0, 0.6)) if glass else SHEET
            if glass and not ms.FAR and m.rng.random() < 0.07:
                col = DARK  # a pane gone
            m.face([(a, b, z1), (a, b, z0), (c, d, z0), (c, d, z1)], col, jit=0.03)
        m.face([(c, d - 0.02, 1.4), (c, d - 0.02, -1.4), (a, b - 0.02, -1.4), (a, b - 0.02, 1.4)], SHEET_D, jit=0.02)
        for i in range(sides(7, 3)):
            z = -1.4 + 2.8 * i / (sides(7, 3) - 1)
            m.pipe((a, b + 0.01, z), (c, d + 0.01, z), 0.04, STEEL)
        if not ms.FAR and 0 < k:
            m.box(a, b, 0, 0.018, 0.022, 2.8, STEEL)
    for x in (-r, r):
        for z in (-1.4, -0.7, 0.0, 0.7, 1.4):
            m.box(x, 0, z, 0.08, 0.47, 0.08, STEEL)
    if ms.FAR:
        return
    # Raised vent along the top, glazed end walls, clock, seats, lamps.
    m.box(0, 1.35, 0, 0.3, 0.09, 2.7, SHEET_D)
    m.pitched(0, 1.44, 0, 0.32, 2.72, 0.08, SHEET, along="z", over=0.02, courses=1, col=SHEET, part=ms.PLAIN)
    for z, o in ((1.41, 1), (-1.41, -1)):
        for k in range(3, n - 2):
            x = p[k][0]
            m.beam((x, 0.98, z), (x, p[k][1], z), 0.018, STEEL)
        m.beam((p[2][0], 0.98, z), (p[n - 2][0], 0.98, z), 0.035, STEEL)
    ml.clock(m, 0, 1.12, 1.41, 0.12, 0)
    for x in (-0.95, 0.0, 0.95):
        for z in (1.2, 0.5):
            m.box(x, 0.1, z, 0.12, 0.05, 0.3, WOOD_L)
    dt.crates(m, (0.95, 1.35), (-0.95, 1.36), y=0.1)
    for x in (-0.47, 0.47):
        m.box(x, 0.03, -1.38, 0.32, 0.12, 0.05, RED)


def track(m, x, z0, z1):
    if not ms.FAR:
        k = z0 + 0.06
        while k < z1:
            m.box(x, 0.012, k, 0.3, 0.02, 0.055, WOOD_D)
            k += 0.145
    for s in (-0.1, 0.1):
        m.box(x + s, 0.03, (z0 + z1) / 2, 0.022, 0.025, z1 - z0, RUST)


def rails_p(m):
    """Four cells of double track on ballast, running along x."""
    if ms.FAR:
        m.level(0, 0, 4.0, 1.3, 0.012, GRAVEL, 2)
    else:
        # Ballast heaped a little, its edge uneven.
        n = 16
        for s in (-1, 1):
            e = [0.62 + m.rng.uniform(-0.04, 0.05) for _ in range(n)] + [0.62]
            e[0] = 0.62
            for k in range(n):
                a, b = -2 + 4 * k / n, -2 + 4 * (k + 1) / n
                q = [(a, 0.002, s * e[k]), (b, 0.002, s * e[k + 1]), (b, 0.014, s * 0.53), (a, 0.014, s * 0.53)]
                m.face(q if s > 0 else q[::-1], GRAVEL, jit=0.06)
        for k in range(n):
            a, b = -2 + 4 * k / n, -2 + 4 * (k + 1) / n
            for c, d in ((-0.53, 0.0), (0.0, 0.53)):
                m.face([(a, 0.014, d), (b, 0.014, d), (b, 0.014, c), (a, 0.014, c)], blend(GRAVEL, ms.EARTH, m.rng.uniform(0.0, 0.3)), jit=0.05)
        for k in range(27):
            for z in (-0.32, 0.32):
                m.box(-1.93 + k * 0.1485, 0.012, z, 0.055, 0.02, 0.32 + m.rng.uniform(-0.015, 0.015), WOOD_D, jit=0.16)
        for _ in range(26):
            s = m.rng.uniform(0.015, 0.03)
            m.box(m.rng.uniform(-1.9, 1.9), 0.01, m.rng.choice((-0.56, 0.0, 0.56)) + m.rng.uniform(-0.05, 0.05), s * 1.4, s, s, STONE, jit=0.15)
    for z in (-0.32, 0.32):
        for s in (-0.1, 0.1):
            m.box(0, 0.03, z + s, 4.0, 0.025, 0.022, RUST, top=SHEET)


def wagon_n(m):
    """Goods wagon left on the siding."""
    c, d = rgb("7d4a35"), rgb("6a3d2b")
    m.stands_on(0, 0, 1.8, 0.5)
    for x in (-0.62, -0.42, 0.42, 0.62):
        for z in (-0.13, 0.13):
            if ms.FAR:
                m.box(x, 0.03, z, 0.13, 0.13, 0.03, DARK)
            else:
                wheel(m, x, 0.095, z, 0.065)
    m.box(0, 0.14, 0, 1.7, 0.06, 0.4, STEEL)
    m.block(0, 0, 1.62, 0.42, 0.44, c, y=0.2)
    m.pitched(0, 0.64, 0, 1.62, 0.42, 0.09, c, over=0.02, courses=1)
    for z, s in ((0.21, 0), (-0.21, 2)):
        m.pane(0, 0.22, z, 0.4, 0.38, s, d, STEEL)
    if ms.FAR:
        return
    # Planks, iron ribs, number plate, buffers, footboards, roof walk.
    for s in (0, 2):
        at = ml.on_wall(0, 0.21 if s == 0 else -0.21, s)
        for k in range(1, 7):
            v = 0.2 + k * 0.063
            for u0, u1 in ((-0.8, -0.24), (0.24, 0.8)):
                m.face([at(u, v + q, 0.004) for u, q in ((u0, 0), (u1, 0), (u1, 0.01), (u0, 0.01))], d, jit=0.0)
        for u in (-0.8, -0.52, -0.24, 0.24, 0.52, 0.8):
            m.box(u, 0.2, 0.217 if s == 0 else -0.217, 0.025, 0.44, 0.02, STEEL)
        m.pane(-0.38, 0.42, 0.225 if s == 0 else -0.225, 0.2, 0.09, s, WHITE, None)
        m.pane(0.38, 0.5, 0.225 if s == 0 else -0.225, 0.14, 0.09, s, DARK, None)
        m.beam(at(-0.18, 0.24, 0.024), at(0.18, 0.58, 0.024), 0.02, STEEL)
        m.beam(at(-0.45, 0.62, 0.03), at(0.24, 0.62, 0.03), 0.016, DARK)
    m.box(0, 0.735, 0, 1.6, 0.015, 0.07, WOOD_L)
    for x in (-0.55, 0.55):
        m.box(x, 0.7, 0, 0.12, 0.05, 0.12, SHEET_D)
    for s in (-1, 1):
        for z in (-0.12, 0.12):
            m.box(s * 0.87, 0.15, z, 0.06, 0.04, 0.04, DARK)
        m.box(s * 0.9, 0.15, -0.12, 0.015, 0.06, 0.06, STEEL)
        m.box(s * 0.9, 0.15, 0.12, 0.015, 0.06, 0.06, STEEL)
    m.box(0, 0.06, 0.2, 0.36, 0.015, 0.07, WOOD_D, bottom=True)


def signalbox_a(m):
    """Signal box on a brick base, two signals beside it."""
    m.yard(0, 0, 1.8, 1.8, GRAVEL)
    m.block(-0.1, -0.1, 0.95, 0.75, 0.6, BRICK)
    m.block(-0.1, -0.1, 1.15, 0.95, 0.38, CREAM, y=0.6)
    m.bands(-0.1, -0.1, 1.15, 0.95, 1, y=0.68, h=0.24)
    m.hip(-0.1, 0.98, -0.1, 1.15, 0.95, 0.3, over=0.12, courses=7)
    m.beam((0.6, 0.0, 0.55), (0.6, 0.6, 0.1), 0.09, WOOD_D)
    for x, c in ((0.75, RED), (-0.8, WHITE)):
        m.pipe((x, 0, 0.75), (x, 1.15, 0.75), 0.04, WHITE)
        m.box(x + (0.13 if x < 0 else -0.16), 1.0, 0.77, 0.32, 0.09, 0.02, c)
        m.prism(x, 1.15, 0.75, 0.04, 0.1, 6, DARK, top=0.1)
    if ms.FAR:
        return
    m.fine = (0, 1, 2, 3)
    dt.bricks(m, -0.1, -0.1, 0.95, 0.75, 0.6, BRICK, thick=14)
    dt.quoins(m, -0.1, -0.1, 0.95, 0.75, 0.56, s=0.08)
    dt.ledge(m, -0.1, -0.1, 1.15, 0.95, 0.58, WOOD_D, 0.02, 0.04)
    for x in (-0.36, 0.16):
        ml.arch(m, x, 0.14, 0.275, 0.17, 0.26, 0, GLASS_L, STONE_L)
    # Planked wall under the windows, landing and steps, name board.
    at = ml.on_wall(-0.1, 0.375, 0)
    for k in range(13):
        u = -0.55 + k * 0.092
        m.face([at(u + q, v, 0.006) for q, v in ((0, 0.62), (0.008, 0.62), (0.008, 0.68), (0, 0.68))], WOOD_D, jit=0.0)
    m.pane(-0.1, 0.61, 0.385, 0.42, 0.06, 0, DARK, WHITE)
    for k in range(8):
        m.box(0.6, 0.02 + k * 0.073, 0.53 - k * 0.055, 0.17, 0.015, 0.07, WOOD_L, bottom=True)
    dt.rail(m, (0.69, 0.1), (0.69, -0.45), 0.62, 0.14, WHITE)
    m.box(0.6, 0.6, -0.2, 0.2, 0.025, 0.6, WOOD_L, bottom=True)
    dt.pots(m, -0.45, 1.05, -0.25, 0.1, 0.1, 0.36, n=1)
    for x in (0.75, -0.8):
        dt.ladder(m, x, 0.75, 0.05, 1.05, 2, 0.07, WHITE)
        m.box(x, 0.98, 0.75, 0.05, 0.13, 0.05, DARK)
        m.pane(x, 1.06, 0.775, 0.035, 0.035, 0, RED if x > 0 else ms.LEAF_B, None)
    m.box(-0.62, 0, 0.5, 0.2, 0.17, 0.12, SHEET_D, top=SHEET)
    dt.barrels(m, (0.35, 0.4), (0.45, 0.45), y=0.016)
    for k in range(5):
        m.beam((-0.3 + k * 0.05, 0.03, 0.28), (-0.5 + k * 0.05, 0.03, 0.88), 0.01, STEEL)


def goods_b(m):
    """Goods shed with a loading dock."""
    m.fine = (0, 1, 2, 3)
    m.block(0, -0.2, 2.7, 1.1, 0.75, BRICK)
    m.pitched(0, 0.75, -0.2, 2.7, 1.1, 0.35, BRICK, over=0.12, courses=9)
    m.box(0, 0, 0.55, 2.7, 0.14, 0.42, CONCRETE)
    for k in range(4):
        m.shutter(-1.0 + k * 0.67, 0.35, 0.4, 0.45, col=rgb("5b6f52"), y=0.15)
    m.windows(0, -0.2, 2.7, 1.1, 1, y=0.42, h=0.17, sides=(1, 2, 3), wall=BRICK)
    if ms.FAR:
        return
    dt.bricks(m, 0, -0.2, 2.7, 1.1, 0.75, BRICK, y=0.16)
    dt.pilasters(m, 0, -0.2, 2.7, 1.1, 0.72, BRICK_D, 4)
    dt.pilasters(m, 0, -0.2, 2.7, 1.1, 0.72, BRICK_D, 5, 2)
    dt.drain(m, 0, -0.2, 2.7, 1.1, 0.75, sides=(2,))
    # Glass canopy over the dock, vents on the ridge, skylights, buffers.
    m.face([(-1.35, 0.58, 0.8), (1.35, 0.58, 0.8), (1.35, 0.68, 0.36), (-1.35, 0.68, 0.36)], SHEET, jit=0.02)
    m.box(0, 0.56, 0.8, 2.7, 0.035, 0.02, STEEL, bottom=True)
    for k in range(9):
        x = -1.33 + k * 0.3325
        m.beam((x, 0.59, 0.8), (x, 0.69, 0.36), 0.02, SHEET_D)
    for k in range(5):
        x = -1.33 + k * 0.665
        m.beam((x, 0.36, 0.37), (x, 0.58, 0.74), 0.025, STEEL)
    for x in (-0.8, 0.0, 0.8):
        m.box(x, 1.07, -0.2, 0.36, 0.09, 0.16, SHEET_D)
        m.pitched(x, 1.16, -0.2, 0.4, 0.2, 0.06, SHEET, courses=1, col=SHEET, part=ms.PLAIN)
    for x in (-1.05, -0.4, 0.4, 1.05):
        dt.skylight(m, x, 0.75, -0.2, 1.1, 0.35, 0.45, 0.22, 0.3)
        dt.skylight(m, x, 0.75, -0.2, 1.1, 0.35, 0.45, 0.22, 0.3, s=-1)
    dt.crates(m, (-0.68, 0.62), (-0.52, 0.68), (0.33, 0.66), (0.35, 0.52), (1.0, 0.66), (-1.25, 0.64), y=0.14)
    dt.sacks(m, 0.66, 0.68, 0.14)
    dt.barrels(m, (-0.1, 0.64), (0.0, 0.68), (1.22, 0.6), y=0.14)
    for k in range(6):
        m.box(-1.3 + k * 0.52, 0.04, 0.775, 0.06, 0.08, 0.03, DARK)
    m.box(-0.33, 0.14, 0.55, 0.2, 0.05, 0.13, RED)
    m.beam((-0.43, 0.18, 0.55), (-0.5, 0.36, 0.55), 0.014, DARK)


def gantry_b(m):
    """Travelling crane over stacks of steel."""
    m.stands_on(0, 0, 2.8, 1.8)
    m.level(0, 0, 2.85, 1.85, 0.01, CONCRETE_D)
    for z in (-0.78, 0.78):
        m.box(0, 0.01, z, 2.8, 0.03, 0.06, STEEL)
        for x in (0.05, 0.75):
            m.pipe((x, 0.08, z), (0.4 + (x - 0.4) * 0.35, 1.1, z), 0.07, YELLOW)
    for x in (0.3, 0.5):
        m.box(x, 1.1, 0, 0.05, 0.13, 1.8, YELLOW, bottom=True)
    m.box(0.4, 1.23, -0.2, 0.3, 0.14, 0.28, RED)
    m.pipe((0.4, 1.1, -0.2), (0.4, 0.42, -0.2), 0.015, DARK)
    for x, z, k in ((-0.95, -0.35, 3), (-0.95, 0.3, 2), (0.4, -0.2, 1), (1.1, 0.35, 3)):
        for f in range(k):
            for s in range(4):
                if ms.FAR:
                    m.box(x, 0.02 + f * 0.1, z - 0.18 + s * 0.12, 0.75, 0.08, 0.08, RUST if (f + s) % 3 else STEEL)
                else:
                    girder(m, x + m.rng.uniform(-0.04, 0.04), 0.03 + f * 0.1, z - 0.18 + s * 0.12, 0.75, RUST if (f + s) % 3 else STEEL)
    if ms.FAR:
        return
    for z in (-0.78, 0.78):
        m.box(0.4, 0.04, z, 0.95, 0.09, 0.09, YELLOW)
        for x in (0.0, 0.8):
            wheel(m, x, 0.075, z + 0.055, 0.045)
        for x, u in ((0.1, 0.6), (0.7, 0.2)):
            m.beam((x, 0.3, z), (u, 0.62, z), 0.025, YELLOW)
        m.beam((0.14, 0.42, z), (0.66, 0.42, z), 0.03, YELLOW)
    # Bracing between the girders, cabin, hook block and slings, stripes.
    for k in range(10):
        z = -0.82 + k * 0.17
        m.beam((0.3, 1.21, z), (0.5, 1.21, z + 0.15), 0.014, YELLOW)
    m.box(0.63, 0.86, 0.48, 0.24, 0.24, 0.24, YELLOW, bottom=True)
    m.pane(0.63, 0.93, 0.6, 0.18, 0.13, 0, GLASS_L)
    m.pane(0.75, 0.93, 0.48, 0.18, 0.13, 1, GLASS_L)
    m.prism(0.4, 1.37, -0.2, 0.05, 0.06, 8, STEEL)
    dt.rail(m, (0.58, -0.88), (0.58, 0.88), 1.23, 0.1, YELLOW)
    m.box(0.4, 0.36, -0.2, 0.09, 0.09, 0.05, YELLOW, bottom=True)
    for s in (-1, 1):
        m.beam((0.4, 0.38, -0.2), (0.4 + s * 0.28, 0.12, -0.2), 0.012, DARK)
    for k in range(4):
        m.box(-1.3 + 0.12 * k, 0.012, 0.65, 0.05, 0.004, 0.12, YELLOW)
    # Coils of wire and a tool hut.
    for x, z in ((0.95, -0.4), (1.17, -0.4), (1.06, -0.18)):
        m.prism(x, 0.01, z, 0.1, 0.09, 12, SHEET_D, lid_col=SHEET)
        m.prism(x, 0.1, z, 0.045, 0.003, 10, DARK)
    m.block(-0.25, 0.62, 0.3, 0.26, 0.28, SHEET)
    m.pitched(-0.25, 0.28, 0.62, 0.3, 0.26, 0.08, SHEET, over=0.03, courses=2)
    m.pane(-0.25, 0.03, 0.75, 0.1, 0.2, 0, rgb("4a6f8c"), STEEL)


def coal_b(m):
    """Coal bunkers and the belt to the boiler house."""
    m.stands_on(0, 0, 2.8, 1.8)
    m.level(0, 0, 2.8, 1.8, 0.01, TAR)
    for k in range(4):
        m.box(-1.35 + k * 0.7, 0, -0.2, 0.07, 0.4, 1.3, CONCRETE)
    m.box(-0.3, 0, -0.85, 2.17, 0.4, 0.07, CONCRETE)
    for k in range(3):
        if ms.FAR:
            m.prism(-1.0 + k * 0.7, 0, -0.25, 0.42, 0.42 + 0.05 * k, 9, COAL, top=0.2)
        else:
            m.blob(-1.0 + k * 0.7, 0, -0.38, 0.32, 0.36 + 0.05 * k, 0.5, [rgb("3b3a39"), COAL, COAL], sub=2, rough=0.16, flat=0.0, jit=0.25)
            for _ in range(12):
                s = m.rng.uniform(0.02, 0.045)
                m.box(-1.0 + k * 0.7 + m.rng.uniform(-0.28, 0.28), 0.01, m.rng.uniform(0.12, 0.42), s, s, s, COAL, jit=0.3)
    m.pipe((-1.0, 0.2, 0.62), (1.1, 1.2, 0.62), 0.13, SHEET_D)
    for x, h in ((-0.2, 0.55), (0.6, 0.95)):
        m.box(x, 0, 0.62, 0.07, h, 0.07, STEEL)
    m.block(1.1, 0.55, 0.5, 0.6, 1.25, SHEET)
    m.flat(1.1, 1.25, 0.55, 0.5, 0.6)
    if ms.FAR:
        return
    m.fine = (0, 1, 2, 3)
    # Belt with rollers and a walk beside it, braces, hopper at its foot.
    for k in range(13):
        t = k / 12
        m.box(-1.0 + 2.1 * t, 0.27 + 1.0 * t, 0.62, 0.03, 0.012, 0.15, YELLOW if k % 3 == 0 else STEEL)
        if k < 12:
            m.beam((-0.92 + 2.1 * t, 0.2 + 1.0 * t, 0.72), (-0.92 + 2.1 * t, 0.36 + 1.0 * t, 0.72), 0.012, YELLOW)
    m.beam((-0.92, 0.36, 0.72), (0.84, 1.2, 0.72), 0.014, YELLOW)
    for x, h in ((-0.2, 0.5), (0.6, 0.9)):
        m.box(x + 0.2, 0, 0.62, 0.05, h * 0.96, 0.05, STEEL)
        m.beam((x, 0.05, 0.62), (x + 0.2, h * 0.8, 0.62), 0.025, STEEL)
        m.beam((x + 0.2, 0.05, 0.62), (x, h * 0.8, 0.62), 0.025, STEEL)
    m.prism(-1.05, 0.01, 0.62, 0.1, 0.24, 8, RUST, top=2.0, lid_col=COAL)
    for y in (0.35, 0.7, 1.0):
        m.pane(1.1, y, 0.85, 0.24, 0.14, 0, GLASS_L)
        m.pane(1.35, y, 0.55, 0.3, 0.14, 1, GLASS_L)
    m.shutter(1.1, 0.85, 0.3, 0.26, col=rgb("4a6f8c"))
    for k in range(6):
        u = 0.87 + k * 0.092
        m.box(u, 0.07, 0.853, 0.012, 1.15, 0.008, SHEET_D)
    dt.ladder(m, 0.85, 0.42, 0.05, 1.3, 3)
    dt.rail(m, (0.87, 0.83), (1.33, 0.83), 1.32, 0.1, YELLOW)
    m.box(1.1, 1.26, 0.45, 0.16, 0.12, 0.16, SHEET_D)
    m.prism(1.25, 1.26, 0.65, 0.03, 0.3, 8, STEEL)
    for k in range(4):
        m.box(-1.35 + k * 0.7, 0.4, -0.2, 0.1, 0.03, 1.32, CONCRETE_D)
        m.pane(-1.35 + k * 0.7, 0.24, 0.452, 0.06, 0.1, 0, YELLOW, None)


def cooling_c(m):
    """Cooling tower on splayed legs, a basin under it."""
    n = sides(36, 10)
    m.stands_on(0, 0, 2.7, 2.7)
    m.level(0, 0, 2.85, 2.85, 0.01, CONCRETE)
    m.prism(0, 0, 0, 1.38, 0.07, n, CONCRETE_D, lid_col=blend(WATER, DARK, 0.45))
    foot, top = 0.26, 2.15

    def girth(y):
        """Half its width at that height: narrow at two thirds."""
        k = (y - foot) / (top - foot)
        return 0.86 * math.sqrt(1 + ((k - 0.76) / 0.76) ** 2 * 1.2)

    rings = sides(9, 4)
    ys = [foot + (top - foot) * k / rings for k in range(rings + 1)]
    for i, (y, w) in enumerate(zip(ys, ys[1:])):
        a, b = girth(y), girth(w)
        m.prism(0, y, 0, a, w - y, n, blend(CONCRETE, STONE_L, 0.3 * (i % 2)), WALL, top=b / a, lid=False, jit=0.025)
    r = girth(top)
    m.prism(0, top - 0.06, 0, r * 0.985, 0.01, n, DARK)
    m.prism(0, top, 0, r * 1.02, 0.05, n, RED, lid=False)
    m.casts = False
    legs = n // 2
    for k in range(legs):
        a, b = math.tau * k / legs, math.tau * (k + 0.5) / legs
        c = math.tau * (k + 1) / legs
        q = girth(foot) * 0.985
        for t in (a, c):
            m.pipe((1.32 * math.cos(t), 0.05, 1.32 * math.sin(t)), (q * math.cos(b), foot + 0.02, q * math.sin(b)), 0.04, CONCRETE)
    if ms.FAR:
        return
    # Bands under the rim, thin wind ribs, a ladder, pipes.
    for k in range(18):
        t, e = math.tau * k / 18, 0.007
        for y, w in zip(ys, ys[1:]):
            q, r = girth(y) * 1.006, girth(w) * 1.006
            m.face([(q * math.cos(t + e), y, q * math.sin(t + e)), (q * math.cos(t - e), y, q * math.sin(t - e)),
                    (r * math.cos(t - e), w, r * math.sin(t - e)), (r * math.cos(t + e), w, r * math.sin(t + e))], CONCRETE_D, jit=0.0)
    for y in (top - 0.22, top - 0.42):
        q = girth(y)
        m.prism(0, y, 0, q * 1.012, 0.08, n, RED if y > 1.8 else WHITE, lid=False, top=girth(y + 0.08) / q)
    t = math.radians(62)
    for s in (-0.035, 0.035):
        p = [(girth(y) * 1.02 * math.cos(t + s), y, girth(y) * 1.02 * math.sin(t + s)) for y in ys]
        for a, b in zip(p, p[1:]):
            m.beam(a, b, 0.014, STEEL)
    for k in range(24):
        y = foot + 0.04 + k * 0.078
        q = girth(y) * 1.025
        m.beam((q * math.cos(t - 0.035), y, q * math.sin(t - 0.035)), (q * math.cos(t + 0.035), y, q * math.sin(t + 0.035)), 0.01, STEEL)
    tube((-1.38, 0.12, 1.3), (1.38, 0.12, 1.3), 0.055, m, 8, SHEET)
    for x in (-1.1, -0.4, 0.4, 1.1):
        m.box(x, 0.01, 1.3, 0.05, 0.08, 0.13, CONCRETE_D)
        tube((x - 0.015, 0.12, 1.3), (x + 0.015, 0.12, 1.3), 0.075, m, 8, STEEL)
    m.box(1.2, 0.01, 1.05, 0.26, 0.24, 0.22, SHEET, top=SHEET_D)
    m.pane(1.2, 0.03, 1.16, 0.09, 0.17, 0, rgb("4a6f8c"), STEEL)
    m.box(-1.22, 0.01, 1.05, 0.2, 0.14, 0.16, OLIVE)


# --- Observatory ------------------------------------------------------------------

def smalldome_a(m):
    """Second telescope in a dome of its own."""
    m.stands_on(0, 0, 1.6, 1.6)
    n = sides(24, 8)
    c = rgb("cfcbbd")
    m.prism(0, 0, 0, 0.86, 0.05, n, STONE)
    m.prism(0, 0.05, 0, 0.8, 0.05, n, PAVING)
    m.prism(0, 0.1, 0, 0.6, 0.6, n, c, WALL)
    m.prism(0, 0.68, 0, 0.64, 0.05, n, STONE_L)
    ml.dome(m, 0, 0.72, 0, 0.58, 0.52, COPPER, n=24, rings=7, ribs=ml.COPPER_D)
    tube((0, 0.95, 0.2), (0, 1.35, 0.68), 0.065, m, sides(10, 5), WHITE)
    ml.arch(m, 0, 0.1, 0.595, 0.2, 0.36, 0, WOOD_D)
    if ms.FAR:
        return
    # Open slit in the dome, telescope with its finder, pilasters, windows.
    at = [(0.59 * math.cos(math.pi / 2 * k / 8), 0.72 + 0.53 * math.sin(math.pi / 2 * k / 8)) for k in range(1, 9)]
    for (r, y), (q, w) in zip(at, at[1:]):
        m.face([(-0.12, y + 0.012, r), (0.12, y + 0.012, r), (0.12, w + 0.012, q), (-0.12, w + 0.012, q)], DARK, jit=0.0)
        for s in (-1, 1):
            m.beam((s * 0.135, y + 0.01, r), (s * 0.135, w + 0.01, q), 0.035, SHEET)
    tube((0, 1.33, 0.655), (0, 1.37, 0.7), 0.08, m, 10, GOLD)
    tube((0.09, 1.02, 0.22), (0.09, 1.27, 0.52), 0.02, m, 6, DARK)
    for k in range(12):
        t = math.tau * (k + 0.5) / 12
        x, z = 0.605 * math.cos(t), 0.605 * math.sin(t)
        m.prism(x, 0.1, z, 0.035, 0.57, 6, STONE_L)
        if k in (2, 3):
            continue
        t += math.tau / 24
        if abs(math.cos(t)) > 0.2 or math.sin(t) < 0:
            m.prism(0.592 * math.cos(t), 0.3, 0.592 * math.sin(t), 0.05, 0.22, 6, GLASS_L)
    for k in range(3):
        m.box(0, 0, 0.86 - k * 0.035, 0.36 - k * 0.04, 0.035 * (k + 1), 0.08, STONE_L)
    dt.lamp(m, -0.17, 0.42, 0.57)
    dt.lamp(m, 0.17, 0.42, 0.57)
    for a in (0.5, 1.0, 2.15, 2.65, 3.6, 4.4, 5.2, 5.9):
        dt.bush(m, 0.73 * math.cos(a), 0.73 * math.sin(a), 0.06, 0.1)


def dish_a(m):
    """Listening dish on its mount."""
    m.stands_on(0, 0, 1.5, 1.5)
    m.yard(0, 0, 1.7, 1.7, CONCRETE)
    m.prism(0, 0, 0, 0.42, 0.1, sides(16, 8), CONCRETE_D)
    m.prism(0, 0.1, 0, 0.27, 0.34, sides(12, 6), WHITE, WALL, top=0.85)
    m.prism(0, 0.44, 0, 0.26, 0.06, sides(16, 8), STEEL)
    n, rings = sides(28, 8), sides(6, 2)
    # A shallow bowl looking up to the south.
    at = [(0.78 * k / rings, 0.24 * (k / rings) ** 2) for k in range(rings + 1)]
    t = math.radians(50)

    def put(r, d, a):
        x, u = r * math.cos(a), r * math.sin(a)
        return (x, 0.95 + u * math.cos(t) + d * math.sin(t), -u * math.sin(t) + d * math.cos(t))

    for i, ((r, d), (q, e)) in enumerate(zip(at, at[1:])):
        for k in range(n):
            a, b = math.tau * k / n, math.tau * (k + 1) / n
            f = [put(r, d, a), put(q, e, a), put(q, e, b), put(r, d, b)]
            if r == 0:
                f = [f[0], f[1], f[2]]
            m.face(f, blend(WHITE, SHEET, 0.12 * ((k // 2 + i) % 2) + (0.3 if i == rings - 1 and not ms.FAR else 0.0)), jit=0.02)
            m.face([put(r, d - 0.012, a), put(r, d - 0.012, b), put(q, e - 0.012, b), put(q, e - 0.012, a)] if r else [put(0, -0.012, 0), put(q, e - 0.012, b), put(q, e - 0.012, a)], SHEET, jit=0.02)
    m.box(*put(0, 0.5, 0), 0.08, 0.08, 0.08, RED)
    if ms.FAR:
        m.pipe((0, 0.4, 0), (0, 0.85, 0), 0.16, STEEL)
        m.pipe(put(0, 0, 0), put(0, 0.5, 0), 0.03, STEEL)
        return
    # Yoke, ribs behind the bowl, three legs of the feed, counterweight.
    for s in (-1, 1):
        m.beam((s * 0.2, 0.5, 0), (s * 0.17, 0.9, -0.05), 0.07, YELLOW)
        m.beam((s * 0.2, 0.5, -0.2), (s * 0.17, 0.88, -0.07), 0.035, YELLOW)
        m.beam((s * 0.16, 0.9, -0.06), (s * 0.12, 0.72, -0.42), 0.04, STEEL)
    m.box(0, 0.64, -0.46, 0.34, 0.14, 0.14, CONCRETE_D, bottom=True)
    for k in range(12):
        a = math.tau * k / 12
        m.beam(put(0.1, -0.14, a), put(0.72, 0.18, a), 0.018, STEEL)
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 2
        m.beam(put(0.6, 0.15, a), put(0.03, 0.52, a), 0.016, STEEL)
    p = [put(0.79, 0.245, math.tau * k / n) for k in range(n)]
    for a, b in zip(p, p[1:] + p[:1]):
        m.beam(a, b, 0.018, SHEET_D)
    dt.ladder(m, 0.0, 0.26, 0.1, 0.5)
    dt.rail(m, (-0.34, 0.3), (-0.34, -0.3), 0.1, 0.12, YELLOW)
    dt.rail(m, (0.34, 0.3), (0.34, -0.3), 0.1, 0.12, YELLOW)
    m.box(0.62, 0.016, 0.6, 0.26, 0.26, 0.2, WHITE, top=SHEET)
    m.pane(0.62, 0.03, 0.7, 0.1, 0.19, 0, rgb("4a6f8c"), STEEL)
    m.box(-0.62, 0.016, 0.62, 0.2, 0.16, 0.16, OLIVE, top=OLIVE_D)
    m.beam((0.5, 0.04, 0.6), (0.2, 0.06, 0.25), 0.02, DARK)
    m.beam((-0.52, 0.04, 0.6), (-0.2, 0.06, 0.25), 0.02, DARK)


MODELS = (barracks_b, magazine_a, gun_t, lockhouse_a, crane_a, jetty_p, wreck_p, tollhouse_a, nave_b, wing_b, statue_t, flags_p, lamps_p, garden_p, plaza_p, stars_p,
          trainshed_c, rails_p, wagon_n, signalbox_a, goods_b, gantry_b, coal_b, cooling_c, smalldome_a, dish_a)


def picture(obs, path):
    """All models side by side, seen as in the game."""
    sc = bpy.context.scene
    land = bpy.data.meshes.new("g")
    land.from_pydata([(-60, -60, -.02), (60, -60, -.02), (60, 60, -.02), (-60, 60, -.02)], [], [(0, 1, 2, 3)])
    o = bpy.data.objects.new("g", land)
    mat = bpy.data.materials.new("g")
    mat.diffuse_color = (0.25, 0.28, 0.16, 1)
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.25, 0.28, 0.16, 1)
    land.materials.append(mat)
    sc.collection.objects.link(o)
    for ob in obs.values():
        ob.hide_render = True
    for k, make in enumerate(MODELS):
        name = make.__name__
        ob = obs[name]
        ob.hide_render = False
        kx, ky, kz = mb.LAID[name[-1]]
        s = 0.42 if name == "plaza_p" else 1.0
        ob.scale = (kx * s, kz * s, ky * s)
        ob.location = (k % 7 * 4.3 - 12.9, 7.5 - k // 7 * 4.6, 0)
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 3.6
    sun.rotation_euler = (math.radians(42), math.radians(-28), math.radians(15))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 31
    cam.rotation_euler = (math.radians(42), 0, 0)
    cam.location = (0, -40 * math.sin(math.radians(42)) + 0.6, 40 * math.cos(math.radians(42)))
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.65, 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 3600, 1900
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = {}
    for k, make in enumerate(MODELS):
        for far in (False, True):
            m = ml.build(make, 1500 + k, far)
            gx, gz = mb.GROUND[m.size]
            out = max(max(abs(p.x) - gx / 2, abs(p.y) - gz / 2) for p in m.v)
            o = m.make()
            obs[o.name] = o
            if not far:
                print("MODEL %-14s %.1f high, %.2f inside its ground, %5d tris" % (o.name, max(p.z for p in m.v), -out, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    print("wrote", OUT, OUT.stat().st_size // 1024, "KB")
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args:
        picture(obs, args[0])


if __name__ == "__main__":
    main()
