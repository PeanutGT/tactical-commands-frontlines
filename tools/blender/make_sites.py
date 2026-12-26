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
from make_buildings import CREAM, FLOOR, GLASS_L, GRASS, PAVING, RED, ROOFING, SHEET, SHEET_D, STEEL, TAR, WHITE, YELLOW, rgb
from make_scenery import (BRICK, BRICK_D, CONCRETE, CONCRETE_D, DARK, GRAVEL, LEAF, LEAF_A, LEAF_C, METAL, ROOF_D, ROOT, RUST, STONE, STONE_D, STONE_L,
                          WALL, WOOD, WOOD_D, WOOD_L)
from make_landmarks import COPPER, FEDERATION, FORT, FORT_D, GOLD, LEAGUE, LEGION

OUT = ROOT / "art" / "models" / "sites.glb"
mb.GROUND.update({"n": (2, 1), "t": (1, 1)})
mb.LAID.update({"n": (1.0, 1.7, 1.0), "t": (1.0, 1.0, 1.0)})
COAL, BRONZE, BED = rgb("2c2b2a"), rgb("5f8a78"), rgb("6b5138")
FLOWERS = (rgb("b8433f"), rgb("d9b24a"), rgb("8c5a94"), rgb("d8d2c4"))


def sides(ms_n, far_n):
    return far_n if ms.FAR else ms_n


# --- Fort -------------------------------------------------------------------

def barracks_b(m):
    """Vaulted quarters of the garrison, a gallery along the front."""
    m.block(0, -0.12, 2.75, 1.3, 2 * FLOOR, FORT)
    m.pitched(0, 2 * FLOOR, -0.12, 2.75, 1.3, 0.38, FORT, over=0.07, courses=7)
    for k in range(6):
        x = -1.14 + k * 0.456
        ml.arch(m, x, 0.02, 0.53, 0.26, 0.38, 0, DARK, STONE_L)
        m.pane(x, FLOOR + 0.13, 0.53, 0.15, 0.2, 0)
        m.pane(x, FLOOR + 0.13, -0.77, 0.15, 0.2, 2)
    m.box(0, FLOOR, 0.56, 2.8, 0.035, 0.1, STONE_L)
    for x in (-0.9, 0.0, 0.9):
        m.chimney(x, 2 * FLOOR + 0.2, -0.3, 0.38)
    m.box(0, 0, 0.72, 2.7, 0.03, 0.4, PAVING)


def magazine_a(m):
    """Powder store under a mound of earth."""
    m.stands_on(0, 0, 1.8, 1.8)
    m.box(0, 0, -0.12, 1.75, 0.55, 1.45, GRASS, top=LEAF_A, taper=0.62)
    m.block(0, 0.52, 0.9, 0.5, 0.52, FORT_D)
    m.flat(0, 0.52, 0.52, 0.9, 0.5, STONE_D, STONE_L)
    ml.arch(m, 0, 0.02, 0.77, 0.34, 0.4, 0, WOOD_D)
    for s in (-1, 1):
        m.box(s * 0.62, 0, 0.6, 0.36, 0.3, 0.12, FORT)
        m.prism(s * 0.3, 0.5, -0.2, 0.05, 0.22, 6, METAL)


def gun_t(m):
    """Old fortress gun on its turntable."""
    m.stands_on(0, 0, 0.9, 0.9)
    n = sides(18, 8)
    m.prism(0, 0, 0, 0.46, 0.07, n, STONE_L)
    m.prism(0, 0.07, 0, 0.32, 0.05, n, STEEL)
    for s in (-1, 1):
        m.box(s * 0.12, 0.1, -0.05, 0.05, 0.22, 0.42, LEGION)
    m.pipe((0, 0.27, -0.2), (0, 0.4, 0.62), 0.13, METAL)
    m.pipe((0, 0.25, -0.28), (0, 0.31, 0.1), 0.19, METAL)


# --- Lock and river ---------------------------------------------------------

