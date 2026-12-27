"""Builds the landmarks of 河谷 (maps/hegu288) in Blender and writes
art/models/valley.glb: the broken dam and its power house, the barrage of the
tail lake, the gravel works, the timber church, the stone bridge with its mill
and the railway viaduct. tools/hegu288_sites.py and
tools/real_map/make_hegu288.py lay them out.

    blender -b --factory-startup -P tools/blender/make_valley.py [-- <picture.png>]

Sizes and parts as in make_sites.py.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
import make_scenery as ms
import make_buildings as mb
import make_landmarks as ml
import make_sites as st
import detail as dt
from make_buildings import FLOOR, GLASS_L, RED, SHEET, SHEET_D, STEEL, WHITE, YELLOW, rgb
from make_scenery import BRICK, CONCRETE, CONCRETE_D, DARK, GRAVEL, METAL, ROOF_C, ROOF_D, ROOT, RUST, STONE, STONE_D, STONE_L, WALL, WOOD, WOOD_D, WOOD_L
from make_landmarks import WET

OUT = ROOT / "art" / "models" / "valley.glb"
# The dam of make_hegu288.py: its chord and how far it bows to the lake (+z).
DAM_L, BOW = math.dist((33.0, 90.0), (22.5, 111.0)), 3.0
CREST = 2.3
SHINGLE, SHINGLE_D, TARRED = rgb("94826c"), rgb("7f6d5a"), rgb("8a6646")
SANDY, SANDY_D = rgb("b9a67c"), rgb("a08c64")


def dam_at(x):
    """Middle of the crest at x."""
    return BOW * (1 - (2 * x / DAM_L) ** 2)


def dam_piece(m, a, b, top, col=STONE, rough=0.0):
    """The wall from x = a to b: steep to the lake (+z), leaning back below."""
    y0 = -1.0
    za, zb = dam_at(a), dam_at(b)
    run = 1.05 * (top - y0) / (CREST - y0)
    ta, tb = top - rough, top
    lake = [(a, y0, za + 0.38), (b, y0, zb + 0.38), (b, tb, zb + 0.26), (a, ta, za + 0.26)]
    air = [(b, y0, zb - 0.3 - run), (a, y0, za - 0.3 - run), (a, ta, za - 0.26), (b, tb, zb - 0.26)]
    m.face(lake, col, WALL, jit=0.03)
    m.face(air, col, WALL, jit=0.03)
    m.face([(a, ta, za + 0.26), (b, tb, zb + 0.26), (b, tb, zb - 0.26), (a, ta, za - 0.26)], STONE_L, jit=0.02)
    m.face([lake[0], lake[3], air[2], air[1]], STONE_D, jit=0.03)
    m.face([lake[2], lake[1], air[0], air[3]], STONE_D, jit=0.03)
    # Wet foot.
    m.face([(b, 0.18, zb - 0.32 - run * 0.7), (a, 0.18, za - 0.32 - run * 0.7), (a, 0.32, za - 0.32 - run * 0.65), (b, 0.32, zb - 0.32 - run * 0.65)], WET, jit=0.03)


def dam_p(m):
    """Curved gravity dam, a wide breach blown in the middle."""
    n = 12 if ms.FAR else 26
    half = DAM_L / 2
    gap = (-2.4, 2.0)
    xs = [-half + DAM_L * k / n for k in range(n + 1)]
    for a, b in zip(xs, xs[1:]):
        if b <= gap[0] or a >= gap[1]:
            dam_piece(m, a, b, CREST)
            if not ms.FAR:
                za, zb = dam_at(a), dam_at(b)
                for off in (-0.23, 0.23):
                    m.beam((a, CREST + 0.1, za + off), (b, CREST + 0.1, zb + off), 0.07, STONE_L)
    # Broken edges stepping down into the breach, stumps in the water.
    for a, b, top in ((-2.95, -2.3, 1.75), (-2.3, -1.75, 1.05), (-1.75, -1.2, 0.35), (0.9, 1.4, 0.25), (1.4, 1.95, 0.9), (1.95, 2.6, 1.6)):
        dam_piece(m, a, b, top, STONE_D, 0.12)
    # Two valve towers and a gate house at each end.
    for x in (-7.2, -4.2, 4.2, 7.2):
        z = dam_at(x)
        m.box(x, -1.0, z - 0.1, 0.95, CREST + 1.75, 0.95, STONE, WALL, taper=0.96)
        m.hip(x, CREST + 0.75, z - 0.1, 0.95, 0.95, 0.5, over=0.09, courses=5, col=ROOF_D)
        if not ms.FAR:
            for side, dx, dz in ((0, 0, 0.465), (2, 0, -0.465), (1, 0.465, 0), (3, -0.465, 0)):
                ml.arch(m, x + dx, CREST + 0.2, z - 0.1 + dz, 0.2, 0.4, side)
    # Sluices spilling at the foot, still running.
    for x in (-9, -5.7, 5.7, 9):
        z = dam_at(x) - 0.72
        m.box(x, 0.45, z, 0.3, 0.3, 0.5, STONE_D, top=STONE_L)
        m.box(x, 0.0, z - 0.42, 0.2, 0.55, 0.2, WHITE, taper=0.6)
    if ms.FAR:
        return
    # Blocks swept through the breach.
    for k in range(26):
        a = k * 2.399
        r = 0.35 * math.sqrt(k)
        x, z = -0.2 + r * math.cos(a) * 1.15, dam_at(0) - 1.6 - abs(r * math.sin(a)) * 1.3
        s = 0.18 + 0.3 * ((k * 7) % 5) / 5
        m.at(x, -0.12, z, yaw=k * 47, pitch=(k * 13) % 26, roll=(k * 17) % 30)
        m.box(0, 0, 0, s * 1.4, s, s, STONE if k % 3 else STONE_D, top=STONE_L)
    m.at()
    # Reinforcement torn out of the edges, rail and lamps on the crest.
    for x, s in ((-2.35, 1), (2.0, -1)):
        for k in range(6):
            z = dam_at(x) - 0.2 + k * 0.08
            m.beam((x, 1.2 + k * 0.09, z), (x + s * (0.3 + 0.07 * (k % 3)), 1.12 + k * 0.05, z), 0.022, RUST)
    for x in (-10.4, -8.6, -5.6, 5.6, 8.6, 10.4):
        z = dam_at(x)
        m.beam((x, CREST, z + 0.2), (x, CREST + 0.55, z + 0.2), 0.025, DARK)
        m.box(x, CREST + 0.55, z + 0.16, 0.08, 0.06, 0.1, WHITE)


def hydro_c(m):
    """Power house below the dam: tall turbine hall, penstocks, switch wing."""
    h = 1.25
    m.block(0, 0.25, 2.6, 1.3, h, CONCRETE, base=STONE_D)
    m.flat(0, h, 0.25, 2.6, 1.3)
    m.block(-0.75, -0.85, 1.1, 0.8, 2 * FLOOR, STONE)
    m.hip(-0.75, 2 * FLOOR, -0.85, 1.1, 0.8, 0.32, over=0.05, col=ROOF_D)
    for k in range(6):
        x = -1.05 + k * 0.42
        for z, s in ((0.9, 0), (-0.4, 2)):
            if s == 0 or x > -0.1:
                ml.arch(m, x, 0.25, z, 0.22, 0.75, s, GLASS_L, STONE_L)
    for k in range(3):
        x = 0.15 + k * 0.45
        m.pipe((x, 0.14, -1.42), (x, 0.3, -0.4), 0.22, SHEET_D)
        m.box(x, 0, -1.15, 0.32, 0.12, 0.14, CONCRETE_D)
    # A hole blown in the roof, soot round it.
    m.box(0.75, h + 0.005, 0.3, 0.6, 0.03, 0.55, DARK)
    if ms.FAR:
        return
    dt.pilasters(m, 0, 0.25, 2.6, 1.3, h, STONE_L, 7, 0)
    dt.ledge(m, 0, 0.25, 2.6, 1.3, h - 0.1, STONE_L, 0.04, 0.05)
    dt.quoins(m, -0.75, -0.85, 1.1, 0.8, 2 * FLOOR)
    m.windows(-0.75, -0.85, 1.1, 0.8, 2, wall=STONE)
    dt.roof_gear(m, -0.6, h, 0.25, 1.0, 0.8)
    for k in range(5):
        m.beam((0.5 + k * 0.12, h + 0.05, 0.05), (0.56 + k * 0.1, h + 0.12 - 0.03 * (k % 2), 0.55), 0.022, RUST)
    # Insulators and wires leaving the switch wing.
    for x in (-1.1, -0.75, -0.4):
        m.prism(x, 2 * FLOOR + 0.2, -1.1, 0.035, 0.24, 6, WHITE)
        m.beam((x, 2 * FLOOR + 0.44, -1.1), (x + 0.5, h + 0.2, -0.35), 0.012, DARK)
    dt.ladder(m, 1.31, 0.4, 0.05, h, 1)
    dt.lamp(m, 0.2, 0.9, 0.92)


def barrage_p(m):
    """Low barrage of the tail lake: five gates between piers, a walkway."""
    n, step = 5, 1.7
    for k in range(n + 1):
        x = (k - n / 2) * step
        ml.solid(m, [(x - 0.2, -0.95), (x, -1.2), (x + 0.2, -0.95), (x + 0.2, 0.95), (x, 1.2), (x - 0.2, 0.95)], -0.9, 1.75, CONCRETE, STONE_L, 0.03)
        m.box(x, 0.85, -0.1, 0.44, 0.75, 0.6, CONCRETE, top=SHEET)
        m.box(x, 1.6, -0.1, 0.54, 0.07, 0.72, SHEET_D)
        if k == n:
            break
        mid = x + step / 2
        lift = (0.0, 0.0, 0.55, 0.0, 0.3)[k]
        m.box(mid, -0.7 + lift, 0.1, step - 0.4, 1.05, 0.09, RUST if k == 2 else STEEL, bottom=True)
        m.box(mid, 0.98, -0.75, step, 0.07, 0.42, CONCRETE, bottom=True)
        if lift:
            m.box(mid, -0.03, -0.5, step - 0.45, 0.07, 1.0, WHITE)
        if not ms.FAR:
            dt.rail(m, (x, -0.95), (x + step, -0.95), 1.05)
            dt.rail(m, (x, -0.55), (x + step, -0.55), 1.05)
            for u in (-0.4, 0, 0.4):
                m.box(mid + u, -0.7 + lift, 0.16, 0.05, 1.05, 0.05, DARK)
            m.beam((mid, 0.35 + lift, 0.1), (mid, 1.35, 0.1), 0.03, DARK)
            m.beam((x, 1.35, 0.1), (x + step, 1.35, 0.1), 0.06, YELLOW)


def sifter_a(m):
    """Gravel sorting tower on legs over its bins."""
    for x in (-0.6, 0.6):
        for z in (-0.5, 0.5):
            m.box(x, 0, z, 0.12, 0.9, 0.12, STEEL)
    m.stands_on(0, 0, 1.4, 1.2)
    m.box(0, 0.8, 0, 1.45, 0.75, 1.2, SHEET, WALL, bottom=True)
    m.pitched(0, 1.55, 0, 1.45, 1.2, 0.3, SHEET, col=SHEET_D)
    m.box(-0.2, 1.7, 0, 0.6, 0.55, 0.6, SHEET_D)
    for x, c in ((-0.45, SANDY), (0, GRAVEL), (0.45, STONE_D)):
        m.prism(x, 0.55, 0, 0.1, 0.27, 6, STEEL, top=1.9)
        m.prism(x, 0.0, 0, 0.27, 0.34, 7, c, top=0.05)
    if ms.FAR:
        return
    for s in (-1, 1):
        m.beam((-0.6, 0.05, 0.5 * s), (0.6, 0.8, 0.5 * s), 0.04, STEEL)
        m.beam((0.6, 0.05, 0.5 * s), (-0.6, 0.8, 0.5 * s), 0.04, STEEL)
    for k in range(4):
        m.pane(-0.5 + k * 0.33, 1.1, 0.6, 0.2, 0.22, 0, GLASS_L, STEEL)
    dt.ladder(m, 0.74, 0, 0.05, 1.5, 1)
    dt.rail(m, (-0.7, 0.72), (0.7, 0.72), 0.8, col=YELLOW)


def conveyor_b(m):
    """Belt climbing from a heap towards the sorting tower."""
    m.stands_on(0, 0, 2.6, 0.7)
    a, b = (-1.3, 0.25, 0), (1.4, 1.6, 0)
    for z in (-0.16, 0.16):
        m.beam((a[0], a[1], z), (b[0], b[1], z), 0.07, YELLOW)
    m.beam((a[0], a[1] + 0.05, 0), (b[0], b[1] + 0.05, 0), 0.2, DARK)
    for t in (0.25, 0.6, 0.95):
        x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        for z in (-0.3, 0.3):
            m.beam((x, 0, z), (x, y, z * 0.55), 0.05, STEEL)
    m.prism(-0.95, 0, 0, 0.45, 0.5, 9, SANDY, top=0.05)
    m.box(-0.5, 0, 0.62, 0.4, 0.38, 0.4, WHITE, top=SHEET)
    if ms.FAR:
        return
    for k in range(12):
        t = (k + 0.5) / 12
        m.blob(a[0] + (b[0] - a[0]) * t, a[1] + 0.17 + (b[1] - a[1]) * t, 0, 0.08, 0.05, 0.07, [SANDY], sub=0, rough=0.1)
    m.pane(-0.5, 0.14, 0.82, 0.18, 0.15, 0, GLASS_L, STEEL)


def heap_a(m):
    """Two heaps of sorted gravel."""
    m.stands_on(0, 0, 1.5, 1.5)
    n = 8 if ms.FAR else 13
    m.prism(-0.2, 0, 0.12, 0.72, 0.72, n, SANDY, top=0.06, jit=0.1)
    m.prism(0.45, 0, -0.42, 0.48, 0.45, n, GRAVEL, top=0.08, jit=0.1)
    if not ms.FAR:
        dt.sacks(m, 0.65, 0.65)
        for k in range(9):
            a = k * 0.7
            m.blob(-0.2 + 0.74 * math.cos(a), 0.02, 0.12 + 0.74 * math.sin(a), 0.07, 0.05, 0.07, [SANDY_D], sub=0, rough=0.2)


def dredger_p(m):
    """Bucket dredger afloat on the gravel lake."""
    for z in (-0.5, 0.5):
        m.box(0, -0.2, z, 3.0, 0.38, 0.42, RUST, top=SHEET_D)
    m.box(-0.75, 0.18, 0, 1.0, 0.75, 1.2, WHITE, top=SHEET)
    m.box(-0.85, 0.93, 0, 0.55, 0.35, 0.6, WHITE, top=SHEET_D)
    for z in (-0.45, 0.45):
        m.beam((0.45, 0.15, z), (0.75, 1.6, z * 0.4), 0.08, YELLOW)
        m.beam((1.2, 0.15, z), (0.75, 1.6, z * 0.4), 0.08, YELLOW)
    m.beam((0.1, 1.05, 0), (1.9, -0.25, 0), 0.16, STEEL)
    m.beam((0.75, 1.6, 0), (1.7, -0.1, 0), 0.025, DARK)
    if ms.FAR:
        return
    for k in range(9):
        t = (k + 0.5) / 9
        m.box(0.1 + 1.8 * t, 1.1 - 1.3 * t, 0, 0.15, 0.14, 0.24, RUST)
    for k in range(3):
        m.pane(-1.05 + k * 0.3, 0.45, 0.6, 0.18, 0.2, 0, GLASS_L, STEEL)
        m.pane(-1.05 + k * 0.3, 0.45, -0.6, 0.18, 0.2, 2, GLASS_L, STEEL)
    for z in (-0.7, 0.7):
        dt.rail(m, (-1.45, z), (1.45, z), 0.18)
    m.prism(-1.1, 1.28, 0.1, 0.05, 0.35, 7, DARK)


def kirk_c(m):
    """Old timber church: stone foot, tarred boards, steep tiers of shingles."""
    m.block(0.2, 0, 2.0, 1.3, 0.62, TARRED, base=STONE)
    m.pitched(0.2, 0.62, 0, 2.0, 1.3, 0.85, TARRED, over=0.12, courses=9, col=ROOF_C)
    # Clerestory with a roof of its own.
    m.box(0.2, 1.0, 0, 1.5, 0.45, 0.62, TARRED)
    m.gable(0.2, 1.45, 0, 1.5, 0.62, 0.55, over=0.09, courses=6, wall=TARRED, col=ROOF_C)
    # Tower in three tiers, a sharp spire.
    m.box(-0.95, 0, 0, 0.8, 1.75, 0.8, TARRED, WALL)
    m.hip(-0.95, 1.75, 0, 0.8, 0.8, 0.35, over=0.12, courses=4, col=SHINGLE)
    m.box(-0.95, 1.95, 0, 0.5, 0.4, 0.5, WOOD)
    m.prism(-0.95, 2.35, 0, 0.44, 1.35, 4, SHINGLE_D, top=0.02, turn=math.pi / 4)
    m.beam((-0.95, 3.65, 0), (-0.95, 3.95, 0), 0.025, DARK)
    m.beam((-1.04, 3.84, 0), (-0.86, 3.84, 0), 0.025, DARK)
    # Choir and porch.
    m.prism(1.05, 0, 0, 0.36, 0.7, 8, TARRED, lid=False)
    m.prism(1.05, 0.7, 0, 0.42, 0.55, 8, SHINGLE, top=0.03)
    ml.arch(m, -1.35, 0.03, 0, 0.3, 0.52, 3, WOOD_L, WOOD_D)
    for s in (0, 2):
        for k in range(4):
            ml.arch(m, -0.25 + k * 0.38, 0.2, 0.65 if s == 0 else -0.65, 0.14, 0.33, s, GLASS_L, WOOD_L)
    if ms.FAR:
        return
    for k in range(17):
        x = -0.75 + k * 0.119
        for s in (-1, 1):
            m.box(x, 0.08, s * 0.656, 0.02, 0.54, 0.014, WOOD_D)
    for side, dx, dz in ((0, 0, 0.255), (2, 0, -0.255), (1, 0.255, 0), (3, -0.255, 0)):
        ml.arch(m, -0.95 + dx, 2.0, dz, 0.24, 0.3, side)
    # Carved gable ends.
    for x in (-0.98, 1.38):
        m.beam((x, 1.4, 0), (x + (0.18 if x > 0 else -0.18), 1.68, 0), 0.05, WOOD_L)
    # Churchyard wall and crosses.
    for z in (-1.36, 1.36):
        m.box(0.1, 0, z, 2.6, 0.13, 0.1, STONE, top=STONE_L)
    for k in range(7):
        x, z = -0.6 + k * 0.3, 1.05 if k % 2 else -1.05
        m.box(x, 0, z, 0.03, 0.2, 0.03, STONE_L)
        m.box(x, 0.11, z, 0.11, 0.03, 0.03, STONE_L)
    dt.lamp(m, -1.36, 0.6, 0.3, 3)


def mill_b(m):
    """Water mill: stone below, timber above, its wheel at the back."""
    h = 0.62
    m.block(-0.15, 0.12, 1.9, 1.1, h, STONE)
    m.box(-0.15, h, 0.12, 2.0, 0.42, 1.2, rgb("d3c6a6"), WALL)
    m.pitched(-0.15, h + 0.42, 0.12, 2.0, 1.2, 0.62, rgb("d3c6a6"), over=0.08)
    m.block(1.1, 0.2, 0.6, 0.8, 0.5, WOOD)
    m.pitched(1.1, 0.5, 0.2, 0.6, 0.8, 0.28, WOOD, col=ROOF_D)
    # Wheel, standing in its race.
    y, z, r = 0.42, -0.68, 0.55
    n = 8 if ms.FAR else 16
    for k in range(n):
        a, b = math.tau * k / n, math.tau * (k + 1) / n
        for dz in (-0.12, 0.12):
            m.beam((-0.3 + r * math.cos(a), y + r * math.sin(a), z + dz), (-0.3 + r * math.cos(b), y + r * math.sin(b), z + dz), 0.05, WOOD_D)
        m.box(-0.3 + r * math.cos(a), y - 0.05 + r * math.sin(a), z, 0.09, 0.09, 0.26, WOOD)
        if k % 2 == 0:
            m.beam((-0.3, y, z), (-0.3 + r * math.cos(a), y + r * math.sin(a), z), 0.035, WOOD_D)
    m.box(-0.3, y - 0.05, -0.55, 0.1, 0.1, 0.5, DARK)
    if ms.FAR:
        return
    m.fine = (0, 1, 2, 3)
    m.windows(-0.15, 0.12, 1.9, 1.1, 1, wall=STONE, skip=((0, 0, 2),))
    m.entry(-0.1, 0.67)
    cream = 0.721
    for k in range(9):
        x = -1.1 + k * 0.2375
        m.box(x, h, cream, 0.035, 0.42, 0.015, WOOD_D)
    m.box(-0.15, h, cream, 2.0, 0.035, 0.018, WOOD_D)
    m.box(-0.15, h + 0.38, cream, 2.0, 0.035, 0.018, WOOD_D)
    for k in range(4):
        m.pane(-0.86 + k * 0.475, h + 0.12, cream, 0.14, 0.18, 0, GLASS_L, WOOD_D)
    dt.sacks(m, 0.55, 0.85)
    dt.barrels(m, (1.0, 0.8), (1.15, 0.76))


def archbridge_p(m):
    """Old stone bridge of three arches, humped, too narrow for vehicles."""
    L, w = 5.0, 0.42
    n = 10 if ms.FAR else 30
    def top(x):
        return 0.5 + 0.55 * math.cos(math.pi * x / L) ** 2 if abs(x) < L / 2 else 0.5
    spans = ((-1.55, 0.55, 0.42), (0.0, 0.72, 0.72), (1.55, 0.55, 0.42))
    def under(x):
        for c, r, h in spans:
            if abs(x - c) < r:
                return h * math.sqrt(1 - ((x - c) / r) ** 2)
        return -0.7
    # Finer steps, so that the arches read as round.
    xs = [-L / 2 + L * k / (n * 2) for k in range(n * 2 + 1)]
    for a, b in zip(xs, xs[1:]):
        ya, yb, ua, ub = top(a), top(b), under(a), under(b)
        for s in (-1, 1):
            f = [(a, ua, s * w), (b, ub, s * w), (b, yb + 0.14, s * w), (a, ya + 0.14, s * w)]
            m.face(f if s > 0 else f[::-1], STONE, jit=0.05)
            g = [(a, ya, s * (w - 0.09)), (b, yb, s * (w - 0.09)), (b, yb + 0.14, s * (w - 0.09)), (a, ya + 0.14, s * (w - 0.09))]
            m.face(g[::-1] if s > 0 else g, STONE_D, jit=0.05)
            t = [(a, ya + 0.14, s * w), (b, yb + 0.14, s * w), (b, yb + 0.14, s * (w - 0.09)), (a, ya + 0.14, s * (w - 0.09))]
            m.face(t if s > 0 else t[::-1], STONE_L, jit=0.04)
        m.face([(a, ya, w - 0.09), (b, yb, w - 0.09), (b, yb, -w + 0.09), (a, ya, -w + 0.09)], GRAVEL, jit=0.05)
        m.face([(a, ua, -w), (b, ub, -w), (b, ub, w), (a, ua, w)], STONE_D, jit=0.04)
    for x in (-0.86, 0.86):
        for s in (-1, 1):
            m.prism(x, -0.7, s * w, 0.2, 1.05, 4, STONE_D, top=0.7, turn=0.0)
    m.box(0, 1.05, w - 0.03, 0.2, 0.32, 0.12, STONE_L, taper=0.8)


def pier(m):
    m.stands_on(0, 0, 0.9, 0.9)
    m.box(0, 0, 0, 0.92, 0.22, 0.94, STONE_D, top=STONE)
    m.box(0, 0.22, 0, 0.72, 1.55, 0.8, BRICK, WALL, taper=0.86)
    m.box(0, 1.75, 0, 0.76, 0.09, 0.84, STONE_L, bottom=True)


def deck(m, a, b, broken=0):
    """Arched span from x = a to b, the rails on top; `broken`: its open end."""
    lo, hi = 1.84, 2.62
    n = 4 if ms.FAR else 10
    for k in range(n):
        x0, x1 = a + (b - a) * k / n, a + (b - a) * (k + 1) / n
        def under(x):
            # Half an arch from this pier (x = 0) to the middle at 1.5.
            u = min(1.0, max(0.0, (abs(x) - 0.33) / 1.17))
            return lo + 0.52 * math.sqrt(max(0.0, 1 - (1 - u) ** 2))
        y0, y1 = under(x0), under(x1)
        for s in (-1, 1):
            f = [(x0, y0, s * 0.36), (x1, y1, s * 0.36), (x1, hi, s * 0.36), (x0, hi, s * 0.36)]
            m.face(f if s > 0 else f[::-1], BRICK, WALL, jit=0.04)
        m.face([(x0, y0, -0.36), (x1, y1, -0.36), (x1, y1, 0.36), (x0, y0, 0.36)], STONE_D, jit=0.03)
    for x, s in ((a, -1), (b, 1)):
        f = [(x, 2.0, -0.36), (x, 2.0, 0.36), (x, hi, 0.36), (x, hi, -0.36)]
        m.face(f if s < 0 else f[::-1], STONE_D)
    mid, long = (a + b) / 2, b - a
    m.box(mid, hi, 0, long, 0.05, 0.84, STONE_L, top=GRAVEL, bottom=True)
    for z in (-0.38, 0.38):
        m.box(mid, hi + 0.05, z, long, 0.11, 0.05, STONE_L)
    if ms.FAR:
        return
    for k in range(int(long / 0.2)):
        m.box(a + 0.1 + k * 0.2, hi + 0.05, 0, 0.09, 0.025, 0.5, WOOD_D)
    for z in (-0.15, 0.15):
        m.box(mid + broken * 0.14, hi + 0.075, z, long + abs(broken) * 0.28, 0.035, 0.03, METAL)


def viaduct_t(m):
    """One pier of the railway viaduct with half a span to each side."""
    pier(m)
    deck(m, -1.5, 1.5)


def viaductend_t(m):
    """A pier at the gap: its span to the east broken off, rubble below."""
    pier(m)
    deck(m, -1.5, 0.55, 1)
    if ms.FAR:
        return
    for k in range(7):
        m.at(0.75 + 0.12 * (k % 4), 0.0, -0.4 + 0.13 * k, yaw=k * 50, roll=(k * 11) % 24)
        s = 0.12 + 0.05 * (k % 3)
        m.box(0, 0, 0, s * 1.5, s, s, BRICK if k % 2 else STONE, top=STONE_D)
    m.at()


MODELS = (dam_p, hydro_c, barrage_p, sifter_a, conveyor_b, heap_a, dredger_p, kirk_c, mill_b, archbridge_p, viaduct_t, viaductend_t)


def picture(obs, path):
    """The dam behind, the others in rows before it."""
    spots = {"dam_p": (0, 9), "hydro_c": (-10, 3.5), "barrage_p": (-1, 3), "sifter_a": (6, 3.5), "conveyor_b": (9, 3.5), "heap_a": (12, 3.5), "dredger_p": (-10, -1.5),
             "kirk_c": (-5.5, -1.5), "mill_b": (-1, -1.5), "archbridge_p": (4, -1.5), "viaduct_t": (8.6, -1.5), "viaductend_t": (11.6, -1.5)}
    sc = bpy.context.scene
    land = bpy.data.meshes.new("g")
    land.from_pydata([(-60, -60, -.02), (60, -60, -.02), (60, 60, -.02), (-60, 60, -.02)], [], [(0, 1, 2, 3)])
    o = bpy.data.objects.new("g", land)
    mat = bpy.data.materials.new("g")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.25, 0.28, 0.16, 1)
    land.materials.append(mat)
    sc.collection.objects.link(o)
    for ob in obs.values():
        ob.hide_render = True
    for name, (x, y) in spots.items():
        ob = obs[name]
        ob.hide_render = False
        kx, ky, kz = mb.LAID[name[-1]]
        ob.scale = (kx, kz, ky)
        ob.location = (x, y, 0)
        if name == "dam_p":
            # Seen from below the dam, as from the valley.
            ob.rotation_euler = (0, 0, math.pi)
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 3.6
    sun.rotation_euler = (math.radians(42), math.radians(-28), math.radians(15))
    sc.collection.objects.link(sun)
    tilt = math.radians(55)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 28
    cam.rotation_euler = (tilt, 0, 0)
    cam.location = (0.5, 4 - 40 * math.sin(tilt), 40 * math.cos(tilt))
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.65, 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 2400, 1350
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = {}
    for k, make in enumerate(MODELS):
        for far in (False, True):
            m = ml.build(make, 2300 + k, far)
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
