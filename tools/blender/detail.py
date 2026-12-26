"""Small things that make a building look lived in: bricks of another shade,
corner stones, gutters, dormers, roof gear, barrels and crates. For the models
close up only; every part here is left out of the _lod models.
"""
import math

import make_scenery as ms
from make_buildings import GLASS_L, PAVING, SHEET, SHEET_D, STEEL, WHITE, blend, on_wall, rgb
from make_scenery import BRICK_D, CONCRETE_D, DARK, GLASS, LEAF, LEAF_A, LEAF_B, LEAF_C, ROOF_D, STONE, STONE_D, STONE_L, WOOD, WOOD_D, WOOD_L

TURF = (rgb("7d8452"), rgb("8a8c5a"), rgb("6d7548"))
SACK = rgb("b3a07c")
LAMP = rgb("e8d9a0")


def near(part):
    """Leaves the part out of the plain model for the camera far away, and its
    shade off the walls round it."""
    def put(m, *args, **kw):
        if ms.FAR:
            return
        keep, m.casts = m.casts, False
        part(m, *args, **kw)
        m.casts = keep
    return put


@near
def bricks(m, x, z, lx, lz, h, col, y=0.08, sides=(0, 1, 2, 3), thick=9.0, w=0.09, t=0.032):
    """Single bricks or stones lighter and darker than the wall round them."""
    for side in sides:
        cx, cz, length, ux, uz = m.wall_of(x, z, lx, lz, side)
        at = on_wall(cx, cz, side)
        for _ in range(round(length * h * thick)):
            u = m.rng.uniform(-length / 2 + w, length / 2 - w)
            v = y + t * 1.3 * round(m.rng.uniform(0, max(0.0, h - y - 0.12)) / (t * 1.3))
            c = blend(col, m.rng.choice((DARK, WHITE, STONE_L)), m.rng.uniform(0.1, 0.24))
            m.face([at(u + a, v + b, 0.007) for a, b in ((-w / 2, 0), (w / 2, 0), (w / 2, t), (-w / 2, t))], c, jit=0.0)


@near
def quoins(m, x, z, lx, lz, h, col=STONE_L, y=0.08, s=0.1):
    """Corner stones, long and short in turn."""
    n = max(1, round((h - y) / (s * 1.25)))
    step = (h - y) / n
    for a in (-1, 1):
        for b in (-1, 1):
            for k in range(n):
                p, q = (s * 1.3, s * 0.75) if k % 2 else (s * 0.75, s * 1.3)
                m.box(x + a * (lx / 2 - p / 2 + 0.012), y + k * step, z + b * (lz / 2 - q / 2 + 0.012), p, step * 0.88, q, col, jit=0.06)


@near
def ledge(m, x, z, lx, lz, y, col=STONE_L, out=0.03, h=0.035):
    m.box(x, y, z, lx + 2 * out, h, lz + 2 * out, col, bottom=True, jit=0.02)


@near
def pilasters(m, x, z, lx, lz, h, col, n, side=0, y=0.0, w=0.075):
    cx, cz, length, ux, uz = m.wall_of(x, z, lx, lz, side)
    for k in range(n + 1):
        u = (k / n - 0.5) * (length - w)
        m.box(cx + ux * u, y, cz + uz * u, w if ux else 0.06, h, 0.06 if ux else w, col, jit=0.03)


@near
def drain(m, x, z, lx, lz, h, sides=(0, 2), col=SHEET_D):
    """Gutters under the eaves and a pipe down at one end of each."""
    for side in sides:
        s = 1 if side in (0, 1) else -1
        if side in (0, 2):
            m.box(x, h - 0.03, z + s * (lz / 2 + 0.045), lx + 0.08, 0.03, 0.04, col, bottom=True)
            m.box(x + s * (lx / 2 - 0.05), 0.03, z + s * (lz / 2 + 0.02), 0.028, h - 0.04, 0.028, col)
        else:
            m.box(x + s * (lx / 2 + 0.045), h - 0.03, z, 0.04, 0.03, lz + 0.08, col, bottom=True)
            m.box(x + s * (lx / 2 + 0.02), 0.03, z - s * (lz / 2 - 0.05), 0.028, h - 0.04, 0.028, col)


def on_roof(h, z, lz, rise, t, s=1):
    """Height and z of a point `t` of the way up a roof with its ridge along x."""
    return h + rise * t, z + s * lz / 2 * (1 - t)


@near
def skylight(m, x, h, z, lz, rise, t, w=0.18, size=0.26, s=1, col=GLASS_L):
    for grow, off, c in ((0.025, 0.03, SHEET_D), (0.0, 0.042, col)):
        y0, z0 = on_roof(h + off, z, lz, rise, t - size / 2 - grow, s)
        y1, z1 = on_roof(h + off, z, lz, rise, t + size / 2 + grow, s)
        a = w / 2 + grow
        q = [(x - a, y0, z0), (x + a, y0, z0), (x + a, y1, z1), (x - a, y1, z1)]
        m.face(q if s > 0 else q[::-1], c, jit=0.03)


@near
def dormer(m, x, y, z, col, w=0.24, h=0.2, deep=0.34):
    """Window standing out of a roof, its front at z, looking south."""
    m.box(x, y, z - deep / 2, w, h, deep, col)
    m.pitched(x, y + h, z - deep / 2, w, deep, w * 0.48, col, along="z", over=0.03, courses=2)
    m.pane(x, y + 0.04, z, w * 0.55, h * 0.75, 0)