def lockhouse_a(m):
    """The keeper's house, its gauge board and lifebelt."""
    c = CREAM
    m.block(-0.2, -0.15, 1.3, 1.05, 2 * FLOOR, c)
    m.hip(-0.2, 2 * FLOOR, -0.15, 1.3, 1.05, 0.42, courses=6)
    m.windows(-0.2, -0.15, 1.3, 1.05, 2, wall=c, skip=((0, 0, 1),))
    m.entry(-0.2, 0.375, w=0.2)
    m.block(0.7, -0.2, 0.5, 0.8, 0.45, BRICK)
    m.flat(0.7, 0.45, -0.2, 0.5, 0.8)
    m.yard(0, 0.65, 1.8, 0.5)
    m.box(0.55, 0, 0.75, 0.05, 0.75, 0.05, WHITE)
    m.pane(0.55, 0.1, 0.78, 0.1, 0.6, 0, WHITE, DARK)
    m.prism(-0.75, 0.3, 0.42, 0.1, 0.03, 10, RED)
    m.chimney(-0.5, 2 * FLOOR + 0.15, -0.3, 0.36)


def crane_a(m):
    """Slewing quay crane."""
    m.stands_on(0, 0, 1.3, 1.3)
    m.yard(0, 0, 1.6, 1.6, CONCRETE)
    for x in (-0.42, 0.42):
        for z in (-0.42, 0.42):
            m.pipe((x, 0, z), (x * 0.6, 0.8, z * 0.6), 0.07, YELLOW)
    m.box(0, 0.8, 0, 0.7, 0.07, 0.7, STEEL)
    m.block(0, -0.1, 0.5, 0.62, 0.42, YELLOW, y=0.87)
    m.pane(0, 1.0, 0.21, 0.36, 0.2, 0, GLASS_L)
    m.pipe((0, 1.1, 0.2), (0.12, 1.95, 0.95), 0.07, YELLOW)
    m.pipe((0, 1.3, -0.3), (0.12, 1.95, 0.95), 0.025, STEEL)
    m.pipe((0.12, 1.95, 0.95), (0.12, 1.1, 0.95), 0.015, DARK)
    m.box(0.12, 1.02, 0.95, 0.08, 0.1, 0.08, RED)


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
    m.block(-0.25, -0.1, 1.1, 1.0, 2 * FLOOR, STONE_L)
    m.hip(-0.25, 2 * FLOOR, -0.1, 1.1, 1.0, 0.45, col=ROOF_D, courses=6)
    m.windows(-0.25, -0.1, 1.1, 1.0, 2, wall=STONE_L, skip=((0, 0, 1),))
    ml.arch(m, -0.25, 0.02, 0.4, 0.24, 0.38, 0, WOOD_D)
    m.box(0.62, 0, 0.55, 0.12, 0.3, 0.12, STEEL)
    for k in range(6):
        m.pipe((0.62 + 0.03 * k, 0.28 + 0.14 * k, 0.55), (0.65 + 0.03 * k, 0.42 + 0.14 * k, 0.55), 0.045, RED if k % 2 else WHITE)
    ml.banner(m, -0.6, 0.55, 0.42, 0.18, 0.3, LEGION)


# --- Clock tower and council --------------------------------------------------

def nave_b(m):
    """Assembly hall of the river guild: buttressed brick, tall windows."""
    h = 0.95
    m.block(0.1, 0, 2.5, 1.15, h, BRICK, base=STONE)
    m.pitched(0.1, h, 0, 2.5, 1.15, 0.75, BRICK, over=0.05, courses=9)
    for k in range(5):
        x = -0.95 + k * 0.52
        for z, s in ((0.575, 0), (-0.575, 2)):
            ml.arch(m, x, 0.2, z, 0.2, 0.6, s, GLASS_L, STONE_L)
        if k < 4:
            for s in (-1, 1):
                m.box(x + 0.26, 0, s * 0.66, 0.1, 0.8, 0.18, BRICK_D, top=STONE_L, taper=0.8)
    ml.arch(m, 1.35, 0.02, 0.0, 0.34, 0.6, 1, WOOD_D, STONE_L)
    m.prism(-0.9, h + 0.6, 0, 0.12, 0.3, 8, STONE_L)
    m.prism(-0.9, h + 0.9, 0, 0.15, 0.55, 8, COPPER, top=0.03)
    m.yard(1.32, 0, 0.28, 0.8)


