"""Builds the landmarks of 合議城 (maps/heyi) in Blender and writes
art/models/landmarks.glb: the old command fort (keep, bastion, rampart, gate),
the lock's tower and broken weir, the great clock tower, the council hall, the
blown bridge, the gear works
(two halves), the grand station and the observatory.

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
import detail as dt
from make_buildings import on_wall, FLOOR, GLASS_L, GRASS, PAVING, ROOFING, SHEET, SHEET_D, STEEL, TAR, WHITE, YARD, blend, rgb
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


def clock(m, x, y, z, r, side, hands=(300, 60), glass=WHITE):
    """Round clock face, its middle at y; hands in degrees from the top."""
    at = on_wall(x, z, side)
    n = 12 if ms.FAR else 28
    for q, o, c in ((r, 0.02, STONE_L), (r * 0.9, 0.028, GOLD), (r * 0.84, 0.036, glass)):
        m.face([at(q * math.cos(math.tau * k / n), y + q * math.sin(math.tau * k / n), o) for k in range(n)], c, jit=0.0)
    if ms.FAR:
        return

    def bar(deg, a, b, w):
        t = math.radians(90 - deg)
        dx, dy = math.cos(t), math.sin(t)
        m.face([at(q * dx + e * dy, y + q * dy - e * dx, 0.046) for q, e in ((a, w), (b, w), (b, -w), (a, -w))], DARK, jit=0.0)

    for k in range(12):
        bar(k * 30, r * 0.64, r * 0.78, r * (0.05 if k % 3 == 0 else 0.025))
    bar(hands[0], -r * 0.12, r * 0.42, r * 0.05)
    bar(hands[1], -r * 0.15, r * 0.68, r * 0.035)


def cog(m, x, y, z, r, side, col, teeth=16, t=0.1, hole=0.7, inside=None, spokes=6):
    """Cog wheel standing off a wall: a ring of teeth, open in the middle but
    for its spokes, `inside` behind them."""
    at = on_wall(x, z, side)
    teeth = teeth // 2 if ms.FAR else teeth
    n = teeth * 4
    rim = [(r if k % 4 in (0, 1) else r * 0.86) for k in range(n)]
    way = [(math.cos(math.tau * k / n), math.sin(math.tau * k / n)) for k in range(n)]
    dark = blend(col, DARK, 0.4)
    if inside:
        m.face([at(r * (hole + 0.02) * a, y + r * (hole + 0.02) * b, 0.012) for a, b in way], inside, jit=0.02)
    for k in range(n):
        w = (k + 1) % n
        (a, b), (c, d) = way[k], way[w]
        q0, q1, h = rim[k], rim[w], r * hole
        m.face([at(h * a, y + h * b, t), at(q0 * a, y + q0 * b, t), at(q1 * c, y + q1 * d, t), at(h * c, y + h * d, t)], col, jit=0.02)
        m.face([at(q0 * a, y + q0 * b, t), at(q0 * a, y + q0 * b, 0.0), at(q1 * c, y + q1 * d, 0.0), at(q1 * c, y + q1 * d, t)], dark, jit=0.02)
        m.face([at(h * c, y + h * d, t), at(h * c, y + h * d, 0.0), at(h * a, y + h * b, 0.0), at(h * a, y + h * b, t)], dark, jit=0.02)
    for k in range(spokes):
        a = math.tau * (k + 0.5) / spokes
        dx, dy = math.cos(a), math.sin(a)
        e = r * 0.055
        m.face([at(q * dx + f * dy, y + q * dy - f * dx, t * 0.7) for q, f in ((0, e), (h, e), (h, -e), (0, -e))], col, jit=0.02)
    m.face([at(r * 0.2 * math.cos(math.tau * k / 12), y + r * 0.2 * math.sin(math.tau * k / 12), t * 1.1) for k in range(12)], dark, jit=0.0)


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


def bank(m, x0, x1, top, foot, n=12, rows=4):
    """Grass slope falling north, (height, z) at its top and foot."""
    n, rows = (1, 1) if ms.FAR else (n, rows)
    for k in range(n):
        for r in range(rows):
            a, b = x0 + (x1 - x0) * k / n, x0 + (x1 - x0) * (k + 1) / n
            (y0, z0), (y1, z1) = [tuple(p + (q - p) * t / rows for p, q in zip(top, foot)) for t in (r, r + 1)]
            m.face([(a, y0, z0), (b, y0, z0), (b, y1, z1), (a, y1, z1)], dt.TURF[0], jit=0.05)


def turf(m, y, n=9):
    """Grass in small patches over the flat top of the bastion."""
    if ms.FAR:
        return
    step = 3.0 / n
    m.casts = False
    for i in range(n):
        for j in range(n):
            x, z = -1.5 + i * step, -1.5 + j * step
            # Clear of the cut corner in the north-west.
            if x + z > -1.75:
                m.face([(x, y, z + step), (x + step, y, z + step), (x + step, y, z), (x, y, z)], dt.TURF[0], jit=0.05)
    m.casts = True


def rampart_b(m):
    # Brick outside, the walk on top, an earth bank with grass behind.
    m.stands_on(0, 0, 3.0, 2.0)
    solid(m, [(-1.5, 0.0), (1.5, 0.0), (1.5, 0.95), (-1.5, 0.95)], 0, WALL_H, FORT, PAVING)
    m.box(0, 0, 0.97, 3.0, 0.12, 0.06, STONE_D)
    m.box(0, WALL_H - 0.12, 0.96, 3.0, 0.06, 0.05, STONE_L)
    merlons(m, -1.5, 1.5, 0.86, WALL_H, gaps=(5,))
    bank(m, -1.5, 1.5, (WALL_H - 0.02, 0.0), (0.02, -0.97))
    dt.bricks(m, 0, 0.475, 3.0, 0.95, WALL_H - 0.1, FORT, sides=(0,), thick=16)
    for x in (-0.5, 0.5):
        dt.lamp(m, x, 0.5, 0.95)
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
        dt.quoins(m, s * 1.05, 0.37, 0.8, 1.2, 1.26, y=0.13)
        dt.bricks(m, s * 1.05, 0.37, 0.8, 1.2, 1.25, FORT, y=0.13, thick=12)
        dt.crates(m, (s * 1.2, 0.0), (s * 1.02, 0.02), y=1.36)
        dt.barrels(m, (s * 0.85, 0.72), y=1.36)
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
    turf(m, WALL_H + 0.004)
    dt.bricks(m, 0, 0, 2.94, 2.94, WALL_H - 0.12, FORT, y=0.13, sides=(0, 1), thick=14)
    for x, z in ((-0.9, 0.6), (0.7, -0.9), (-0.2, 0.9)):
        dt.bush(m, x, z, 0.08, WALL_H)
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
        arch(m, x, 0.02, z, 0.34 if side == 0 else 0.2, 0.44 if side == 0 else 0.34, side, WOOD_D if side == 0 else DARK)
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
    m.hip(0, 1.75, -0.05, 1.0, 1.0, 0.42, over=0.1, courses=5, col=COPPER, part=PLAIN)
    m.windows(0, -0.05, 1.0, 1.0, 1, y=1.0, w=0.2, h=0.42, every=0.34, wall=c, frame=STONE_L)
    arch(m, 0, 0.44, 0.48, 0.2, 0.34, 0, WOOD_D)
    for k in range(4):
        m.box(0, 0, 0.56 + k * 0.08, 0.34, 0.44 - k * 0.11, 0.08, STONE_L)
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
        m.hip(x, 2.15, -0.1, 0.72, 0.95, 0.36, over=0.08, courses=4, col=COPPER, part=PLAIN)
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
    """The great clock tower, 41 m: arcades, shaft, clocks, an open bell stage."""
    c, d = rgb("b7a689"), rgb("a08e70")
    m.yard(0, 0, 2.9, 2.9)
    # Arcaded foot with a copper skirt.
    m.block(0, 0, 2.1, 2.1, 0.92, c)
    m.box(0, 0.88, 0, 2.22, 0.08, 2.22, STONE_L, bottom=True)
    m.prism(0, 0.96, 0, 1.08 * math.sqrt(2), 0.34, 4, COPPER, top=0.5, turn=math.pi / 4, lid=False)
    for side in range(4):
        cx, cz, _l, _a, _b = m.wall_of(0, 0, 2.1, 2.1, side)
        at = on_wall(cx, cz, side)
        for u in (-0.62, 0.0, 0.62):
            x, _y, z = at(u, 0, 0)
            arch(m, x, 0.02, z, 0.34, 0.62 if u else 0.7, side, WOOD_D if side == 0 and u == 0 else DARK)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(sx * 1.03, 0, sz * 1.03, 0.26, 1.08, 0.26, d, WALL, top=STONE_L)
            m.prism(sx * 1.03, 1.08, sz * 1.03, 0.17, 0.42, 4, COPPER, top=0.0, turn=math.pi / 4)
    # Shaft: pilasters at the corners, tall slits between them.
    m.block(0, 0, 1.1, 1.1, 1.85, c, y=1.05)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(sx * 0.5, 1.05, sz * 0.5, 0.2, 1.85, 0.2, d, WALL)
    for side in range(4):
        cx, cz, _l, _a, _b = m.wall_of(0, 0, 1.1, 1.1, side)
        at = on_wall(cx, cz, side)
        for u in (-0.17, 0.17):
            x, _y, z = at(u, 0, 0)
            arch(m, x, 1.5, z, 0.13, 1.1, side, GLASS_L)
    m.box(0, 2.0, 0, 1.24, 0.05, 1.24, STONE_L, bottom=True)
    # Clocks to the four winds, stopped at the hour of the Riverbreak; the
    # eastern one has lost its glass.
    m.box(0, 2.88, 0, 1.36, 0.1, 1.36, STONE_L, bottom=True)
    m.block(0, 0, 1.26, 1.26, 1.04, c, y=2.98)
    for side in range(4):
        cx, cz, _l, _a, _b = m.wall_of(0, 0, 1.26, 1.26, side)
        clock(m, cx, 3.5, cz, 0.47, side, glass=rgb("4d4a44") if side == 1 else WHITE)
    m.box(0, 4.0, 0, 1.42, 0.09, 1.42, STONE_L, bottom=True)
    # Bell stage: four piers, the great bell between them.
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(sx * 0.46, 4.09, sz * 0.46, 0.22, 0.62, 0.22, c, WALL)
            m.prism(sx * 0.62, 4.09, sz * 0.62, 0.09, 0.4, 4, STONE_L, top=0.0, turn=math.pi / 4)
    m.box(0, 4.09, 0, 0.95, 0.02, 0.95, DARK)
    m.prism(0, 4.2, 0, 0.3, 0.3, 8 if ms.FAR else 14, GOLD, top=0.6, lid_col=GOLD)
    m.prism(0, 4.5, 0, 0.18, 0.12, 8 if ms.FAR else 14, GOLD, top=0.5, lid_col=GOLD)
    m.box(0, 4.6, 0, 0.9, 0.07, 0.08, WOOD_D)
    # Roof in two flights with a lantern between.
    m.box(0, 4.71, 0, 1.24, 0.07, 1.24, STONE_L, bottom=True)
    m.prism(0, 4.78, 0, 0.64 * math.sqrt(2), 0.48, 4, COPPER, top=0.42, turn=math.pi / 4)
    m.prism(0, 5.26, 0, 0.24, 0.2, 8, GLASS_L)
    m.prism(0, 5.46, 0, 0.32, 0.62, 8, COPPER, top=0.06)
    m.box(0, 6.05, 0, 0.03, 0.22, 0.03, GOLD)
    m.blob(0, 6.3, 0, 0.07, 0.07, 0.07, [GOLD], rough=0.0)
    # Scaffold where the masons left off.
    if not ms.FAR:
        for y in (1.75, 2.45):
            m.box(0.78, y, 0, 0.3, 0.03, 1.1, WOOD, bottom=True)
        for z in (-0.52, 0.0, 0.52):
            m.pipe((0.9, 1.0, z), (0.9, 2.85, z), 0.035, WOOD_D)
        m.pipe((0.9, 1.78, -0.52), (0.9, 2.45, 0.0), 0.028, WOOD_D)
        m.pipe((0.9, 1.78, 0.52), (0.9, 2.45, 0.0), 0.028, WOOD_D)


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
    m.pitched(0, 1.14, 0.95, 1.75, 0.6, 0.0 + 0.26, STONE_L, along="z", courses=3, col=COPPER, part=PLAIN)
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


IRON = rgb("55534e")
BRONZE = rgb("94733f")
WORKS = rgb("8c5a46")


def gearhall_c(m):
    """The gear works, west half: the assembly hall. A cog is the window of its
    gable; east of it stands gearpower_c, wall to wall."""
    m.yard(0, 1.3, 2.95, 0.35, YARD)
    w, z0, z1, eave, rise = 2.3, -1.33, 1.1, 1.05, 0.95
    x0, zm, long = -0.2, (z0 + z1) / 2, z1 - z0
    m.block(x0, zm, w, long, eave, WORKS)
    m.gable(x0, eave, zm, w, long, rise, over=0.07, courses=3, wall=WORKS, along="z", part=PLAIN, col=SHEET_D)
    # Ridge light over the whole hall.
    m.box(x0, eave + rise - 0.1, zm, 0.5, 0.3, long - 0.4, GLASS_L, top=SHEET_D)
    m.windows(x0, zm, w, long, 1, y=0.3, w=0.3, h=0.52, every=0.46, col=GLASS_L, frame=STEEL, wall=WORKS, sides=(2, 3))
    for k in range(5):
        m.box(x0 - w / 2 - 0.04, 0, z0 + 0.15 + k * 0.55, 0.1, 0.98, 0.13, BRICK_D, WALL)
    # The front: piers, the cog, the great door with a crane rail through it.
    for x in (-1.1, 1.1):
        m.box(x0 + x, 0, z1 + 0.02, 0.24, 1.3, 0.16, BRICK_D, WALL, top=STONE_L)
    m.box(x0, 0.68, z1 + 0.03, 1.95, 0.06, 0.08, STONE_L)
    cog(m, x0, 1.2, z1, 0.47, 0, BRONZE, teeth=16, t=0.11, hole=0.72, inside=GLASS_L)
    m.shutter(x0, z1, 0.95, 0.6)
    if not ms.FAR:
        # Finished wheels waiting for a train that does not run.
        for x, r in ((-1.2, 0.17), (0.62, 0.2), (0.95, 0.15)):
            m.lying(x, r + 0.02, 1.34, r, 0.08, 14, RUST, IRON)


def gearpower_c(m):
    """East half: the power house, its engine's wheels on the front, two stacks."""
    m.yard(0, 1.3, 2.95, 0.35, YARD)
    m.block(-0.35, -0.1, 2.2, 2.2, 1.0, WORKS)
    m.saw(-0.35, 1.0, -0.1, 2.2, 2.2, 4, 0.36, WORKS)
    m.windows(-0.35, -0.1, 2.2, 2.2, 1, y=0.3, w=0.3, h=0.52, every=0.46, col=GLASS_L, frame=STEEL, wall=WORKS, sides=(1, 2))
    # Front wall up to hide the roof, two wheels in mesh on it.
    m.block(-0.35, 1.02, 2.2, 0.16, 1.42, WORKS)
    m.box(-0.35, 1.42, 1.02, 2.28, 0.07, 0.24, STONE_L, bottom=True)
    cog(m, -0.72, 0.8, 1.1, 0.5, 0, IRON, teeth=16, t=0.12, hole=0.7, inside=DARK)
    cog(m, 0.1, 1.02, 1.1, 0.33, 0, BRONZE, teeth=11, t=0.12, hole=0.62, inside=DARK, spokes=5)
    m.door(0.45, 1.1, 0.17, 0.32, 0)
    # Stacks on one plinth, flue from the boilers, coal bunker.
    m.box(1.12, 0, -0.75, 0.56, 0.42, 1.25, BRICK_D, WALL, top=STONE_L)
    for z, h in ((-1.08, 3.7), (-0.45, 3.35)):
        m.stack(1.12, z, 0.2, h, BRICK, STONE_L, y=0.42)
    m.pipe((0.7, 0.75, -0.1), (1.12, 0.6, -0.4), 0.16, SHEET_D)
    m.tank(1.12, 0.55, 0.24, 0.95, SHEET, dome=0.1)
    if not ms.FAR:
        m.rubble(1.1, 1.2, 0.3, 0.22, 0.2, 6, [DARK, IRON], (0.04, 0.08), heap=(DARK, DARK, IRON))


