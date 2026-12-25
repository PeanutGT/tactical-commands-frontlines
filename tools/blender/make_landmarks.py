"""Builds the landmarks of 合議城 (maps/heyi) in Blender and writes
art/models/landmarks.glb: the old command fort (keep, bastion, rampart, gate),
the lock's tower and broken weir, the bell tower church, the council hall, the
blown bridge, the gear works, the grand station and the observatory.

    blender -b --factory-startup -P tools/blender/make_landmarks.py [-- <folder for pictures> [names]]

Sizes and parts as in make_buildings.py. Models ending in _p are scenery that
takes up no cells (map.json "props"): drawn as they are, centred on the origin,
y = 0 at the water. Fronts face south (+z); the bastion points south-east.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
import make_scenery as ms
import make_buildings as mb
from make_buildings import FLOOR, GLASS_L, GRASS, PAVING, ROOFING, SHEET, SHEET_D, STEEL, TAR, WHITE, YARD, blend, rgb
from make_scenery import BRICK, BRICK_D, CONCRETE, CONCRETE_D, DARK, METAL, PLAIN, ROOF, ROOF_C, ROOF_D, ROOT, RUST, STONE, STONE_D, STONE_L, WALL, WOOD, WOOD_D

OUT = ROOT / "art" / "models" / "landmarks.glb"
mb.GROUND["p"] = (3, 3)
mb.LAID["p"] = (1.0, 1.0, 1.0)

FORT, FORT_D = rgb("9c5643"), rgb("7c4334")
COPPER, COPPER_D = rgb("6f9c86"), rgb("557d6b")
WET, SILT = rgb("6d6450"), rgb("8a7c5e")
GOLD = rgb("c9a13f")
LEAGUE, FEDERATION, LEGION = rgb("41648f"), rgb("a8402f"), rgb("4b4f52")
WALL_H = 0.82


def solid(m, pts, y, h, col, top, batter=0.0, part=WALL):
    """Upright block on any outline (x, z; north-west corner first, east about),
    its walls leaning in by `batter` of the way to the middle."""
    cx, cz = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    hi = [(p[0] + (cx - p[0]) * batter, p[1] + (cz - p[1]) * batter) for p in pts]
    n = len(pts)
    for k in range(n):
        w = (k + 1) % n
        m.face([(pts[w][0], y, pts[w][1]), (pts[k][0], y, pts[k][1]), (hi[k][0], y + h, hi[k][1]), (hi[w][0], y + h, hi[w][1])], col, part, jit=0.02)
    m.face([(p[0], y + h, p[1]) for p in hi[::-1]], top, jit=0.02)


def dome(m, x, y, z, r, h, col, n=16, rings=5, ribs=None):
    n, rings = (8, 3) if ms.FAR else (n, rings)
    at = [(math.cos(math.pi / 2 * k / rings), math.sin(math.pi / 2 * k / rings)) for k in range(rings + 1)]
    for (a, u), (b, w) in zip(at, at[1:]):
        m.prism(x, y + h * u, z, r * a, h * (w - u), n, col, top=max(0.0, b / a) if b > 0.01 else 0.0, lid=False, jit=0.03)
    if ribs and not ms.FAR:
        for k in range(8):
            t = math.tau * k / 8
            p = [(x + r * a * 1.01 * math.cos(t), y + h * u * 1.01, z + r * a * 1.01 * math.sin(t)) for a, u in at]
            for q, s in zip(p, p[1:]):
                m.beam(q, s, 0.025, ribs)


def arch(m, x, y, z, w, h, side=0, col=DARK, frame=STONE_L):
    """Round-topped opening on a wall."""
    r = w / 2
    n = 4 if ms.FAR else 8
    for grow, off, c in ((0.03, 0.014, frame), (0.0, 0.021, col)):
        q = r + grow
        pts = [(-q, y), (q, y)] + [(q * math.cos(math.pi * k / n), y + h - r + q * math.sin(math.pi * k / n)) for k in range(n + 1)]
        f = {0: lambda u, v: (x + u, v, z + off), 1: lambda u, v: (x + off, v, z - u), 2: lambda u, v: (x - u, v, z - off), 3: lambda u, v: (x - off, v, z + u)}[side]
        m.face([f(u, v) for u, v in pts], c, jit=0.02)


def gear(m, x, y, z, r, t, col, teeth=12, side=0, hub=DARK):
    """Upright cog wheel facing south or north."""
    s = 1 if side == 0 else -1
    n = teeth * 4
    edge = []
    for k in range(n):
        q = r if k % 4 in (0, 1) else r * 0.82
        a = math.tau * k / n
        edge.append((x + q * math.cos(a), y + q * math.sin(a)))
    front = [(u, v, z + s * t) for u, v in edge]
    # In wedges: the outline is not convex.
    for k in range(n):
        w = (k + 1) % n
        m.face([(x, y, z + s * t), front[k], front[w]] if s > 0 else [(x, y, z + s * t), front[w], front[k]], col, jit=0.01)
        a, b = (edge[k], edge[w]) if s > 0 else (edge[w], edge[k])
        m.face([(b[0], b[1], z + s * t), (a[0], a[1], z + s * t), (a[0], a[1], z), (b[0], b[1], z)], blend(col, DARK, 0.3), jit=0.02)
    for q, d, c in ((0.5, 0.012, hub), (0.2, 0.024, col)):
        ring = [(x + r * q * math.cos(math.tau * k / 14), y + r * q * math.sin(math.tau * k / 14), z + s * (t + d)) for k in range(14)]
        m.face(ring if s > 0 else ring[::-1], c)


def banner(m, x, y, z, w, h, col, sign=GOLD, side=0):
    m.pane(x, y, z, w, h, side, col, None)
    if not ms.FAR:
        m.pane(x, y + h * 0.4, z + (0.012 if side == 0 else -0.012), w * 0.45, w * 0.45, side, sign, None)


# --- The old command fort ---------------------------------------------------------

def merlons(m, x0, x1, z, y, col=FORT, gaps=()):
    """Breastwork with gaps for guns."""
    if ms.FAR:
        m.box((x0 + x1) / 2, y, z, x1 - x0, 0.1, 0.13, col)
        return
    n = round((x1 - x0) / 0.375)
    w = (x1 - x0) / n
    for k in range(n):
        if k in gaps:
            continue
        m.box(x0 + (k + 0.5) * w, y, z, w * 0.7, 0.13, 0.14, col, top=STONE_L)
    m.box((x0 + x1) / 2, y, z, x1 - x0, 0.05, 0.12, col, top=STONE_L)


def rampart_b(m):
    # Brick outside, the walk on top, an earth bank with grass behind.
    m.stands_on(0, 0, 3.0, 2.0)
    solid(m, [(-1.5, 0.0), (1.5, 0.0), (1.5, 0.95), (-1.5, 0.95)], 0, WALL_H, FORT, PAVING)
    m.box(0, 0, 0.97, 3.0, 0.12, 0.06, STONE_D)
    m.box(0, WALL_H - 0.12, 0.96, 3.0, 0.06, 0.05, STONE_L)
    merlons(m, -1.5, 1.5, 0.86, WALL_H, gaps=(5,))
    m.face([(-1.5, WALL_H - 0.02, 0.0), (1.5, WALL_H - 0.02, 0.0), (1.5, 0.02, -0.97), (-1.5, 0.02, -0.97)], GRASS)
    for x in (-1.5, 1.5):
        q = [(x, 0, -0.97), (x, 0, 0.0), (x, WALL_H - 0.02, 0.0)]
        m.face(q if x < 0 else q[::-1], ms.EARTH)
    # Vaults, and shell marks that nobody has mended.
    for x in (-1.0, 0.0, 1.0):
        arch(m, x, 0.18, 0.95, 0.26, 0.3)
    if not ms.FAR:
        m.pane(0.55, 0.42, 0.95, 0.2, 0.16, 0, FORT_D, None)
        m.pane(-0.6, 0.3, 0.95, 0.14, 0.2, 0, FORT_D, None)


def gate_b(m):
    """Gatehouse at the side of an entrance."""
    body = [(-1.5, -0.2), (1.5, -0.2), (1.5, 0.95), (-1.5, 0.95)]
    m.stands_on(0, 0, 3.0, 2.0)
    solid(m, body, 0, WALL_H, FORT, PAVING)
    m.box(0, 0, 0.97, 3.0, 0.12, 0.06, STONE_D)
    for s in (-1, 1):
        m.block(s * 1.05, 0.37, 0.8, 1.2, 1.35, FORT)
        m.box(s * 1.05, 1.27, 0.37, 0.88, 0.07, 1.25, STONE_L, bottom=True)
        m.flat(s * 1.05, 1.35, 0.37, 0.84, 1.2, PAVING, FORT)
        for side in (0, 1, 2, 3):
            cx, cz, _l, _a, _b = m.wall_of(s * 1.05, 0.37, 0.8, 1.2, side)
            arch(m, cx, 0.98, cz, 0.13, 0.22, side)
    arch(m, 0, 0.02, 0.95, 0.62, 0.62, 0, WOOD_D)
    arch(m, 0, 0.02, -0.2, 0.62, 0.62, 2, WOOD_D)
    m.box(0, WALL_H, 0.8, 1.3, 0.22, 0.24, FORT, WALL, top=STONE_L)
    m.pane(0, WALL_H + 0.04, 0.92, 0.36, 0.15, 0, STONE_L, None)
    m.level(0, -0.62, 2.9, 0.7, 0.012, PAVING)


def bastion_c(m):
    m.stands_on(0, 0, 3.0, 3.0)
    out = [(-1.5, -0.35), (-0.35, -1.5), (1.45, -1.5), (1.47, 1.47), (-1.5, 1.45)]
    solid(m, out, 0, WALL_H, FORT, GRASS)
    # Cordon and breastwork along the two outer faces.
    m.box(1.46, WALL_H - 0.12, 0, 0.05, 0.06, 2.95, STONE_L)
    m.box(0, WALL_H - 0.12, 1.46, 2.95, 0.06, 0.05, STONE_L)
    m.box(1.47, 0, 0, 0.06, 0.12, 2.95, STONE_D)
    m.box(0, 0, 1.47, 2.95, 0.12, 0.06, STONE_D)
    for s in (-1, 1):
        for k in range(4 if not ms.FAR else 1):
            w = 0.5 if not ms.FAR else 2.8
            u = -1.1 + k * 0.74 if not ms.FAR else 0.0
            x, z = (u, 1.33) if s < 0 else (1.33, u)
            m.box(x, WALL_H, z, w if s < 0 else 0.24, 0.17, 0.24 if s < 0 else w, FORT, top=GRASS)
    # Gun platform with its shelter.
    m.prism(0.45, WALL_H, 0.45, 0.6, 0.05, 6 if ms.FAR else 14, STONE)
    m.prism(0.45, WALL_H + 0.05, 0.45, 0.14, 0.12, 8, STEEL)
    m.box(0.45, WALL_H + 0.17, 0.45, 0.28, 0.14, 0.28, rgb("59604a"))
    m.pipe((0.5, WALL_H + 0.25, 0.5), (1.12, WALL_H + 0.36, 1.12), 0.06, STEEL)
    m.box(-0.62, WALL_H, -0.5, 0.62, 0.24, 0.42, FORT_D, WALL, top=GRASS)
    arch(m, -0.62, WALL_H + 0.01, -0.29, 0.2, 0.2)


def keep_c(m):
    n = 10 if ms.FAR else 20
    m.yard(0, 0, 2.9, 2.9)
    # Round redoubt, a bite shot out of its upper floor.
    m.prism(0, 0, 0, 1.36, 0.24, n, FORT, WALL, top=0.995, lid=False, jit=0.02)
    m.prism(0, 0.24, 0, 1.353, 0.5, n, FORT, WALL, top=0.99, lid=False, jit=0.02)
    m.prism(0, 0.74, 0, 1.34, 0.2, n, FORT, WALL, top=0.995, lid=False, jit=0.02)
    m.prism(0, 0, 0, 1.4, 0.12, n, STONE_D)
    m.prism(0, 0.9, 0, 1.38, 0.07, n, STONE_L, lid_col=PAVING)
    ring = []
    for k in range(n):
        a = math.tau * k / n
        broken = 0.35 < a < 1.3
        ring.append((a, 0.16 if broken else 0.62))
    for k in range(n):
        (a, h), (b, _g) = ring[k], (math.tau * (k + 1) / n, 0)
        out = [(1.2 * math.cos(q), 1.2 * math.sin(q)) for q in (a, b)]
        ins = [(0.92 * math.cos(q), 0.92 * math.sin(q)) for q in (a, b)]
        if h < 0.5:
            h *= 0.6 + 0.9 * (k % 3) / 2
        solid(m, [ins[1], ins[0], out[0], out[1]], 0.97, h, FORT, PAVING if h > 0.5 else FORT_D)
        if not ms.FAR and h > 0.5 and k % 2 == 0:
            q = (a + b) / 2
            m.box(1.2 * math.cos(q), 1.22, 1.2 * math.sin(q), 0.13, 0.17, 0.13, DARK)
    for side, (x, z) in enumerate(((0, 1.33), (1.33, 0), (0, -1.33), (-1.33, 0))):
        arch(m, x, 0.02, z, 0.36 if side == 0 else 0.22, 0.5 if side == 0 else 0.4, side, WOOD_D if side == 0 else DARK)
    # Signal tower of the High Command Hall, with its lantern and torn flag.
    m.block(-0.32, -0.3, 0.72, 0.72, 2.25, FORT)
    m.box(-0.32, 2.18, -0.3, 0.84, 0.09, 0.84, STONE_L, bottom=True)
    for side in range(4):
        cx, cz, _l, _a, _b = m.wall_of(-0.32, -0.3, 0.72, 0.72, side)
        arch(m, cx, 1.62, cz, 0.24, 0.38, side)
    if not ms.FAR:
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.box(-0.32 + sx * 0.34, 2.25, -0.3 + sz * 0.34, 0.15, 0.15, 0.15, FORT, top=STONE_L)
    m.prism(-0.32, 2.25, -0.3, 0.22, 0.24, 8, GLASS_L)
    m.prism(-0.32, 2.49, -0.3, 0.27, 0.2, 8, COPPER, top=0.1)
    m.box(-0.32, 2.65, -0.3, 0.03, 0.6, 0.03, DARK)
    m.face([(-0.3, 3.2, -0.3), (-0.3, 2.95, -0.3), (0.1, 3.0, -0.3), (0.18, 3.14, -0.3)], GOLD)
    m.face([(0.18, 3.14, -0.3), (0.1, 3.0, -0.3), (-0.3, 2.95, -0.3), (-0.3, 3.2, -0.3)], GOLD)
    if not ms.FAR:
        m.rubble(0.95, 1.0, 0.42, 0.32, 0.2, 14, [FORT, FORT_D, STONE_D], (0.06, 0.15), heap=(FORT_D, FORT_D, STONE_D))


# --- The river ----------------------------------------------------------------------

def lock_a(m):
    c = rgb("a98f74")
    m.yard(0, 0, 1.9, 1.9, STONE)
    m.block(0, -0.05, 1.0, 1.0, 1.75, c)
    m.box(0, 0, -0.05, 1.06, 0.44, 1.06, WET)
    m.box(0, 0.8, -0.05, 1.06, 0.06, 1.06, STONE_L)
    m.hip(0, 1.75, -0.05, 1.0, 1.0, 0.42, over=0.1, courses=5, col=COPPER)
    m.windows(0, -0.05, 1.0, 1.0, 1, y=1.0, w=0.2, h=0.42, every=0.34, wall=c, frame=STONE_L)
    arch(m, 0, 0.02, 0.48, 0.32, 0.6, 0, WOOD_D)
    m.pane(0, 1.5, 0.45, 0.2, 0.2, 0, WHITE, DARK)
    # Winding gear.
    m.box(0.72, 0, 0.55, 0.3, 0.3, 0.36, STEEL)
    m.lying(0.72, 0.38, 0.55, 0.13, 0.34, 6 if ms.FAR else 10, RUST)
    m.box(-0.75, 0, 0.6, 0.12, 0.2, 0.12, DARK)


def weir_p(m):
    """Weir over some eight cells of river: towers, gates torn out by the flood."""
    c, dam = rgb("a98f74"), CONCRETE_D
    for x, whole in ((-3.5, True), (-1.75, True), (0.0, False), (1.75, True), (3.5, True)):
        h = 1.25 if whole else 0.7
        solid(m, [(x - 0.26, -0.8), (x + 0.26, -0.8), (x + 0.26, 0.6), (x, 1.0), (x - 0.26, 0.6)], -0.8, 0.8 + h, STONE if whole else STONE_D, STONE_L, 0.04)
        m.box(x, 0.0, -0.05, 0.56, 0.16, 1.5, WET)
    for x in (-3.5, 3.5):
        m.box(x, 1.25, -0.1, 0.72, 0.9, 0.95, c, WALL)
        m.hip(x, 2.15, -0.1, 0.72, 0.95, 0.36, over=0.08, courses=4, col=COPPER)
        for side in range(4):
            cx, cz, _l, _a, _b = m.wall_of(x, -0.1, 0.72, 0.95, side)
            arch(m, cx, 1.45, cz, 0.22, 0.42, side)
    # Walkway, whole on the left, hanging on the right.
    m.box(-2.6, 1.2, -0.45, 1.7, 0.08, 0.4, CONCRETE, bottom=True)
    m.at(-0.95, 1.18, -0.45, roll=-14)
    m.box(0, 0, 0, 1.5, 0.08, 0.4, CONCRETE, bottom=True)
    m.at(2.6, 1.2, -0.45, roll=0)
    m.box(0, 0, 0, 1.7, 0.08, 0.4, CONCRETE, bottom=True)
    m.at()
    # Gates: one shut, one askew, one gone, one lying in the stream.
    m.box(-2.62, -0.6, 0.1, 1.26, 1.4, 0.1, RUST)
    m.at(-0.85, -0.55, 0.18, yaw=12, roll=24)
    m.box(0, 0, 0, 1.2, 1.25, 0.1, RUST, bottom=True)
    m.at(1.2, -0.02, 1.7, yaw=-35, pitch=78)
    m.box(0, 0, 0, 1.2, 1.2, 0.1, RUST, bottom=True)
    m.at()
    if not ms.FAR:
        for x0 in (-3.0, -2.62, -2.24):
            m.box(x0, -0.5, 0.17, 0.06, 1.3, 0.05, SHEET_D)
        for a, b in (((0.0, 0.7, 0.2), (0.35, 0.95, 0.5)), ((0.1, 0.7, -0.4), (0.3, 1.0, -0.6)), ((-0.1, 0.7, 0.0), (-0.15, 1.02, 0.15))):
            m.beam(a, b, 0.03, RUST)
        for x, z, s in ((0.75, 1.0, 0.36), (0.2, 1.5, 0.28), (1.0, 0.4, 0.3), (0.5, 2.0, 0.24), (1.7, 1.6, 0.26), (-0.4, 1.4, 0.2)):
            m.at(x, -0.12, z, yaw=x * 70 + z * 40, pitch=14)
            m.box(0, 0, 0, s * 1.3, s, s, dam, top=STONE)
        m.at()


def bridge_p(m):
    """Blown bridge over some eleven cells, along x: both ends, piers between."""
    c, deck = STONE, rgb("6f6b64")
    y = 0.62
    for s in (-1, 1):
        # Abutment, one span left, its broken end hanging.
        m.box(s * 5.1, -0.9, 0, 0.9, 0.88 + y, 1.5, STONE_D)
        m.box(s * 5.37, y - 0.04, 0, 0.35, 0.06, 1.36, deck)
        m.box(s * 4.05, y - 0.14, 0, 2.3, 0.16, 1.36, c, bottom=True, top=deck)
        for z in (-0.63, 0.63):
            m.box(s * 4.35, y, z, 2.3, 0.15, 0.09, STONE_L)
        for z in (-0.72, 0.72):
            m.box(s * 5.35, y, z, 0.3, 0.55, 0.3, STONE_L)
            m.prism(s * 5.35, y + 0.55, z, 0.22, 0.2, 4, COPPER, top=0.0, turn=math.pi / 4)
        m.at(s * 2.55, y - 0.34, 0, roll=s * 22)
        m.box(0, 0, 0, 0.95, 0.15, 1.3, c, bottom=True, top=deck)
        m.at()
        if not ms.FAR:
            for z in (-0.45, -0.1, 0.3, 0.52):
                m.beam((s * 2.1, y - 0.48, z), (s * 1.8, y - 0.62 + z * 0.2, z), 0.03, RUST)
    for x, h in ((-3.0, y - 0.16), (-1.05, 0.3), (1.05, 0.12), (3.0, y - 0.16)):
        solid(m, [(x - 0.26, -0.62), (x, -0.95), (x + 0.26, -0.62), (x + 0.26, 0.62), (x, 0.95), (x - 0.26, 0.62)], -0.9, 0.9 + h, c, STONE_D, 0.05)
        m.box(x, -0.02, 0, 0.6, 0.12, 1.3, WET)
    if not ms.FAR:
        m.at(-0.1, -0.2, 0.25, yaw=25, pitch=20, roll=12)
        m.box(0, 0, 0, 1.2, 0.14, 1.0, c, top=deck)
        m.at(1.9, -0.2, -0.3, yaw=-40, roll=28)
        m.box(0, 0, 0, 0.7, 0.14, 0.8, c, top=deck)
        m.at()


# --- Town ----------------------------------------------------------------------------

def belfry_c(m):
    c = rgb("b7a689")
    m.yard(0, 0, 2.9, 2.9)
    m.block(0, -0.45, 1.25, 1.75, 1.35, c)
    m.pitched(0, 1.35, -0.45, 1.25, 1.75, 0.8, c, along="z", courses=8, col=COPPER)
    for s in (-1, 1):
        m.block(s * 0.86, -0.4, 0.5, 1.6, 0.72, c)
        m.box(s * 0.86, 0.72, -0.4, 0.54, 0.05, 1.64, COPPER_D)
        for k in range(4):
            z = -1.0 + k * 0.4
            arch(m, s * 1.11, 0.16, z, 0.15, 0.42, 1 if s > 0 else 3, GLASS_L)
            arch(m, s * 0.625, 0.86, z, 0.15, 0.36, 1 if s > 0 else 3, GLASS_L)
            if not ms.FAR:
                m.box(s * 1.15, 0, z + 0.2, 0.09, 0.62, 0.08, STONE)
    # Two towers, the northern spire lost its tip.
    for s, tall in ((-1, 1.45), (1, 0.62)):
        x, z = s * 0.52, 0.78
        m.block(x, z, 0.72, 0.72, 2.95, c)
        for y in (0.95, 1.85, 2.9):
            m.box(x, y, z, 0.79, 0.06, 0.79, STONE_L, bottom=True)
        for side in range(4):
            cx, cz, _l, _a, _b = m.wall_of(x, z, 0.72, 0.72, side)
            for off in (-0.15, 0.15):
                u, v = (off, 0) if side in (0, 2) else (0, off)
                arch(m, cx + u, 2.12, cz + v, 0.17, 0.6, side)
            if side != (1 if s < 0 else 3):
                m.pane(cx, 1.2, cz, 0.36, 0.36, side, WHITE, GOLD)
        if not ms.FAR:
            m.beam((x, 1.38, z + 0.385), (x, 1.53, z + 0.385), 0.022, DARK)
            m.beam((x, 1.38, z + 0.385), (x + 0.1, 1.33, z + 0.385), 0.022, DARK)
            for a in (-1, 1):
                for b in (-1, 1):
                    m.prism(x + a * 0.33, 2.96, z + b * 0.33, 0.08, 0.36, 4, STONE_L, top=0.0, turn=math.pi / 4)
        k = tall / 1.45
        m.prism(x, 2.96, z, 0.42, tall, 8, COPPER, top=1 - k, lid_col=DARK)
        if k > 0.9:
            m.box(x, 4.35, z, 0.03, 0.3, 0.03, GOLD)
            m.blob(x, 4.62, z, 0.07, 0.07, 0.07, [GOLD], rough=0.0)
        elif not ms.FAR:
            for a in range(4):
                t = math.tau * a / 4 + 0.4
                m.beam((x + 0.22 * math.cos(t), 3.55, z + 0.22 * math.sin(t)), (x + 0.12 * math.cos(t), 3.9 - a * 0.06, z + 0.12 * math.sin(t)), 0.035, WOOD_D)
    m.block(0, 0.95, 0.36, 0.3, 1.5, c)
    arch(m, 0, 0.02, 1.1, 0.27, 0.6, 0, WOOD_D)
    m.pane(0, 0.95, 1.1, 0.24, 0.24, 0, rgb("7d5a86"), STONE_L)


def council_c(m):
    c = rgb("d0c5ab")
    n = 14 if ms.FAR else 28
    h = 1.12
    m.yard(0, 0, 2.95, 2.95)
    m.block(0, -0.2, 2.3, 2.1, h, c)
    m.flat(0, h, -0.2, 2.3, 2.1, ROOFING, STONE_L)
    m.windows(0, -0.2, 2.3, 2.1, 2, y=0.24, w=0.19, h=0.3, every=0.36, storey=0.46, wall=c, frame=STONE_L, sides=(1, 2, 3))
    # High-water mark of the Riverbreak.
    m.box(0, 0.0, -0.2, 2.35, 0.3, 2.15, SILT, top=WET)
    m.box(0, 0.3, -0.2, 2.34, 0.025, 2.14, rgb("4f4736"))
    # Portico with the banners of the three powers.
    m.box(0, 0, 1.12, 1.9, 0.05, 0.56, STONE_L)
    m.box(0, 0.05, 1.06, 1.75, 0.05, 0.42, STONE_L)
    for k in range(6):
        x = -0.75 + k * 0.3
        m.prism(x, 0.1, 1.12, 0.06, 0.92, 6 if ms.FAR else 10, WHITE)
        if not ms.FAR:
            m.prism(x, 0.1, 1.12, 0.063, 0.2, 10, SILT, lid=False)
    m.box(0, 1.02, 1.05, 1.8, 0.12, 0.4, STONE_L, bottom=True)
    m.pitched(0, 1.14, 0.95, 1.75, 0.6, 0.0 + 0.26, STONE_L, along="z", courses=3, col=COPPER)
    for x, col, sign in ((-0.45, LEAGUE, WHITE), (0.0, FEDERATION, GOLD), (0.45, LEGION, SHEET)):
        banner(m, x, 0.3, 0.86, 0.2, 0.62, col, sign)
    # Drum and dome, one panel fallen in.
    m.prism(0, h, -0.25, 0.86, 0.42, n, c, WALL)
    m.prism(0, h + 0.42, -0.25, 0.92, 0.06, n, STONE_L)
    if not ms.FAR:
        for k in range(14):
            a = math.tau * k / 14
            m.box(0.85 * math.cos(a), h + 0.1, -0.25 + 0.85 * math.sin(a), 0.1, 0.24, 0.1, GLASS_L)
    dome(m, 0, h + 0.48, -0.25, 0.84, 0.72, COPPER, n=20, ribs=COPPER_D)
    m.prism(0, h + 1.17, -0.25, 0.17, 0.2, 8, STONE_L)
    m.prism(0, h + 1.37, -0.25, 0.19, 0.2, 8, GOLD, top=0.0)
    for x in (-1.22, 1.22):
        m.box(x, 0, 1.2, 0.24, 0.26, 0.24, STONE)
        m.prism(x, 0.26, 1.2, 0.07, 0.34, 6, COPPER_D, top=0.6)


def gearworks_c(m):
    c = rgb("95604a")
    m.yard(0.1, 1.1, 2.7, 0.7, YARD)
    m.block(0.25, -0.35, 2.3, 2.1, 0.95, c)
    m.saw(0.25, 0.95, -0.35, 2.3, 2.1, 5, 0.32, c)
    m.windows(0.25, -0.35, 2.3, 2.1, 1, y=0.3, w=0.3, h=0.42, every=0.42, col=GLASS_L, frame=STEEL, wall=c, sides=(1, 2, 3))
    # Front with the emblem of the works: a cog as high as the hall.
    m.block(0.25, 0.78, 1.5, 0.24, 1.35, c)
    m.box(0.25, 1.35, 0.78, 1.58, 0.07, 0.32, STONE_L, bottom=True)
    gear(m, 0.25, 0.98, 0.9, 0.52, 0.09, GOLD, teeth=8 if ms.FAR else 12)
    m.shutter(-0.2, 0.9, 0.36, 0.42)
    m.shutter(0.7, 0.9, 0.36, 0.42)
    for z in (-1.1, -0.55, 0.0):
        m.stack(-1.18, z, 0.17, 3.0, BRICK, STONE_L)
    m.block(-1.18, 0.62, 0.52, 0.6, 0.6, c)
    m.flat(-1.18, 0.6, 0.62, 0.52, 0.6)
    m.pipe((-1.1, 0.5, 0.4), (-1.18, 0.5, 0.1), 0.12, SHEET_D)
    if not ms.FAR:
        for x, r in ((-0.55, 0.15), (-0.2, 0.12), (1.0, 0.16)):
            m.lying(x, r + 0.03, 1.2, r, 0.08, 12, RUST, SHEET_D)
        for k in range(4):
            m.box(0.45, 0.02 + k * 0.05, 1.22, 0.6 - k * 0.1, 0.045, 0.12, SHEET_D)


def terminus_c(m):
    c = rgb("bd9a72")
    glass, rib = rgb("7f9aa3"), rgb("4d5a56")
    # Head building.
    m.block(0, -1.12, 2.85, 0.6, 1.0, c)
    m.flat(0, 1.0, -1.12, 2.85, 0.6, ROOFING, STONE_L)
    m.windows(0, -1.12, 2.85, 0.6, 2, y=0.2, w=0.17, h=0.26, every=0.32, storey=0.44, wall=c, frame=STONE_L, sides=(1, 2, 3))
    m.block(1.12, -1.1, 0.5, 0.64, 1.95, c)
    m.hip(1.12, 1.95, -1.1, 0.5, 0.64, 0.42, over=0.07, courses=4, col=COPPER)
    for side in range(4):
        cx, cz, _l, _a, _b = m.wall_of(1.12, -1.1, 0.5, 0.64, side)
        m.pane(cx, 1.52, cz, 0.28, 0.28, side, WHITE, DARK)
    # Train shed: a barrel of glass over three tracks, some panes gone.
    m.yard(0, 0.33, 2.9, 2.25, YARD)
    r, z0, z1 = 1.2, -0.8, 1.05
    n = 6 if ms.FAR else 12
    pts = [(-r * math.cos(math.pi * k / n), 0.35 + 0.85 * math.sin(math.pi * k / n)) for k in range(n + 1)]
    bays = 1 if ms.FAR else 5
    for b in range(bays):
        a0, a1 = z0 + (z1 - z0) * b / bays, z0 + (z1 - z0) * (b + 1) / bays
        for k in range(n):
            if not ms.FAR and (b * 7 + k * 5) % 11 in (0, 4) or (not ms.FAR and b == 4 and 4 <= k <= 7):
                continue
            (x0, y0), (x1, y1) = pts[k], pts[k + 1]
            q = [(x0, y0, a1), (x1, y1, a1), (x1, y1, a0), (x0, y0, a0)]
            m.face(q, glass, jit=0.12)
            m.face(q[::-1], glass, jit=0.05)
    if not ms.FAR:
        for b in range(bays + 1):
            z = z0 + (z1 - z0) * b / bays
            for p, q in zip(pts, pts[1:]):
                m.beam((p[0], p[1], z), (q[0], q[1], z), 0.05, rib)
        for k in range(0, n + 1, 3):
            m.beam((pts[k][0], pts[k][1], z0), (pts[k][0], pts[k][1], z1), 0.035, rib)
    for s in (-1, 1):
        m.box(s * r, 0, (z0 + z1) / 2, 0.09, 0.36, z1 - z0, c, WALL)
    for x in (-0.42, 0.42):
        m.box(x, 0, 0.3, 0.24, 0.08, 2.0, CONCRETE)
    if not ms.FAR:
        for x in (-0.8, 0.0, 0.8):
            for s in (-0.07, 0.07):
                m.box(x + s, 0.02, 0.4, 0.02, 0.03, 2.1, RUST)
    # The train that never left: engine out in the open, carriages behind.
    keep = m.m.copy()
    m.at(0, 0, 0, yaw=90)
    m.lying(-1.13, 0.27, 0.0, 0.11, 0.5, 7 if ms.FAR else 12, rgb("3b4440"))
    m.m = keep
    m.box(0, 0.06, 1.12, 0.2, 0.09, 0.66, RUST)
    m.box(0, 0.12, 0.78, 0.25, 0.34, 0.2, rgb("3b4440"), top=SHEET_D)
    m.prism(0, 0.36, 1.3, 0.04, 0.16, 8, DARK, top=1.3)
    for z in (0.35, -0.2):
        m.box(0, 0.08, z, 0.25, 0.32, 0.5, rgb("5d6b52"), top=SHEET_D)


def observatory_c(m):
    c = rgb("cfcbbd")
    n = 12 if ms.FAR else 24
    m.yard(0, 0, 2.9, 2.9, GRASS)
    m.yard(0, 0.6, 0.6, 1.6)
    # Main drum with the slit dome, a wing and a small dome beside it.
    m.stands_on(0, 0, 2.6, 2.6)
    m.prism(-0.3, 0, -0.35, 0.86, 0.95, n, c, WALL)
    m.prism(-0.3, 0, -0.35, 0.89, 0.1, n, STONE_D)
    m.prism(-0.3, 0.95, -0.35, 0.92, 0.07, n, STONE_L)
    dome(m, -0.3, 1.02, -0.35, 0.84, 0.8, rgb("8fa3ab"), n=24, rings=6, ribs=SHEET_D)
    # Slit, and the telescope looking out to the south.
    for k in range(5):
        a0, a1 = math.pi * (0.10 + k * 0.08), math.pi * (0.10 + (k + 1) * 0.08)
        q = [(-0.3 + s * 0.13, 1.02 + 0.815 * math.sin(a), -0.35 + 0.855 * math.cos(a)) for s, a in ((-1, a0), (1, a0), (1, a1), (-1, a1))]
        m.face(q, DARK, jit=0)
    m.pipe((-0.3, 1.45, -0.15), (-0.3, 1.95, 0.55), 0.15, WHITE)
    m.pipe((-0.3, 1.9, 0.48), (-0.3, 2.0, 0.62), 0.19, GOLD)
    if not ms.FAR:
        for k in range(12):
            a = math.tau * (k + 0.5) / 12
            m.box(-0.3 + 0.85 * math.cos(a), 0.36, -0.35 + 0.85 * math.sin(a), 0.12, 0.34, 0.12, mb.GLASS)
    m.block(0.72, -0.5, 1.0, 0.62, 0.62, c)
    m.flat(0.72, 0.62, -0.5, 1.0, 0.62, ROOFING, STONE_L)
    m.windows(0.72, -0.5, 1.0, 0.62, 1, y=0.18, w=0.16, h=0.28, wall=c, frame=STONE_L, sides=(0, 1, 2))
    m.prism(1.0, 0, 0.55, 0.36, 0.6, n, c, WALL)
    dome(m, 1.0, 0.6, 0.55, 0.36, 0.34, COPPER, n=16, rings=4)
    m.block(-0.3, 0.55, 0.42, 0.24, 0.62, c)
    arch(m, -0.3, 0.02, 0.67, 0.22, 0.46, 0, WOOD_D)
    # Armillary sphere: the star ring of the Polaris League.
    m.prism(-0.75, 0, 1.0, 0.16, 0.2, 8, STONE)
    if not ms.FAR:
        for tilt in (0.0, 0.9, 1.8):
            ring = [(-0.75 + 0.26 * math.cos(t) * math.cos(tilt), 0.48 + 0.26 * math.sin(t), 1.0 + 0.26 * math.cos(t) * math.sin(tilt)) for t in (math.tau * k / 14 for k in range(15))]
            for p, q in zip(ring, ring[1:]):
                m.beam(p, q, 0.022, GOLD)
    for x, z in ((-1.15, 0.4), (0.4, 1.15), (1.2, 1.15), (1.2, -1.15)):
        m.tree(x, z, 0.16, 0.52)


MODELS = (keep_c, bastion_c, rampart_b, gate_b, lock_a, weir_p, belfry_c, council_c, bridge_p, gearworks_c, terminus_c, observatory_c)


def build(make, seed, far):
    ms.FAR = far
    name = make.__name__
    m = mb.Big(name + ("_lod" if far else ""), seed, name[-1])
    make(m)
    if m.size != "p":
        m.foundation()
    ms.FAR = False
    return m


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = {}
    for k, make in enumerate(MODELS):
        for far in (False, True):
            m = build(make, 900 + k, far)
            gx, gz = mb.GROUND[m.size]
            out = max(max(abs(p.x) - gx / 2, abs(p.y) - gz / 2) for p in m.v)
            o = m.make()
            obs[o.name] = o
            print("MODEL %-18s %.1f high, %.2f inside its ground, %5d tris" % (o.name, max(p.z for p in m.v), -out, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    print("wrote", OUT, OUT.stat().st_size // 1024, "KB")
    # A folder for pictures, and which of them (all).
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args:
        pictures(obs, Path(args[0]), args[1:])


def fort():
    """The fort as maps/heyi lays it out: (model, x, z, quarter turn), cells."""
    out = [("keep_c", 4, -6, 0), ("bastion_c", 9, 9, 0), ("bastion_c", 9, -9, 1), ("bastion_c", -9, -9, 2), ("bastion_c", -9, 9, 3)]
    for u, name in ((-6, "rampart_b"), (-3, "gate_b"), (3, "gate_b"), (6, "rampart_b")):
        out += [(name, u, 9.5, 0), (name, u, -9.5, 2), (name, -9.5, u, 3)]
        out.append(("rampart_b", 9.5, u, 1))
    out.append(("rampart_b", 9.5, 0, 1))
    return out


def pictures(obs, folder, only):
    sc = bpy.context.scene
    paint = bpy.data.materials.new("paint")
    paint.use_nodes = True
    nt = paint.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    at = nt.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Col"
    g = nt.nodes.new("ShaderNodeGamma")
    g.inputs["Gamma"].default_value = 2.2
    nt.links.new(at.outputs["Color"], g.inputs["Color"])
    nt.links.new(g.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    for o in obs.values():
        o.data.materials.append(paint)
        o.hide_render = True

    def ground(name, col):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*(c ** 2.2 for c in col), 1)
        b.inputs["Roughness"].default_value = 1.0
        me = bpy.data.meshes.new(name)
        me.from_pydata([(-60, -60, -0.01), (60, -60, -0.01), (60, 60, -0.01), (-60, 60, -0.01)], [], [(0, 1, 2, 3)])
        me.materials.append(mat)
        o = bpy.data.objects.new(name, me)
        sc.collection.objects.link(o)
        return o

    land, water = ground("land", rgb("87925f")), ground("water", rgb("557a86"))
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 3.6
    sun.rotation_euler = (math.radians(42), math.radians(-28), math.radians(15))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.65, 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.view_settings.view_transform = "Standard"
    scenes = [("a_fort", fort(), 30, land, 0.5), ("a_keep", [("keep_c", 0, 0, 0)], 4.6, land, 1.0),
              ("b_lock", [("weir_p", 0, 0, 0)], 9.6, water, 0.5), ("b_tower", [("lock_a", 0, 0, 0)], 3.6, land, 0.9),
              ("c_belfry", [("belfry_c", 0, 0, 0)], 6.2, land, 1.7), ("d_council", [("council_c", 0, 0, 0)], 4.6, land, 0.8),
              ("e_bridge", [("bridge_p", 0, 0, 0)], 12.4, water, 0.0), ("f_gearworks", [("gearworks_c", 0, 0, 0)], 5.2, land, 1.0),
              ("g_station", [("terminus_c", 0, 0, 0)], 4.6, land, 0.6), ("h_observatory", [("observatory_c", 0, 0, 0)], 4.6, land, 0.7)]
    for name, things, wide, base, up in scenes:
        if only and name not in only:
            continue
        land.hide_render, water.hide_render = base is not land, base is not water
        copies = []
        for model, x, z, quarter in things:
            o = obs[model].copy()
            kx, ky, kz = mb.LAID[model[-1]]
            o.scale = (kx, kz, ky)
            o.rotation_euler = (0, 0, quarter * math.pi / 2)
            o.location = (x, -z, 0)
            o.hide_render = False
            sc.collection.objects.link(o)
            copies.append(o)
        tilt, turn = math.radians(52), math.radians(28)
        cam.data.ortho_scale = wide
        cam.rotation_euler = (tilt, 0, turn)
        d = 40
        cam.location = (d * math.sin(tilt) * math.sin(turn), -d * math.sin(tilt) * math.cos(turn), d * math.cos(tilt) + up)
        sc.render.resolution_x, sc.render.resolution_y = 1000, 750
        sc.render.filepath = str(folder / f"{name}.png")
        bpy.ops.render.render(write_still=True)
        for o in copies:
            bpy.data.objects.remove(o)


if __name__ == "__main__":
    main()