def wing_b(m):
    """Offices of the council behind a colonnade."""
    m.block(0, -0.2, 2.75, 1.15, 2 * FLOOR + 0.1, STONE_L)
    m.flat(0, 2 * FLOOR + 0.1, -0.2, 2.75, 1.15, ROOFING, STONE)
    m.windows(0, -0.2, 2.75, 1.15, 2, sides=(1, 2, 3), wall=STONE_L)
    m.windows(0, -0.2, 2.75, 1.15, 1, y=0.62, sides=(0,), wall=STONE_L)
    m.box(0, 0, 0.6, 2.75, 0.05, 0.5, PAVING)
    for k in range(9):
        m.prism(-1.28 + k * 0.32, 0.05, 0.72, 0.045, 0.44, sides(8, 4), STONE_L, WALL, top=0.86)
    m.box(0, 0.49, 0.58, 2.75, 0.07, 0.42, STONE_L)
    m.prism(0, 2 * FLOOR + 0.1, -0.2, 0.32, 0.12, sides(14, 8), STONE_L)
    ml.dome(m, 0, 2 * FLOOR + 0.22, -0.2, 0.3, 0.26, COPPER)
    for x, c in ((-0.9, LEAGUE), (0.9, FEDERATION)):
        ml.banner(m, x, 0.58, 0.385, 0.2, 0.36, c)


def statue_t(m):
    """Rider on a plinth."""
    m.stands_on(0, 0, 0.9, 0.9)
    m.box(0, 0, 0, 0.9, 0.06, 0.9, PAVING)
    m.box(0, 0.06, 0, 0.46, 0.5, 0.7, STONE_L, taper=0.86)
    m.box(0, 0.56, 0, 0.44, 0.04, 0.66, STONE)
    for x in (-0.07, 0.07):
        for z in (-0.17, 0.17):
            m.box(x, 0.6, z, 0.05, 0.2, 0.05, BRONZE)
    m.box(0, 0.78, 0, 0.18, 0.18, 0.5, BRONZE)
    m.box(0, 0.9, 0.27, 0.1, 0.24, 0.13, BRONZE)
    m.box(0, 1.08, 0.36, 0.08, 0.09, 0.2, BRONZE)
    m.box(0, 0.94, -0.04, 0.17, 0.27, 0.13, BRONZE)
    m.prism(0, 1.21, -0.04, 0.055, 0.11, 6, BRONZE)
    m.pipe((0.1, 1.12, 0.0), (0.2, 1.42, 0.22), 0.03, GOLD)


def flags_p(m):
    """Flags of the three powers."""
    for x, c in ((-0.7, LEAGUE), (0.0, FEDERATION), (0.7, LEGION)):
        m.prism(x, 0, 0, 0.09, 0.05, 8, STONE_L)
        m.pipe((x, 0, 0), (x, 1.25, 0), 0.025, WHITE)
        q = [(x + 0.01, 0.88, 0), (x + 0.24, 0.85, 0.05), (x + 0.46, 0.9, 0.0), (x + 0.46, 1.18, 0.0), (x + 0.24, 1.14, 0.05), (x + 0.01, 1.2, 0)]
        m.face(q, c, jit=0.02)
        m.face([(a, b, d - 0.004) for a, b, d in q[::-1]], c, jit=0.02)


def lamps_p(m):
    """Three street lamps and the benches between them."""
    for x in (-1.2, 0.0, 1.2):
        m.prism(x, 0, 0, 0.05, 0.1, 6, DARK)
        m.pipe((x, 0, 0), (x, 0.62, 0), 0.025, DARK)
        m.prism(x, 0.62, 0, 0.05, 0.1, 6, rgb("e8d9a0"), top=1.3)
        m.prism(x, 0.72, 0, 0.08, 0.05, 6, DARK, top=0.2)
    for x in (-0.6, 0.6):
        m.box(x, 0.06, 0, 0.42, 0.025, 0.12, WOOD_L, bottom=True)
        m.box(x, 0.08, -0.06, 0.42, 0.11, 0.02, WOOD_L)
        for s in (-1, 1):
            m.box(x + s * 0.17, 0, 0, 0.025, 0.06, 0.11, DARK)


# --- Gardens ------------------------------------------------------------------

def bed(m, pts, col):
    """Flower bed in a stone edge."""
    ml.solid(m, pts, 0.0, 0.05, STONE_L, BED)
    cx, cz = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    ml.solid(m, [(cx + (x - cx) * 0.86, cz + (z - cz) * 0.86) for x, z in pts], 0.05, 0.05, LEAF_A, col, part=LEAF)
    if not ms.FAR:
        for k in range(10):
            a, b = pts[k % len(pts)], pts[(k + 1) % len(pts)]
            t, s = m.rng.uniform(0.1, 0.9), m.rng.uniform(0.15, 0.7)
            x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            m.box(cx + (x - cx) * s, 0.09, cz + (z - cz) * s, 0.06, 0.05, 0.06, m.rng.choice(FLOWERS))