@near
def pots(m, x, y, z, w=0.13, d=0.1, h=0.4, col=BRICK_D, n=2):
    """Broad chimney with its pots."""
    m.box(x, y, z, w, h, d, col)
    m.box(x, y + h * 0.86, z, w + 0.03, 0.03, d + 0.03, STONE_L)
    for k in range(n):
        m.prism(x + ((k + 0.5) / n - 0.5) * w, y + h, z, 0.024, 0.07, 6, rgb("b0694a"), lid_col=DARK)


@near
def roof_gear(m, x, y, z, lx, lz, lantern=True):
    """Hatch, vents, a machine and a glass lantern on a flat roof."""
    m.box(x - lx * 0.32, y, z + lz * 0.18, 0.2, 0.09, 0.2, SHEET_D, top=SHEET)
    m.box(x + lx * 0.32, y, z - lz * 0.12, 0.3, 0.15, 0.2, SHEET, top=SHEET_D)
    m.prism(x + lx * 0.32, y + 0.15, z - lz * 0.12, 0.07, 0.02, 8, DARK)
    for u, v in ((-0.14, -0.3), (0.12, -0.28), (0.4, 0.3)):
        m.prism(x + lx * u, y, z + lz * v, 0.03, 0.12, 6, STEEL)
        m.prism(x + lx * u, y + 0.12, z + lz * v, 0.055, 0.035, 6, SHEET, top=0.2)
    if lantern:
        w, d = lx * 0.22, lz * 0.3
        m.box(x, y, z + lz * 0.05, w + 0.05, 0.05, d + 0.05, STONE)
        m.pitched(x, y + 0.05, z + lz * 0.05, w, d, 0.11, GLASS_L, courses=1, over=0.0, col=GLASS_L, part=ms.PLAIN, wall_part=ms.PLAIN)


@near
def rail(m, a, b, y, h=0.13, col=STEEL, every=0.22, t=0.016):
    """Handrail from a to b (x, z)."""
    n = max(1, round(math.dist(a, b) / every))
    for k in range(n + 1):
        u = k / n
        m.box(a[0] + (b[0] - a[0]) * u, y, a[1] + (b[1] - a[1]) * u, t, h, t, col)
    for v in (0.55, 1.0):
        m.beam((a[0], y + h * v, a[1]), (b[0], y + h * v, b[1]), t, col)


@near
def ladder(m, x, z, y0, y1, side=0, w=0.1, col=STEEL):
    at = on_wall(x, z, side)
    for s in (-1, 1):
        m.beam(at(s * w / 2, y0, 0.03), at(s * w / 2, y1, 0.03), 0.014, col)
    for k in range(round((y1 - y0) / 0.07)):
        v = y0 + 0.04 + k * 0.07
        m.face([at(u, v + q, 0.034) for u, q in ((-w / 2, 0), (w / 2, 0), (w / 2, 0.012), (-w / 2, 0.012))], col, jit=0.0)


@near
def barrels(m, *spots, y=0.0, col=WOOD):
    for x, z in spots:
        m.prism(x, y, z, 0.042, 0.055, 8, col, top=1.18, lid=False)
        m.prism(x, y + 0.055, z, 0.05, 0.055, 8, col, top=0.85, lid_col=WOOD_L)
        m.prism(x, y + 0.05, z, 0.052, 0.012, 8, DARK, lid=False)


@near
def crates(m, *spots, y=0.0, col=WOOD_L):
    for x, z in spots:
        s = m.rng.uniform(0.11, 0.15)
        m.at(x, y, z, m.rng.uniform(-25, 25))
        m.box(0, 0, 0, s, s * 0.8, s, col)
        for u in (-1, 1):
            m.box(u * s * 0.42, 0, 0, s * 0.12, s * 0.84, s * 1.05, WOOD_D)
        m.at()


@near
def sacks(m, x, z, y=0.0, n=5):
    for k in range(n):
        m.blob(x + (k % 3 - 1) * 0.085 + (0.04 if k > 2 else 0), y + 0.035 + 0.055 * (k // 3), z, 0.055, 0.034, 0.04, [SACK], sub=0, rough=0.1)


@near
def bush(m, x, z, r=0.09, y=0.0):
    m.blob(x, y + r * 0.6, z, r, r * 0.8, r, [LEAF_B, LEAF_A, LEAF_C], LEAF, sub=1, rough=0.18, sway=0.1)


@near
def lamp(m, x, y, z, side=0):
    """Lantern on a bracket."""
    at = on_wall(x, z, side)
    m.beam(at(0, y, 0), at(0, y + 0.02, 0.09), 0.014, DARK)
    p = at(0, y - 0.06, 0.09)
    m.prism(*p, 0.022, 0.06, 5, LAMP, top=1.25)
    m.prism(p[0], p[1] + 0.06, p[2], 0.034, 0.025, 5, DARK, top=0.2)


def mound(m, x, z, rx, rz, h, n=9, cols=TURF, edge=1.0):
    """Rounded heap of earth with turf on it."""
    n = 4 if ms.FAR else n

    def at(i, j):
        u, v = 2 * i / n - 1, 2 * j / n - 1
        d = min(1.0, (abs(u) ** 3 + abs(v) ** 3) ** (1 / 3))
        lump = 0.0 if ms.FAR or d > 0.99 else 0.03 * math.sin(i * 2.1 + j) * math.cos(j * 1.7)
        return (x + u * rx, max(0.0, h * (1 - d ** 2.6) ** 0.7 + lump) if d < 1 else 0.0, z + v * rz)

    for i in range(n):
        for j in range(n):
            q = [at(i, j + 1), at(i + 1, j + 1), at(i + 1, j), at(i, j)]
            if max(p[1] for p in q) > 0:
                m.face(q[:3], cols[(i * 3 + j * 5) % len(cols)], jit=0.05)
                m.face([q[0], q[2], q[3]], cols[(i * 3 + j * 5) % len(cols)], jit=0.05)
