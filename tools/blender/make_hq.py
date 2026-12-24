"""Builds the field headquarters of the 3D view (Hq3D) in Blender and writes
art/models/hq.glb.

    blender -b --factory-startup -P tools/blender/make_hq.py [-- preview.png]

A real main command post is spread out so that one strike cannot take it all:
an earth-covered command bunker, and round it staff tents, command trucks under
nets, aerials, power, stores and guard posts, each on its own. So there is one
model per kind of facility (HqSite.Kind), no bigger than the cells it blocks
(SIZES, front on +x), and the game places them. Units, axes and vertex data as
in make_scenery.py, plus two more parts: 4 takes the side's colour, 5 its
camouflage.

Everything has its real size times CAR_SCALE of Soldiers3D (4.4), as the
vehicles beside it: one real metre is K = 0.22 cells. (The soldiers are drawn
6 times life, so they stand taller against it than real ones would.)
Real sizes, length x width x height in metres:
  staff tent       9.75 x 6.1 x 3.2, eaves 2.06   TEMPER 32 x 20 ft (DLA)
  command van      9.9 x 2.44, 4.1 opened out     M1087A1 expansible van
  staff car        4.57 x 2.16 x 1.83             HMMWV M998
  generator        2.21 x 0.91 x 1.5              60 kW set, on a trailer
  gabion           1.06 x 1.06 x 1.37             HESCO MIL 1
  mast 15 high, dish 2.4 across, radio cabin 3.7 x 2.2 x 2.1, filled sandbag
  0.5 x 0.3 x 0.13, drum 0.58 x 0.88, gun pit 4 across: usual sizes
  bunker           9 x 13 x 4, door 2 high

  <kind>, <kind>_hurt           whole / shot up
  bunker_ruin, bunker3_ruin     destroyed
  bunker_mark_0, _1             the player's box / the enemy's diamond on the roof
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
from make_scenery import (CONCRETE, CONCRETE_D, DARK, EARTH, EARTH_D, GLASS, METAL, Model, ROOT, RUST, SAND, SAND_D, SOOT, STONE, WOOD, WOOD_D,
                          WOOD_L, preview, rgb)

OUT = ROOT / "art" / "models" / "hq.glb"
SIDE, CAMO = 4.0, 5.0
WHITE = rgb("ecebe4")
# Part 5 is multiplied by the army's camouflage: these are its brightness.
CLOTH, CLOTH_D, NET, PLATE = rgb("f2f2f2"), rgb("c4c4c4"), rgb("d2d2d2"), rgb("dadada")
GRASS, GRASS_D = rgb("959b62"), rgb("7f8653")
FILL, FILL_D, FILL_G = rgb("a08a64"), rgb("93805c"), rgb("8f8d60")  # earth in the gabions, dry on top
BURNT = rgb("453d36")
RUBBER = rgb("26262a")
K = 0.22  # cells to a real metre
WALL_T, WALL_H = 1.06 * K, 1.37 * K
BAG_L, BAG_H, BAG_W = 0.5 * K, 0.13 * K, 0.3 * K


# --- Parts ----------------------------------------------------------------

def gabions(m, points, broken=0.0):
    """Earth-filled gabions from point to point. `broken`: share shot away."""
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        length = math.hypot(x1 - x0, z1 - z0)
        n = max(1, round(length / WALL_T))
        yaw = -math.degrees(math.atan2(z1 - z0, x1 - x0))
        for i in range(n):
            u = (i + 0.5) / n
            put(m, x0 + (x1 - x0) * u, z0 + (z1 - z0) * u, yaw)
            h = WALL_H + m.rng.uniform(-0.012, 0.012)
            if m.rng.random() < broken:
                h *= m.rng.uniform(0.2, 0.6)
            m.box(0, 0, 0, length / n * 0.97, h, WALL_T, SAND if i % 2 else SAND_D, top=SAND, jit=0.05)
            m.box(0, h, 0, length / n * 0.7, 0.025, WALL_T * 0.7, FILL if i % 2 else (FILL_D if i % 3 else FILL_G), jit=0.07)
    m.at()


def hedgehog(m, x, z, yaw=0.0):
    put(m, x, z, yaw)
    for (p, q) in (((-0.13, 0, -0.1), (0.13, 0.22, 0.1)), ((0.13, 0, -0.1), (-0.13, 0.22, 0.1)), ((0, 0, 0.15), (0, 0.22, -0.13))):
        m.beam(p, q, 0.03, RUST)
    m.at()


def bags(m, x0, z0, x1, z1, rows, y=0.0):
    """Sandbag wall from one place to another."""
    length = math.hypot(x1 - x0, z1 - z0)
    n = max(1, round(length / BAG_L))
    yaw = -math.degrees(math.atan2(z1 - z0, x1 - x0))
    keep = m.m.copy()
    for r in range(rows):
        for i in range(n - (r % 2)):
            u = (i + 0.5 + 0.5 * (r % 2)) / n
            m.m = keep @ _move(x0 + (x1 - x0) * u, y + r * BAG_H, z0 + (z1 - z0) * u, yaw)
            m.box(0, 0, 0, BAG_L * 1.02, BAG_H, BAG_W, SAND if (i + r) % 3 else SAND_D, taper=0.86, jit=0.08)
    m.m = keep


def _move(x, y, z, yaw=0.0, pitch=0.0, roll=0.0):
    return Model("tmp").at(x, y, z, yaw=yaw, pitch=pitch, roll=roll).m


def put(m, x, z, yaw=0.0, y=0.0, pitch=0.0, roll=0.0):
    m.at(x, y, z, yaw=yaw, pitch=pitch, roll=roll)


def nest(m, x, z, r=0.42):
    """Round machine gun post, `r` to its outer edge, parapet 0.9 m high."""
    r -= BAG_W / 2
    n = round(math.tau * r / BAG_L)
    for row in range(7):
        for k in range(n):
            a = math.tau * (k + 0.5 * (row % 2)) / n
            put(m, x + math.cos(a) * r, z + math.sin(a) * r, yaw=90 - math.degrees(a), y=row * BAG_H)
            m.box(0, 0, 0, BAG_L * 1.06, BAG_H, BAG_W, SAND if (k + row) % 3 else SAND_D, taper=0.86, jit=0.08)
    m.at()
    m.prism(x, 0.02, z, r * 0.95, 0.01, 12, FILL_D)
    m.box(x, 0, z, 0.06, 0.2, 0.06, METAL)
    m.beam((x - 0.08, 0.22, z), (x + 0.28, 0.23, z), 0.03, DARK)


def hut(m, x, z):
    m.box(x, 0, z, 0.22, 0.42, 0.22, PLATE, CAMO)
    m.box(x + 0.0, 0.22, z, 0.226, 0.1, 0.16, GLASS)
    m.box(x, 0.42, z, 0.3, 0.03, 0.3, CONCRETE_D)


def net(m, x0, x1, z0, z1, h, holes=0.1):
    """Camouflage net on poles, sagging between them, its rim ragged."""
    nx, nz = max(3, round((x1 - x0) / 0.17)), max(3, round((z1 - z0) / 0.17))
    ys, off = {}, {}
    for i in range(nx + 1):
        for j in range(nz + 1):
            u, w = i / nx, j / nz
            rim = min(u, 1 - u) * min(w, 1 - w) * 4
            peak = 0.5 + 0.5 * abs(math.cos(math.pi * 2 * u)) * abs(math.cos(math.pi * w * 2))
            ys[i, j] = h * (0.55 + 0.45 * min(1.0, rim * 2.2)) * (0.82 + 0.18 * peak) + m.rng.uniform(-0.015, 0.015)
            edge = i in (0, nx) or j in (0, nz)
            r = 0.045 if edge else 0.025
            off[i, j] = (x0 + (x1 - x0) * u + m.rng.uniform(-r, r), z0 + (z1 - z0) * w + m.rng.uniform(-r, r))

    def p(i, j):
        return (off[i, j][0], ys[i, j], off[i, j][1])
    for i in range(nx):
        for j in range(nz):
            corner = i in (0, nx - 1) and j in (0, nz - 1)
            for tri in ([p(i, j + 1), p(i + 1, j + 1), p(i + 1, j)], [p(i, j + 1), p(i + 1, j), p(i, j)]):
                if m.rng.random() < (0.5 if corner else holes):
                    continue
                m.face(tri, NET if m.rng.random() < 0.6 else CLOTH_D, CAMO, jit=0.2)
    for (x, z) in ((x0 + 0.08, z0 + 0.08), (x1 - 0.08, z0 + 0.08), (x0 + 0.08, z1 - 0.08), (x1 - 0.08, z1 - 0.08)):
        m.box(x, 0, z, 0.025, h * 0.62, 0.025, WOOD_D)


def tent(m, x, z, lx, lz, along="x"):
    """Staff tent: low walls, pitched roof, flap open at one end."""
    m.box(x, 0, z, lx, 2.06 * K, lz, CLOTH_D, CAMO)
    m.gable(x, 2.06 * K, z, lx, lz, 1.14 * K, over=0.03, courses=3, wall=CLOTH_D, along=along, part=CAMO, col=CLOTH, wall_part=CAMO)
    if along == "x":
        m.box(x + lx / 2, 0, z, 0.012, 2.0 * K, 1.4 * K, DARK)
    else:
        m.box(x, 0, z + lz / 2, 1.4 * K, 2.0 * K, 0.012, DARK)


def tent_down(m, x, z, lx, lz):
    """Burnt and fallen in: poles and rags."""
    m.blob(x, 0, z, lx * 0.48, 0.07, lz * 0.48, [rgb("4a443a"), BURNT, BURNT], sub=2, rough=0.25, flat=0.01, jit=0.2)
    for k in range(4):
        u = -0.4 + 0.27 * k
        m.beam((x + lx * u, 0.02, z - lz * 0.4), (x + lx * (u + m.rng.uniform(-0.15, 0.15)), m.rng.uniform(0.08, 0.26), z + lz * m.rng.uniform(-0.1, 0.4)), 0.022, WOOD_D)
    for _ in range(5):
        a, r = m.rng.uniform(0, math.tau), m.rng.uniform(0.2, 0.45)
        px, pz = x + math.cos(a) * lx * r, z + math.sin(a) * lz * r
        s = m.rng.uniform(0.08, 0.16)
        m.face([(px - s, 0.075, pz + s), (px + s, 0.09, pz + s * 0.7), (px + s * 0.6, 0.08, pz - s)], CLOTH_D, CAMO, jit=0.2)


def wheels(m, x, z, xs, half, r, yaw, col=RUBBER):
    for wx in xs:
        for s in (-1, 1):
            put(m, x, z, yaw)
            m.m = m.m @ _move(wx, r, s * half, 90)
            m.lying(0, 0, 0, r, 0.09, 9, col, METAL)


def truck(m, x, z, yaw=0.0, wreck=False):
    """Command van along x: cab in front (+x), its body opened out both ways."""
    c, d = (BURNT, SOOT) if wreck else (PLATE, CLOTH_D)
    part = 0.0 if wreck else CAMO
    half = 4.95 * K
    wheels(m, x, z, (-0.62, -0.32, 0.72), 0.23, 0.125, yaw)
    put(m, x, z, yaw)
    m.box(-0.05, 0.13, 0, 9.4 * K, 0.07, 0.4, DARK)
    cab = half - 0.22
    m.box(cab, 0.15, 0, 0.44, 0.2, 2.44 * K, c, part)
    m.box(cab - 0.03, 0.35, 0, 0.36, 2.76 * K - 0.36, 2.3 * K, GLASS if not wreck else SOOT, taper=0.86, top=c)
    m.box(cab - 0.03, 2.76 * K - 0.012, 0, 0.3, 0.012, 1.95 * K, c, part)
    body, bx, floor, top = 6.0 * K, -half + 3.0 * K, 1.15 * K, 3.4 * K
    if wreck:
        m.box(bx, floor, 0.25, body, 0.42, 0.02, RUST)
        m.box(bx, floor, -0.25, body, 0.22, 0.02, BURNT)
        m.box(bx - body / 2, floor, 0, 0.02, 0.45, 0.5, BURNT)
        m.box(bx, floor, 0, body, 0.03, 0.5, SOOT)
        m.beam((bx - 0.4, floor, -0.1), (bx + 0.4, 0.6, 0.1), 0.03, RUST)
    else:
        m.box(bx, floor, 0, body, top - floor, 2.44 * K, d, part, top=c)
        for s in (-1, 1):
            m.box(bx, floor + 0.03, s * (2.44 * K / 2 + 0.41 * K), body * 0.94, top - floor - 0.07, 0.82 * K, c, part, top=d)
            for k in range(3):
                m.box(bx + (k - 1) * 0.36, floor + 0.24, s * 2.05 * K, 0.17, 0.1, 0.012, GLASS)
            m.box(half - 0.002, 0.2, s * 0.17, 0.012, 0.05, 0.07, WHITE)
        m.box(bx - 0.35, top, 0, 0.3, 0.07, 0.28, METAL)
        m.box(bx + 0.3, top, 0.06, 0.18, 0.05, 0.18, CONCRETE_D)
        m.box(bx - body / 2 - 0.012, floor, 0, 0.02, 0.4, 0.2, DARK)
        m.beam((bx + 0.6, top, -0.2), (bx + 0.56, top + 0.6, -0.22), 0.012, DARK)
        m.beam((bx - 0.6, top, 0.2), (bx - 0.66, top + 0.5, 0.22), 0.012, DARK)
    m.at()


def jeep(m, x, z, yaw=0.0, wreck=False):
    """Staff car: wide and low, slanted back, whip aerial."""
    c = BURNT if wreck else PLATE
    part = 0.0 if wreck else CAMO
    l, w, h = 4.57 * K, 2.16 * K, 1.83 * K
    wheels(m, x, z, (-0.33, 0.33), w / 2 - 0.045, 0.1, yaw)
    put(m, x, z, yaw)
    m.box(0, 0.09, 0, l, 0.12, w * 0.8, c, part)
    m.box(0.33, 0.21, 0, l * 0.32, 0.04, w * 0.78, c, part)
    m.box(-0.06, 0.21, 0, l * 0.42, h - 0.225, w * 0.78, SOOT if wreck else GLASS, taper=0.86, top=c)
    if not wreck:
        m.box(-0.06, h - 0.015, 0, l * 0.36, 0.015, w * 0.67, c, part)
        m.box(-0.38, 0.21, 0, l * 0.24, 0.1, w * 0.78, c, part, taper=0.86)
        for s in (-1, 1):
            m.box(l / 2, 0.14, s * 0.15, 0.01, 0.045, 0.05, WHITE)
        m.beam((-0.42, 0.25, -0.16), (-0.5, 0.95, -0.18), 0.012, DARK)
    m.at()


def generator(m, x, z, yaw=0.0, wreck=False):
    """60 kW set on its trailer."""
    wheels(m, x, z, (-0.05,), 0.2, 0.08, yaw)
    put(m, x, z, yaw)
    c, part = (BURNT, 0.0) if wreck else (CLOTH_D, CAMO)
    m.box(-0.05, 0.12, 0, 0.62, 0.03, 0.34, DARK)
    m.box(-0.07, 0.15, 0, 2.21 * K, 1.5 * K - 0.02, 0.91 * K + 0.02, c, part)
    top = 0.13 + 1.5 * K
    m.box(-0.18, top, 0, 0.13, 0.015, 0.14, DARK)
    m.prism(0.1, top, 0.04, 0.018, 0.08, 6, METAL)
    for k in range(4):
        m.box(-0.2 + 0.08 * k, 0.2, 0.112, 0.05, 0.18, 0.006, DARK)
    m.beam((0.26, 0.13, 0), (0.42, 0.08, 0), 0.03, METAL)
    m.at()


def drums(m, x, z, n=4):
    for k in range(n):
        m.prism(x + (k % 2) * 0.135, 0.02, z + (k // 2) * 0.135, 0.29 * K, 0.88 * K, 8, [rgb("5d6a45"), rgb("6b5a3a"), RUST][k % 3], lid_col=METAL)


def crates(m, x, z, n=4):
    for k in range(n):
        m.box(x + (k % 2) * 0.19, 0.02 + (0.1 if k == 3 else 0.0), z + (k // 2 % 2) * 0.14 * (k != 3), 0.17, 0.1, 0.12, WOOD if k % 2 else rgb("6a7048"), top=WOOD_L if k % 2 else rgb("788052"))


def dish(m, x, z, yaw, r=0.33, wreck=False):
    """Satellite dish on a trailer, tipped to the sky."""
    wheels(m, x, z, (0.0,), 0.16, 0.07, yaw)
    put(m, x, z, yaw)
    m.box(0, 0.09, 0, 0.42, 0.05, 0.28, CLOTH_D if not wreck else BURNT, CAMO if not wreck else 0.0)
    m.prism(0, 0.14, 0, 0.05, 0.16, 7, METAL)
    if wreck:
        m.m = m.m @ _move(0.2, 0.1, 0.12, 20, 62, 0)
    else:
        m.m = m.m @ _move(0, 0.34, 0, 0, 0, -28)
    n = 14
    rings = [(0.06, 0.0), (r * 0.6, 0.05), (r, 0.14)]
    for (r0, y0), (r1, y1) in zip(rings, rings[1:]):
        for k in range(n):
            if wreck and k in (2, 3, 7):
                continue
            a, b = math.tau * k / n, math.tau * (k + 1) / n
            q = [(r0 * math.cos(a), y0, r0 * math.sin(a)), (r1 * math.cos(a), y1, r1 * math.sin(a)), (r1 * math.cos(b), y1, r1 * math.sin(b)), (r0 * math.cos(b), y0, r0 * math.sin(b))]
            col = SOOT if wreck else (rgb("d5d6cf") if k % 2 else rgb("c6c8c0"))
            m.face(q[::-1], col, jit=0.02)
            m.face([(p[0], p[1] - 0.012, p[2]) for p in q], METAL, jit=0.02)
    m.prism(0, 0.0, 0, 0.065, 0.012, 8, METAL)
    if not wreck:
        for k in range(3):
            a = math.tau * k / 3
            m.beam((r * 0.8 * math.cos(a), 0.1, r * 0.8 * math.sin(a)), (0, 0.3, 0), 0.012, DARK)
        m.box(0, 0.27, 0, 0.05, 0.07, 0.05, DARK)
    m.at()


def lattice(m, a, b, w0, w1, n):
    """Square lattice mast from a to b, upright before `m.m` turns it."""
    h = b - a
    def leg(i, s, t):
        w = w0 + (w1 - w0) * i / n
        return (s * w / 2, a + h * i / n, t * w / 2)
    c4 = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for i in range(n):
        for k in range(4):
            s, t = c4[k], c4[(k + 1) % 4]
            red = rgb("b9b6ab") if i % 2 else rgb("8a3b30")
            m.beam(leg(i, *s), leg(i + 1, *s), 0.022, red)
            m.beam(leg(i, *s), leg(i + 1, *t), 0.016, METAL)
            m.beam(leg(i + 1, *s), leg(i + 1, *t), 0.016, METAL)


def mast_head(m, y):
    m.beam((0, y, 0), (0, y + 0.55, 0), 0.025, DARK)
    for k, h in enumerate((0.12, 0.28, 0.42)):
        q = 0.2 - 0.04 * k
        m.beam((-q, y + h, 0), (q, y + h, 0), 0.018, DARK)
        m.beam((0, y + h, -q), (0, y + h, q), 0.018, DARK)
    for s in (-1, 1):
        put_keep = m.m.copy()
        m.m = m.m @ _move(s * 0.1, y - 0.25, 0, 0, 0, -90 * s)
        m.prism(0, 0, 0, 0.09, 0.07, 9, rgb("d5d6cf"), lid_col=WHITE)
        m.m = put_keep


def mast(m, x, z, h, guys):
    m.box(x, 0, z, 0.3, 0.06, 0.3, CONCRETE)
    put(m, x, z)
    lattice(m, 0.06, h, 0.16, 0.09, 12)
    mast_head(m, h)
    m.at()
    for (gx, gz) in guys:
        m.beam((gx, 0.03, gz), (x, h * 0.8, z), 0.009, METAL)
        m.box(gx, 0, gz, 0.07, 0.05, 0.07, CONCRETE_D)


def mast_down(m, x, z, h, yaw):
    """Snapped near its foot and fallen towards `yaw`, its end shot off."""
    m.box(x, 0, z, 0.3, 0.06, 0.3, CONCRETE)
    put(m, x, z)
    lattice(m, 0.06, 0.5, 0.16, 0.15, 2)
    m.at(x, 0.52, z, yaw=yaw, roll=-83)
    lattice(m, 0.05, h, 0.15, 0.12, 5)
    m.at()


def bunker(m, x, z, lx, lz, hurt=False):
    """Command bunker: earth banked up its sides, two steps of concrete roof,
    way in on +x. Returns how high its top is."""
    h1, h2 = 0.5, 0.26
    # Earth bank with grass.
    for (g, y0, y1, col) in ((0.3, 0.0, 0.2, rgb("8f7b55")), (0.18, 0.2, 0.36, GRASS)):
        a, b = lx / 2 + g, lz / 2 + g
        a1, b1 = a - 0.12, b - 0.12
        lo = [(x - a, y0, z - b), (x + a, y0, z - b), (x + a, y0, z + b), (x - a, y0, z + b)]
        hi = [(x - a1, y1, z - b1), (x + a1, y1, z - b1), (x + a1, y1, z + b1), (x - a1, y1, z + b1)]
        for k in range(4):
            n = (k + 1) % 4
            for i in range(8):
                u, w = i / 8, (i + 1) / 8
                def mix(p, q, t):
                    return tuple(p[c] + (q[c] - p[c]) * t for c in range(3))
                m.face([mix(lo[n], lo[k], u), mix(lo[n], lo[k], w), mix(hi[n], hi[k], w), mix(hi[n], hi[k], u)], col, jit=0.16)
        m.face(hi[::-1], GRASS_D)
    m.box(x, 0, z, lx, h1, lz, CONCRETE)
    slit(m, x, z, lx, lz, 0.4)
    m.box(x, h1, z, lx + 0.1, 0.09, lz + 0.1, CONCRETE_D, bottom=True)
    top = h1 + 0.09
    m.floor(x - lx / 2, x + lx / 2, z - lz / 2, z + lz / 2, top + 0.006, CONCRETE, n=5)
    ux, uz = lx * 0.64, lz * 0.62
    cx = x - lx * 0.1
    m.box(cx, top, z, ux, h2, uz, CONCRETE)
    slit(m, cx, z, ux, uz, top + 0.1)
    high = top + h2
    m.box(cx, high, z, ux + 0.08, 0.07, uz + 0.08, CONCRETE_D, bottom=True)
    high += 0.07
    # Sandbags along the edge of the lower roof, open towards the way in.
    e, f = lx / 2 - 0.05, lz / 2 - 0.05
    bags(m, x - e, z - f, x + e, z - f, 3, top)
    bags(m, x - e, z + f, x + e, z + f, 3, top)
    bags(m, x + e, z - f, x + e, z + f, 3, top)
    # Way in: wing walls through the bank, a dark door between them.
    fx = x + lx / 2
    for s in (-1, 1):
        m.box(fx + 0.17, 0, z + s * 0.23, 0.38, 0.48, 0.08, CONCRETE)
    m.box(fx + 0.17, 0.02, z, 0.38, 0.02, 0.38, DARK)
    m.box(fx + 0.05, 0.02, z, 0.02, 0.44, 0.36, DARK)
    m.box(fx + 0.12, 0.47, z, 0.3, 0.05, 0.54, CONCRETE_D, bottom=True)
    # Vents, hatch, whip aerials.
    for (vx, vz) in ((0.36, 0.3), (0.36, -0.32), (0.2, 0.38)):
        px, pz = x + lx * vx, z + lz * vz
        m.prism(px, top, pz, 0.035, 0.11, 7, METAL)
        m.prism(px, top + 0.11, pz, 0.07, 0.035, 8, METAL, top=0.6)
    for (vx, vz, h) in ((-0.4, 0.4, 0.8), (-0.42, -0.4, 0.95), (0.42, -0.42, 0.65)):
        m.beam((x + lx * vx, top, z + lz * vz), (x + lx * vx - 0.03, top + h, z + lz * vz), 0.016, DARK)
    if hurt:
        for (hx, hz, y, r) in ((x + lx * 0.3, z + lz * 0.36, top, 0.2), (cx - ux * 0.25, z - uz * 0.25, high, 0.2), (x - lx * 0.38, z + lz * 0.1, top, 0.15)):
            hole(m, hx, y, hz, r)
    else:
        put(m, x + lx * 0.38, z + lz * 0.02, y=top)
        m.box(0, 0, 0, 0.18, 0.04, 0.2, METAL)
        m.at()
    # Air recognition panel in the side's colour, on the upper roof.
    m.box(cx, high, z, ux * 0.9, 0.012, uz * 0.9, WHITE)
    m.box(cx, high + 0.012, z, ux * 0.82, 0.01, uz * 0.82, WHITE, SIDE)
    if hurt:
        hole(m, cx - ux * 0.24, high + 0.024, z - uz * 0.22, 0.2)
    return cx, high + 0.022, min(ux, uz) * 0.82


def hole(m, x, y, z, r):
    """Shell hole in a roof: burnt star, broken lumps round it."""
    pts = []
    for k in range(12):
        a = -math.tau * k / 12
        q = r * (1.0 if k % 2 else 0.66) * m.rng.uniform(0.85, 1.15)
        pts.append((x + math.cos(a) * q, y + 0.01, z + math.sin(a) * q))
    m.face(pts, rgb("1b1815"))
    for k in range(7):
        a = m.rng.uniform(0, math.tau)
        s = m.rng.uniform(0.03, 0.07)
        m.box(x + math.cos(a) * r, y, z + math.sin(a) * r, s * 1.4, s * 0.7, s, CONCRETE_D if k % 2 else STONE)


def slit(m, x, z, lx, lz, y):
    m.box(x, y, z, lx + 0.008, 0.06, lz * 0.62, DARK)
    m.box(x, y, z, lx * 0.62, 0.06, lz + 0.008, DARK)


def crater(m, x, z, r):
    n = 11
    pts = [(x + math.cos(-math.tau * k / n) * r * 0.75, 0.03, z + math.sin(-math.tau * k / n) * r * 0.75) for k in range(n)]
    m.face(pts, rgb("2f261c"))
    for k in range(n):
        a = math.tau * k / n
        s = r * m.rng.uniform(0.25, 0.4)
        m.blob(x + math.cos(a) * r * 0.85, 0.0, z + math.sin(a) * r * 0.85, s, 0.05, s, [EARTH, EARTH_D], sub=0, rough=0.2, flat=0.0)


def mark(name, side, x, y, z, size):
    """White sign on the panel: a box for the player, a diamond for the enemy."""
    m = Model(name, 3)
    y += 0.004
    if side == 0:
        a, b, t = size * 0.34, size * 0.24, size * 0.09
        for s in (-1, 1):
            m.box(x, y, z + s * (b - t / 2), a * 2, 0.008, t, WHITE, jit=0)
            m.box(x + s * (a - t / 2), y, z, t, 0.008, b * 2 - 2 * t, WHITE, jit=0)
        m.box(x, y, z, a * 0.7, 0.008, b * 0.6, WHITE, jit=0)
    else:
        m.prism(x, y, z, size * 0.42, 0.006, 4, WHITE, jit=0)
        m.prism(x, y + 0.006, z, size * 0.28, 0.004, 4, WHITE, SIDE, jit=0)
        m.prism(x, y + 0.01, z, size * 0.14, 0.004, 4, WHITE, jit=0)
    return m


def ruin(name, x, z, lx, lz):
    """What is left of the bunker: blown in."""
    m = Model(name, 9)
    for (g, h, col) in ((0.3, 0.2, EARTH_D),):
        m.box(x, 0, z, lx + 2 * g, h, lz + 2 * g, col, taper=0.86, top=rgb("4d4030"))
    a, b = lx / 2, lz / 2
    for (p, q) in (((-a, -b), (a, -b)), ((-a, b), (a, b)), ((-a, -b), (-a, b)), ((a, -b), (a, b))):
        m.wall_stub((x + p[0], z + p[1]), (x + q[0], z + q[1]), 0.18, 0.56, 0.12, CONCRETE, steps=7, part=0.0, top=CONCRETE_D)
    m.at(0, 0.12, 0)
    m.rubble(x, z, a * 0.95, b * 0.95, 0.2, 90, [CONCRETE, CONCRETE_D, CONCRETE_D, SOOT, STONE], size=(0.06, 0.17), heap=(rgb("8d877c"), rgb("7a7469"), rgb("69645a")))
    m.at()
    # Slabs of the roof, tipped into the hole, and bent iron.
    for (sx, sz, yaw, pitch, roll, s) in ((-0.25, -0.2, 15, 24, 10, 0.62), (0.22, 0.2, -30, -20, 16, 0.55), (0.1, -0.32, 60, 12, -26, 0.4)):
        m.at(x + lx * sx, 0.3, z + lz * sz, yaw=yaw, pitch=pitch, roll=roll)
        m.box(0, 0, 0, s, 0.08, s * 0.8, CONCRETE_D, top=rgb("69665f"), bottom=True)
    m.at()
    for _ in range(12):
        p = (x + m.rng.uniform(-a, a) * 0.8, 0.25, z + m.rng.uniform(-b, b) * 0.8)
        m.beam(p, (p[0] + m.rng.uniform(-0.2, 0.2), 0.25 + m.rng.uniform(0.15, 0.4), p[2] + m.rng.uniform(-0.2, 0.2)), 0.014, RUST)
    return m


# --- The facilities -----------------------------------------------------------

## Cells of each, as HqSite.SIZE.
SIZES = {"bunker": (2, 3), "bunker3": (3, 3), "staff": (3, 3), "signals": (2, 2), "command": (3, 2), "dish": (1, 1), "motor": (2, 1),
         "power": (1, 1), "stores": (2, 1), "nest": (1, 1), "wall": (1, 2)}


def bunkers():
    out = []
    for name, lx, lz in (("bunker", 1.32, 2.36), ("bunker3", 2.3, 2.36)):
        for hurt in (False, True):
            m = Model(name + ("_hurt" if hurt else ""), 1)
            px, py, size = bunker(m, 0, 0, lx, lz, hurt)
            out.append(m)
        out += [mark(name + "_mark_0", 0, px, py, 0, size), mark(name + "_mark_1", 1, px, py, 0, size), ruin(name + "_ruin", 0, 0, lx, lz)]
    return out


def staff(m, hurt):
    """Two staff tents side by side, joined by a passage, nets over the rear."""
    l, w, z = 9.75 * K, 6.1 * K, 0.78
    if hurt:
        tent_down(m, -0.2, -z, l * 0.98, w * 0.9)
        tent(m, -0.2, z, l, w)
        crater(m, 0.55, -0.12, 0.3)
        return
    tent(m, -0.2, -z, l, w)
    tent(m, -0.2, z, l, w)
    m.box(0.3, 0, 0, 2.0 * K, 1.95 * K, 2 * z - w + 0.04, CLOTH_D, CAMO)
    net(m, -1.45, -0.55, -1.42, 1.42, 1.0, holes=0.16)
    for s in (-1, 1):
        bags(m, 1.2, s * z - 0.35, 1.2, s * z + 0.35, 9)


def signals(m, hurt):
    """The 15 m mast with its radio cabin and generator."""
    if hurt:
        mast_down(m, -0.4, -0.35, 1.0, -28)
        generator(m, 0.48, -0.62, 25, wreck=True)
        crater(m, -0.35, 0.5, 0.3)
    else:
        mast(m, -0.4, -0.35, 2.75, [(-0.92, 0.75), (0.75, -0.2), (-0.88, -0.9)])
        generator(m, 0.48, -0.68)
    c, part = (BURNT, 0.0) if hurt else (PLATE, CAMO)
    m.box(0.42, 0.05, 0.45, 3.7 * K, 2.1 * K, 2.2 * K, c, part, top=CLOTH_D if not hurt else SOOT)
    m.box(0.42, 0.05 + 2.1 * K, 0.45, 0.26, 0.06, 0.24, METAL)
    m.box(0.42 + 1.85 * K, 0.07, 0.45, 0.012, 1.9 * K, 0.9 * K, DARK)


def command(m, hurt):
    """Two command vans, opened out, under one net."""
    truck(m, 0.0, -0.5, 4 if hurt else 0, wreck=hurt)
    truck(m, 0.0, 0.5, -3 if hurt else 0, wreck=hurt)
    if hurt:
        crater(m, 0.75, 0.02, 0.3)
        return
    net(m, -1.42, -0.35, -0.97, 0.97, 1.1)
    crates(m, 1.2, -0.05, 3)


def dish_post(m, hurt):
    dish(m, 0.0, 0.0, -20, 1.2 * K, wreck=hurt)
    bags(m, -0.4, -0.44, 0.4, -0.44, 3 if hurt else 8)
    bags(m, -0.44, -0.36, -0.44, 0.4, 3 if hurt else 8)


def motor(m, hurt):
    """Staff cars side by side."""
    for k, x in enumerate((-0.68, -0.08, 0.6)):
        jeep(m, x, 0.0, (90, 90, 90)[k] + (m.rng.uniform(-3, 3)), wreck=hurt and k != 1)
    if hurt:
        crater(m, 0.26, 0.2, 0.2)


def power(m, hurt):
    generator(m, 0.02, -0.1, 25 if hurt else 0, wreck=hurt)
    drums(m, 0.22, 0.26, 2 if hurt else 4)
    bags(m, -0.44, -0.44, 0.42, -0.44, 3 if hurt else 8)
    bags(m, -0.44, 0.4, 0.05, 0.4, 3 if hurt else 8)


def stores(m, hurt):
    crates(m, -0.8, -0.28, 3 if hurt else 4)
    drums(m, 0.5, -0.36, 3 if hurt else 6)
    if hurt:
        crater(m, 0.0, 0.05, 0.28)
        crates(m, 0.5, 0.2, 2)
        return
    crates(m, -0.3, -0.3)
    crates(m, -0.75, 0.15)
    crates(m, 0.5, 0.18)
    net(m, -0.94, 0.12, -0.44, 0.46, 0.5, holes=0.2)


def nest_post(m, hurt):
    if hurt:
        crater(m, 0.02, 0.0, 0.33)
        bags(m, -0.36, 0.3, 0.3, 0.36, 5)
        bags(m, -0.38, -0.25, -0.36, 0.2, 3)
    else:
        nest(m, 0.0, 0.0)
        crates(m, -0.2, 0.1, 1)


def wall(m, hurt):
    gabions(m, [(-0.3, -0.84), (0.0, -0.45), (0.0, 0.45), (-0.3, 0.84)], broken=0.55 if hurt else 0.0)
    hedgehog(m, 0.3, -0.35, 20)
    if not hurt:
        hedgehog(m, 0.3, 0.4, -35)


def facilities():
    out = bunkers()
    for seed, (name, build) in enumerate((("staff", staff), ("signals", signals), ("command", command), ("dish", dish_post), ("motor", motor),
                                          ("power", power), ("stores", stores), ("nest", nest_post), ("wall", wall))):
        for hurt in (False, True):
            m = Model(name + ("_hurt" if hurt else ""), 20 + seed)
            build(m, hurt)
            out.append(m)
    return out


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = [m.make() for m in facilities()]
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    for o in obs:
        name = o.name.replace("_hurt", "").replace("_ruin", "")
        if name in SIZES:
            for v in o.data.vertices:
                if abs(v.co.x) > SIZES[name][0] / 2 + 0.04 or abs(v.co.y) > SIZES[name][1] / 2 + 0.04:
                    print("OUTSIDE", o.name, [round(c, 2) for c in v.co])
                    break
        print("MODEL %-16s %5d tris  %s" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), [round(v, 2) for v in o.dimensions]))
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args:
        preview(obs, args[0])


if __name__ == "__main__":
    main()
