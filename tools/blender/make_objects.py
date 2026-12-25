"""Builds the models of four field objects (FieldObject) in Blender and writes
art/models/objects.glb for Objects3D.

    blender -b --factory-startup -P tools/blender/make_objects.py [-- preview.png]

Infantry puts these up in the open, so each is small: it stays within SIZE
cells across, as objects may stand 30 m (1.5 cells) apart. Units, axes, vertex
data, parts (4 the side's colour, 5 its camouflage) and scale (real size times
4.4, K cells to a metre; cells of 20 m, on other maps Objects3D scales them) as in make_hq.py. The front is -z, as for the machine
gun nest of make_scenery.py.
Real sizes, length x width x height in metres:
  camp       two shelters 3.4 x 2.4 x 1.9, stove, jerrycans, crates
  at_gun     75 mm class gun, 5.9 long, 2 wide, shield 1.25 high, pit 5 across
  hospital   ward tent 5.6 x 4.4 x 2.9, stretchers 2.2 x 0.6
  comm       mast 8 high, radio cabin 2.6 x 2 x 1.9, dish 1.3 across
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
from make_scenery import CONCRETE_D, DARK, EARTH, EARTH_D, GLASS, METAL, ROOT, SAND, SAND_D, WOOD, WOOD_D, WOOD_L, Model, preview, rgb
from make_hq import (BAG_H, BAG_L, BAG_W, CAMO, CLOTH, CLOTH_D, FILL_D, K, PLATE, RUBBER, SIDE, WHITE, bags, crates, dish, drums,
                     generator, lattice, mast_head, put)

OUT = ROOT / "art" / "models" / "objects.glb"
SIZE = 1.5
# How deep the bank goes; Objects3D.LIFT_MAX must not be more.
SKIRT = 0.45
BRASS, CANVAS = rgb("b8933f"), rgb("8a8a68")


def ground(m, rx, rz, col=FILL_D, square=3.5):
    """Levelled earth to stand on, its bank reaching below the ground so that
    no gap shows on a slope. square: 2 round, more for squarer corners."""
    n = 28
    def ring(grow, y, wobble):
        out = []
        for k in range(n):
            a = -math.tau * k / n
            c, s = math.cos(a), math.sin(a)
            q = (abs(c) ** square + abs(s) ** square) ** (-1 / square) * wobble[k]
            out.append((c * q * rx * grow, y, s * q * rz * grow))
        return out
    wobble = [m.rng.uniform(0.96, 1.0) for _ in range(n)]
    top, foot = ring(1.0, 0.008, wobble), ring(1.09, -SKIRT, wobble)
    # In rings, so that what stands on it shades only the earth beside it.
    steps = (0.25, 0.5, 0.75, 1.0)
    rings = [ring(g, 0.008, wobble) for g in steps]
    m.face(rings[0], col, jit=0.02)
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            w = (k + 1) % n
            m.face([a[w], a[k], b[k], b[w]], col, jit=0.02)
    for k in range(n):
        w = (k + 1) % n
        m.face([top[w], top[k], foot[k], foot[w]], EARTH, jit=0.1)


def shelter(m, x, z, yaw):
    """Low tent for a few men, its ridge along x, open at +x."""
    l, w, h = 3.4 * K, 2.4 * K, 1.9 * K
    put(m, x, z, yaw)
    m.box(0, 0, 0, l, 0.4 * K, w, CLOTH_D, CAMO)
    m.gable(0, 0.4 * K, 0, l, w, h - 0.4 * K, over=0.02, courses=2, wall=CLOTH_D, part=CAMO, col=CLOTH, wall_part=CAMO)
    # Way in: a dark gap with the flaps tied back.
    m.face([(l / 2 + 0.006, 0.01, 0.13), (l / 2 + 0.006, 0.01, -0.13), (l / 2 + 0.006, h * 0.86, 0)], DARK)
    for s in (-1, 1):
        for u in (-0.4, 0.4):
            m.beam((l * u, 0.4 * K, s * w / 2), (l * u, 0.0, s * (w / 2 + 0.09)), 0.009, WOOD_D)
    m.at()


def camp(m):
    ground(m, 0.7, 0.7)
    shelter(m, -0.27, -0.34, 0)
    shelter(m, -0.27, 0.34, 0)
    # Stove with its pot, logs to sit on.
    m.prism(0.36, 0.0, 0.0, 0.085, 0.012, 9, rgb("2c2621"))
    for k in range(7):
        a = math.tau * k / 7
        m.box(0.36 + math.cos(a) * 0.085, 0, math.sin(a) * 0.085, 0.034, 0.028, 0.034, CONCRETE_D, jit=0.12)
    for s in (-1, 1):
        m.beam((0.36, 0, s * 0.1), (0.36, 0.17, s * 0.1), 0.014, METAL)
        m.at(0.36, 0.028, s * 0.18)
        m.lying(0, 0, 0, 0.028, 0.2, 7, WOOD, WOOD_L)
        m.at()
    m.beam((0.36, 0.165, -0.11), (0.36, 0.165, 0.11), 0.012, METAL)
    m.prism(0.36, 0.07, 0, 0.042, 0.06, 8, METAL, lid_col=DARK)
    # Stores: what the supply point hands out.
    crates(m, 0.42, -0.5)
    crates(m, 0.38, -0.33, 2)
    drums(m, 0.42, 0.42, 3)
    # Board and pennant in the side's colour.
    m.beam((0.08, 0, 0.0), (0.08, 0.92, 0.0), 0.024, WOOD_D)
    m.box(0.25, 0.66, 0.0, 0.31, 0.22, 0.014, WHITE, SIDE, bottom=True)
    # From above a pennant is a line: a panel laid on each tent's ridge shows.
    for z in (-0.34, 0.34):
        roof_panel(m, -0.27, 0.4 * K, z, 2.4 * K, 1.5 * K, 0.0, 0.2, 0.03)


def roof_panel(m, x, y, z, width, rise, lo, hi, lift, half=0.17, col=WHITE, part=SIDE):
    """Cloth on both slopes of a roof whose ridge runs along x. lo, hi: how
    far from the ridge; half: half its length."""
    d = width / 2
    for s in (-1, 1):
        a = [(x - half, y + rise * (1 - hi / d) + lift, z + s * hi), (x + half, y + rise * (1 - hi / d) + lift, z + s * hi),
             (x + half, y + rise * (1 - lo / d) + lift, z + s * lo), (x - half, y + rise * (1 - lo / d) + lift, z + s * lo)]
        m.face(a if s > 0 else a[::-1], col, part, jit=0.02)


def at_gun(m):
    """Gun on split trails behind a half ring of sandbags, muzzle to -z."""
    ground(m, 0.68, 0.68, EARTH_D, 2)
    r = 0.6
    for row in range(5):
        n = 15
        for k in range(n):
            a = math.radians(-172 + 164 * (k + 0.5 * (row % 2)) / (n - 1))
            if abs(math.degrees(a) + 90) < 14 and row > 2:
                continue  # the barrel's way out
            put(m, math.cos(a) * r, math.sin(a) * r, yaw=90 - math.degrees(a), y=row * BAG_H * 1.25)
            m.box(0, 0, 0, BAG_L * 1.2, BAG_H * 1.25, BAG_W * 1.15, SAND if (k + row) % 3 else SAND_D, taper=0.86, jit=0.08)
    m.at()
    axle = -0.12
    for s in (-1, 1):
        put(m, s * 0.19, axle, 0, y=0.1)
        m.lying(0, 0, 0, 0.1, 0.055, 12, RUBBER, PLATE)
        m.lying(s * 0.02, 0, 0, 0.045, 0.04, 8, METAL)
        m.at()
        m.beam((s * 0.06, 0.1, axle + 0.03), (s * 0.31, 0.035, 0.56), 0.042, rgb("6a7048"))
        m.box(s * 0.315, 0, 0.58, 0.1, 0.06, 0.03, METAL)
    m.box(0, 0.075, axle, 0.36, 0.045, 0.05, DARK)
    m.box(0, 0.1, axle + 0.02, 0.12, 0.08, 0.15, PLATE, CAMO)
    # Shield: a middle plate and two swept back wings, the side's stripe on top.
    m.box(0, 0.09, axle - 0.08, 0.24, 0.2, 0.016, CLOTH, CAMO)
    for s in (-1, 1):
        put(m, s * 0.17, axle - 0.055, yaw=s * -24, y=0.08)
        m.box(0, 0, 0, 0.13, 0.2, 0.016, CLOTH, CAMO)
        m.at()
    # Barrel: cradle, tube, two chambered brake, breech.
    m.at(0, 0.225, axle, yaw=90, roll=0)
    m.box(0.02, -0.035, 0, 0.42, 0.045, 0.06, PLATE, CAMO)
    m.lying(0.3, 0.02, 0, 0.025, 0.66, 9, rgb("6a7048"), DARK)
    for x in (0.62, 0.675):
        m.lying(x, 0.02, 0, 0.04, 0.034, 9, DARK, METAL)
    m.box(-0.13, -0.025, 0, 0.13, 0.09, 0.09, METAL)
    m.at()
    # Identification panel over the crew's side of the shield.
    m.box(0, 0.295, axle - 0.035, 0.24, 0.012, 0.11, WHITE, SIDE, bottom=True)
    # Ammunition ready by the breech.
    crates(m, -0.47, 0.18, 2)
    m.box(0.44, 0.015, 0.22, 0.2, 0.05, 0.13, WOOD, top=WOOD_D)
    for k in range(4):
        m.at(0.44, 0.078, 0.18 + 0.03 * k)
        m.lying(-0.02, 0, 0, 0.013, 0.13, 6, BRASS)
        m.lying(0.06, 0, 0, 0.01, 0.04, 6, DARK)
    m.at()


def cross(m, x, y, z, s, up=True):
    """White cross flat on a surface at height y, or standing (facing -z)."""
    a, b = s / 2, s / 6
    for (p, q) in ((a, b), (b, a)):
        if up:
            m.face([(x - p, y, z + q), (x + p, y, z + q), (x + p, y, z - q), (x - p, y, z - q)], WHITE, jit=0)
        else:
            m.face([(x + p, y - q, z), (x - p, y - q, z), (x - p, y + q, z), (x + p, y + q, z)], WHITE, jit=0)


def stretcher(m, x, z, yaw=0.0, y=0.0, blanket=False):
    put(m, x, z, yaw, y=y)
    for s in (-1, 1):
        m.beam((-0.24, 0.05, s * 0.058), (0.24, 0.05, s * 0.058), 0.014, WOOD_L)
        for u in (-0.16, 0.16):
            m.box(u, 0, s * 0.058, 0.014, 0.05, 0.014, METAL)
    m.box(0, 0.045, 0, 0.38, 0.012, 0.105, CANVAS, bottom=True)
    if blanket:
        m.box(-0.05, 0.057, 0, 0.25, 0.026, 0.1, rgb("6d5b4a"))
        m.box(0.14, 0.057, 0, 0.06, 0.024, 0.08, WHITE)
    m.at()


def hospital(m):
    """Ward tent, ridge along x. The sign is a white cross on the side's
    colour: the red cross itself is protected by law."""
    ground(m, 0.7, 0.7)
    l, w, wall, rise = 5.6 * K, 4.2 * K, 1.75 * K, 1.15 * K
    z = 0.16
    m.box(0, 0, z, l, wall, w, CLOTH_D, CAMO)
    m.gable(0, wall, z, l, w, rise, over=0.03, courses=3, wall=CLOTH_D, part=CAMO, col=CLOTH, wall_part=CAMO)
    d = w / 2
    for s in (-1, 1):
        roof_panel(m, 0, wall, z, w, rise, 0.05, 0.41, 0.03, half=0.21)
        # The cross lies on the slope: its two bars as strips of it.
        roof_panel(m, 0, wall, z, w, rise, 0.17, 0.29, 0.036, half=0.17, part=0.0)
        roof_panel(m, 0, wall, z, w, rise, 0.08, 0.38, 0.036, half=0.06, part=0.0)
    # Way in on the front (-z), under an awning on two poles.
    front = z - d
    m.box(0, 0, front - 0.004, 0.24, wall * 0.92, 0.01, DARK)
    m.face([(-0.2, wall * 0.98, front), (0.2, wall * 0.98, front), (0.2, wall * 0.84, front - 0.24), (-0.2, wall * 0.84, front - 0.24)], CLOTH, CAMO)
    m.face([(-0.2, wall * 0.83, front - 0.24), (0.2, wall * 0.83, front - 0.24), (0.2, wall * 0.97, front), (-0.2, wall * 0.97, front)], CLOTH_D, CAMO)
    for s in (-1, 1):
        m.beam((s * 0.19, 0, front - 0.23), (s * 0.19, wall * 0.84, front - 0.23), 0.014, WOOD_D)
        for u in (-0.4, 0.0, 0.4):
            m.beam((l * u, wall, z + s * d), (l * u, 0, z + s * (d + 0.07)), 0.009, WOOD_D)
        m.box(s * 0.42, wall * 0.42, front - 0.004, 0.17, 0.12, 0.01, GLASS)
    stretcher(m, -0.45, front - 0.13, 4, blanket=True)
    stretcher(m, -0.45, front - 0.29, -3)
    # Medical chests and water.
    for (x, y) in ((0.42, 0.0), (0.58, 0.0), (0.5, 0.09)):
        m.box(x, y, front - 0.12, 0.145, 0.088, 0.11, rgb("7d8464"), top=rgb("949a78"))
    cross(m, 0.5, 0.18, front - 0.12, 0.075)
    drums(m, 0.4, front - 0.3, 2)


def comm(m):
    """Guyed 8 m mast, radio cabin with the side's panel, dish and set."""
    ground(m, 0.7, 0.7)
    h, x, z = 8 * K, -0.28, 0.16
    m.box(x, 0, z, 0.22, 0.05, 0.22, CONCRETE_D)
    put(m, x, z)
    lattice(m, 0.05, h, 0.13, 0.075, 9)
    mast_head(m, h)
    m.at()
    for (gx, gz) in ((-0.68, -0.18), (-0.5, 0.64), (0.14, 0.6)):
        m.beam((gx, 0.03, gz), (x, h * 0.8, z), 0.009, METAL)
        m.box(gx, 0, gz, 0.055, 0.045, 0.055, CONCRETE_D)
    lx, ly, lz, cx, cz = 2.6 * K, 1.9 * K, 2.0 * K, 0.34, 0.12
    for s in (-1, 1):
        m.box(cx, 0, cz + s * 0.15, lx, 0.04, 0.05, WOOD_D)
    m.box(cx, 0.04, cz, lx, ly, lz, PLATE, CAMO, top=CLOTH_D)
    top = 0.04 + ly
    m.box(cx, top, cz, lx * 0.84, 0.01, lz * 0.8, WHITE, SIDE)
    m.box(cx + 0.17, top + 0.01, cz + 0.1, 0.12, 0.05, 0.12, METAL)
    m.beam((cx - 0.23, top, cz - 0.17), (cx - 0.26, top + 0.5, cz - 0.19), 0.012, DARK)
    m.box(cx + 0.1, 0.05, cz - lz / 2 - 0.004, 0.17, ly * 0.86, 0.01, DARK)
    m.box(cx - 0.14, 0.24, cz - lz / 2 - 0.004, 0.13, 0.08, 0.01, GLASS)
    dish(m, -0.36, -0.42, 90, 0.65 * K)
    generator(m, 0.3, -0.42, 0)
    # Cable from the cabin to the mast.
    m.beam((cx - lx / 2, 0.2, cz), (x + 0.06, 0.34, z), 0.013, DARK)
    bags(m, 0.06, 0.5, 0.62, 0.5, 4)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = []
    for seed, build in enumerate((camp, at_gun, hospital, comm)):
        m = Model(build.__name__, 90 + seed)
        build(m)
        obs.append(m.make())
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    for o in obs:
        reach = max(max(abs(v.co.x), abs(v.co.y)) for v in o.data.vertices)
        print("MODEL %-10s %5d tris  %s%s" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), [round(v, 2) for v in o.dimensions],
                                             "  OUTSIDE %.2f" % reach if reach > SIZE / 2 + 0.05 else ""))
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args:
        preview(obs, args[0])


if __name__ == "__main__":
    main()