def terminus_c(m):
    c = rgb("bd9a72")
    glass, rib = rgb("7f9aa3"), rgb("4d5a56")
    # Head building.
    m.block(0, -1.12, 2.85, 0.6, 1.0, c)
    m.flat(0, 1.0, -1.12, 2.85, 0.6, ROOFING, STONE_L)
    m.windows(0, -1.12, 2.85, 0.6, 2, y=0.2, w=0.17, h=0.26, every=0.32, storey=0.44, wall=c, frame=STONE_L, sides=(1, 2, 3))
    m.block(1.12, -1.1, 0.5, 0.64, 1.95, c)
    m.hip(1.12, 1.95, -1.1, 0.5, 0.64, 0.42, over=0.07, courses=4, col=COPPER, part=PLAIN)
    for side in range(4):
        cx, cz, _l, _a, _b = m.wall_of(1.12, -1.1, 0.5, 0.64, side)
        clock(m, cx, 1.68, cz, 0.19, side)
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
    # Two tracks, a platform between them and one on either side.
    for x, w in ((-1.0, 0.24), (0.0, 0.34), (1.0, 0.24)):
        m.box(x, 0, 0.2, w, 0.12, 1.9, CONCRETE)
    if not ms.FAR:
        for x in (-0.5, 0.5):
            for e in (-0.11, 0.11):
                m.box(x + e, 0.02, 0.35, 0.025, 0.03, 2.2, RUST)
    # The train that never left: engine out in the open, carriages behind.
    black, green = rgb("3b4440"), rgb("5d6b52")
    keep = m.m.copy()
    m.at(0.5, 0, 0, yaw=90)
    m.lying(-1.0, 0.4, 0.0, 0.165, 0.8, 8 if ms.FAR else 14, black)
    m.m = keep
    m.box(0.5, 0.07, 0.95, 0.36, 0.14, 0.98, RUST)
    m.box(0.5, 0.14, 0.52, 0.42, 0.5, 0.26, black, top=SHEET_D)
    m.prism(0.5, 0.54, 1.28, 0.055, 0.14, 8, DARK, top=1.3)
    m.prism(0.5, 0.54, 0.95, 0.07, 0.07, 8, BRONZE, top=0.6)
    for z in (0.0, -0.62):
        m.box(0.5, 0.1, z - 0.02 if z else z, 0.42, 0.46, 0.58, green, top=SHEET_D)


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
    arch(m, -0.3, 0.02, 0.67, 0.2, 0.36, 0, WOOD_D)
    # Armillary sphere: the star ring of the Polaris League.
    m.prism(-0.75, 0, 1.0, 0.16, 0.2, 8, STONE)
    if not ms.FAR:
        for tilt in (0.0, 0.9, 1.8):
            ring = [(-0.75 + 0.26 * math.cos(t) * math.cos(tilt), 0.48 + 0.26 * math.sin(t), 1.0 + 0.26 * math.cos(t) * math.sin(tilt)) for t in (math.tau * k / 14 for k in range(15))]
            for p, q in zip(ring, ring[1:]):
                m.beam(p, q, 0.022, GOLD)
    for x, z in ((-1.15, 0.4), (0.4, 1.15), (1.2, 1.15), (1.2, -1.15)):
        m.tree(x, z, 0.16, 0.52)


MODELS = (keep_c, bastion_c, rampart_b, gate_b, lock_a, weir_p, belfry_c, council_c, bridge_p, gearhall_c, gearpower_c, terminus_c, observatory_c)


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
              ("c_belfry", [("belfry_c", 0, 0, 0)], 8.2, land, 2.6), ("d_council", [("council_c", 0, 0, 0)], 4.6, land, 0.8),
              ("e_bridge", [("bridge_p", 0, 0, 0)], 12.4, water, 0.0), ("f_gearworks", [("gearhall_c", -1.5, 0, 0), ("gearpower_c", 1.5, 0, 0)], 8.2, land, 1.1),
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