def ring(r0, r1, a0, a1, n):
    """Outline of a piece of a ring, corner by corner, clockwise from above."""
    n = max(2, n // 2) if ms.FAR else n
    at = [a0 + (a1 - a0) * k / n for k in range(n + 1)]
    return [(r1 * math.cos(a), r1 * math.sin(a)) for a in at] + [(r0 * math.cos(a), r0 * math.sin(a)) for a in at[::-1]]


def garden_p(m):
    """Square of lawns and beds round a small pool, clipped hedges outside."""
    m.level(0, 0, 2.9, 2.9, 0.012, STONE_L)
    for x in (-1, 1):
        for z in (-1, 1):
            m.level(x * 0.8, z * 0.8, 1.05, 1.05, 0.03, GRASS, 2)
            m.hedge(x * 0.8, z * 1.36, 1.05, 0.1, 0.12)
            m.hedge(x * 1.36, z * 0.8, 0.1, 1.05, 0.12)
            c = [(x * 0.8 - 0.3, z * 0.8 - 0.3), (x * 0.8 + 0.3, z * 0.8 - 0.3), (x * 0.8 + 0.3, z * 0.8 + 0.3), (x * 0.8 - 0.3, z * 0.8 + 0.3)]
            bed(m, c, FLOWERS[(x + 1) // 2 + z + 1 - (z + 1) // 2])
    m.prism(0, 0, 0, 0.34, 0.09, sides(18, 8), STONE_L)
    m.prism(0, 0.09, 0, 0.28, 0.006, sides(18, 8), rgb("4f7f93"))


def plaza_p(m):
    """Ring of beds, trees in tubs and lamps for the great square; its middle
    and four ways to it stay open."""
    n = sides(48, 20)
    for r, col, y in ((4.3, STONE_L, 0.008), (4.18, rgb("8f8577"), 0.012), (2.3, STONE_L, 0.016), (2.18, rgb("b09a80"), 0.02), (1.35, STONE_L, 0.024)):
        m.face([(r * math.cos(-math.tau * k / n), y, r * math.sin(-math.tau * k / n)) for k in range(n)], col, jit=0.0)
    # Rays of pale stone, as on a compass card.
    for k in range(16):
        a, w = math.tau * k / 16, 0.05 if k % 2 else 0.09
        r = 2.1 if k % 2 else 4.1
        m.face([(1.35 * math.cos(a - w), 0.028, 1.35 * math.sin(a - w)), (r * math.cos(a), 0.028, r * math.sin(a)), (1.35 * math.cos(a + w), 0.028, 1.35 * math.sin(a + w))][::-1], STONE_L, jit=0.0)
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
    r, n = 1.32, sides(12, 6)
    m.stands_on(0, 0, 2.8, 2.9)
    m.level(0, 0, 2.8, 2.9, 0.01, GRAVEL)
    for x in (-0.95, 0.0, 0.95):
        m.box(x, 0, 0, 0.42, 0.1, 2.9, PAVING)
    for x in (-0.47, 0.47):
        track(m, x, -1.45, 1.45)
    p = [(r * math.cos(math.pi * k / n), 0.45 + 0.9 * math.sin(math.pi * k / n)) for k in range(n + 1)]
    for k in range(n):
        (a, b), (c, d) = p[k], p[k + 1]
        col = GLASS_L if 2 <= k < n - 2 and k % 2 == 0 else SHEET
        m.face([(a, b, 1.4), (a, b, -1.4), (c, d, -1.4), (c, d, 1.4)], col, jit=0.02)
        m.face([(c, d - 0.02, 1.4), (c, d - 0.02, -1.4), (a, b - 0.02, -1.4), (a, b - 0.02, 1.4)], SHEET_D, jit=0.02)
        for z in (-1.4, -0.47, 0.47, 1.4):
            m.pipe((a, b + 0.01, z), (c, d + 0.01, z), 0.04, STEEL)
    for x in (-r, r):
        for z in (-1.4, -0.7, 0.0, 0.7, 1.4):
            m.box(x, 0, z, 0.08, 0.47, 0.08, STEEL)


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
    m.level(0, 0, 4.0, 1.3, 0.012, GRAVEL, 2)
    if not ms.FAR:
        for k in range(27):
            for z in (-0.32, 0.32):
                m.box(-1.93 + k * 0.1485, 0.012, z, 0.055, 0.02, 0.32, WOOD_D)
    for z in (-0.32, 0.32):
        for s in (-0.1, 0.1):
            m.box(0, 0.03, z + s, 4.0, 0.025, 0.022, RUST)


def wagon_n(m):
    """Goods wagon left on the siding."""
    m.stands_on(0, 0, 1.8, 0.5)
    for x in (-0.62, -0.42, 0.42, 0.62):
        for z in (-0.13, 0.13):
            m.box(x, 0.03, z, 0.13, 0.13, 0.03, DARK)
    m.box(0, 0.14, 0, 1.7, 0.06, 0.4, STEEL)
    m.block(0, 0, 1.62, 0.42, 0.44, rgb("7d4a35"), y=0.2)
    m.pitched(0, 0.64, 0, 1.62, 0.42, 0.09, rgb("7d4a35"), over=0.02, courses=1)
    for z, s in ((0.21, 0), (-0.21, 2)):
        m.pane(0, 0.22, z, 0.4, 0.38, s, rgb("6a3d2b"), STEEL)


def signalbox_a(m):
    """Signal box on brick legs, two signals beside it."""
    m.block(-0.1, -0.1, 0.95, 0.75, 0.6, BRICK)
    m.block(-0.1, -0.1, 1.15, 0.95, 0.38, CREAM, y=0.6)
    m.bands(-0.1, -0.1, 1.15, 0.95, 1, y=0.68, h=0.24)
    m.hip(-0.1, 0.98, -0.1, 1.15, 0.95, 0.3, over=0.12, courses=5)
    m.beam((0.6, 0.0, 0.55), (0.6, 0.6, 0.1), 0.09, WOOD_D)
    for x, c in ((0.75, RED), (-0.8, WHITE)):
        m.pipe((x, 0, 0.75), (x, 1.15, 0.75), 0.04, WHITE)
        m.box(x + 0.16, 1.0, 0.75, 0.32, 0.09, 0.02, c)
        m.prism(x, 1.15, 0.75, 0.04, 0.1, 6, DARK, top=0.1)
    m.yard(0, 0, 1.8, 1.8, GRAVEL)


def goods_b(m):
    """Goods shed with a loading dock."""
    m.block(0, -0.2, 2.7, 1.1, 0.75, BRICK)
    m.pitched(0, 0.75, -0.2, 2.7, 1.1, 0.35, BRICK, over=0.12, courses=6)
    m.box(0, 0, 0.55, 2.7, 0.14, 0.42, CONCRETE)
    for k in range(4):
        m.shutter(-1.0 + k * 0.67, 0.35, 0.4, 0.45, col=rgb("5b6f52"), y=0.15)
    if not ms.FAR:
        for x, z in ((-0.68, 0.6), (-0.55, 0.68), (0.35, 0.62), (1.0, 0.6)):
            m.box(x, 0.14, z, 0.16, 0.15, 0.15, WOOD_L)
    m.windows(0, -0.2, 2.7, 1.1, 1, y=0.42, h=0.17, sides=(1, 2, 3), wall=BRICK)


def gantry_b(m):
    """Travelling crane over stacks of steel."""
    m.stands_on(0, 0, 2.8, 1.8)
    m.level(0, 0, 2.85, 1.85, 0.01, CONCRETE_D)
    for z in (-0.78, 0.78):
        m.box(0, 0.01, z, 2.8, 0.03, 0.06, STEEL)
        for x in (0.05, 0.75):
            m.pipe((x, 0.03, z), (0.4, 1.1, z), 0.07, YELLOW)
    for x in (0.3, 0.5):
        m.box(x, 1.1, 0, 0.07, 0.13, 1.8, YELLOW, bottom=True)
    m.box(0.4, 1.2, -0.2, 0.3, 0.14, 0.28, RED)
    m.pipe((0.4, 1.1, -0.2), (0.4, 0.42, -0.2), 0.015, DARK)
    for x, z, k in ((-0.95, -0.35, 3), (-0.95, 0.3, 2), (0.4, -0.2, 1), (1.1, 0.35, 3)):
        for f in range(k):
            for s in range(4):
                m.box(x, 0.02 + f * 0.1, z - 0.18 + s * 0.12, 0.75, 0.08, 0.08, RUST if (f + s) % 3 else STEEL)


def coal_b(m):
    """Coal bunkers and the belt to the boiler house."""
    m.stands_on(0, 0, 2.8, 1.8)
    m.level(0, 0, 2.8, 1.8, 0.01, TAR)
    for k in range(4):
        m.box(-1.35 + k * 0.7, 0, -0.2, 0.07, 0.4, 1.3, CONCRETE)
    m.box(-0.3, 0, -0.85, 2.17, 0.4, 0.07, CONCRETE)
    for k in range(3):
        m.prism(-1.0 + k * 0.7, 0, -0.25, 0.42, 0.42 + 0.05 * k, 9, COAL, top=0.2, jit=0.2)
    m.pipe((-1.0, 0.2, 0.62), (1.1, 1.2, 0.62), 0.13, SHEET_D)
    for x, h in ((-0.2, 0.55), (0.6, 0.95)):
        m.box(x, 0, 0.62, 0.07, h, 0.07, STEEL)
    m.block(1.1, 0.55, 0.5, 0.6, 1.25, SHEET)
    m.flat(1.1, 1.25, 0.55, 0.5, 0.6)


def cooling_c(m):
    """Cooling tower."""
    n, r = sides(24, 10), 1.3
    m.stands_on(0, 0, 2.7, 2.7)
    m.level(0, 0, 2.85, 2.85, 0.01, CONCRETE)
    rings = [(1.28, 0.12), (1.08, 0.7), (0.92, 1.3), (0.86, 1.75), (0.92, 2.15)]
    for (a, y), (b, w) in zip(rings, rings[1:]):
        m.prism(0, y, 0, a, w - y, n, CONCRETE, WALL, top=b / a, lid=False, jit=0.02)
    m.prism(0, 2.1, 0, 0.88, 0.01, n, DARK)
    m.prism(0, 2.15, 0, 0.95, 0.05, n, RED, lid=False)
    for k in range(n // 2):
        a = math.tau * k / (n // 2)
        m.box(r * math.cos(a), 0, r * math.sin(a), 0.07, 0.14, 0.07, CONCRETE_D)


# --- Observatory ------------------------------------------------------------------

def smalldome_a(m):
    """Second telescope in a dome of its own."""
    m.stands_on(0, 0, 1.6, 1.6)
    n = sides(18, 8)
    m.prism(0, 0, 0, 0.8, 0.1, n, PAVING)
    m.prism(0, 0.1, 0, 0.6, 0.6, n, rgb("cfcbbd"), WALL)
    m.prism(0, 0.68, 0, 0.64, 0.05, n, STONE_L)
    ml.dome(m, 0, 0.72, 0, 0.58, 0.52, COPPER, ribs=SHEET_D)
    m.pipe((0, 0.95, 0.2), (0, 1.35, 0.68), 0.11, WHITE)
    ml.arch(m, 0, 0.1, 0.595, 0.2, 0.36, 0, WOOD_D)


def dish_a(m):
    """Listening dish on its mount."""
    m.stands_on(0, 0, 1.5, 1.5)
    m.yard(0, 0, 1.7, 1.7, CONCRETE)
    m.block(0, 0, 0.55, 0.55, 0.4, WHITE)
    m.pipe((0, 0.4, 0), (0, 0.85, 0), 0.16, STEEL)
    n = sides(18, 8)
    # A shallow bowl looking up to the south.
    at = [(0.0, 0.0), (0.4, 0.05), (0.75, 0.2)]
    t = math.radians(50)

    def put(r, d, a):
        x, u = r * math.cos(a), r * math.sin(a)
        return (x, 0.95 + u * math.cos(t) + d * math.sin(t), -u * math.sin(t) + d * math.cos(t))

    for (r, d), (q, e) in zip(at, at[1:]):
        for k in range(n):
            a, b = math.tau * k / n, math.tau * (k + 1) / n
            f = [put(r, d, a), put(q, e, a), put(q, e, b), put(r, d, b)]
            if r == 0:
                f = f[:3]
            m.face(f, WHITE, jit=0.02)
            m.face(f[::-1], SHEET, jit=0.02)
    m.pipe(put(0, 0, 0), put(0, 0.5, 0), 0.03, STEEL)
    m.box(*put(0, 0.5, 0), 0.08, 0.08, 0.08, RED)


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
    sc.render.resolution_x, sc.render.resolution_y = 1800, 950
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
