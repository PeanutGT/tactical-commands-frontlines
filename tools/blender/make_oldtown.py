"""Builds the street houses of an old town in Blender and writes
art/models/oldtown.glb: houses that fill the whole width of their plot, so
that a row of them stands wall to wall, corner houses with two fronts, and the
fountain of the great square.

    blender -b --factory-startup -P tools/blender/make_oldtown.py

Sizes and parts as in make_buildings.py. The street front looks south (+z) and
stands at FRONT on every model, the yard lies behind; a corner house has its
second front to the east. tools/lay_town.py lays them out.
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
from make_buildings import blend, BLUE, CREAM, FLOOR, GLASS_L, GRASS, GREEN, OCHRE, PAVING, RED, ROSE, SAGE, SKY, STEEL, WHITE, rgb
from make_scenery import BRICK, BRICK_D, CONCRETE, DARK, ROOF_D, ROOT, STONE, STONE_D, STONE_L, WOOD, WOOD_D

OUT = ROOT / "art" / "models" / "oldtown.glb"
FRONT, BACK = 0.9, -0.55
DEEP, MID = FRONT - BACK, (FRONT + BACK) / 2
TILES = rgb("a4533a")
SAND, PLUM = rgb("d6b98a"), rgb("a8737a")
BRONZE, WATER = rgb("5f8a78"), rgb("4f7f93")


def crown(m, x, y, w, col, kind):
    """Gable over the street front, as wide as the house."""
    z = FRONT + 0.012
    a = w / 2
    if kind == "steps":
        n = 1 if ms.FAR else 4
        for k in range(n):
            m.box(x, y + k * 0.13, FRONT - 0.03, w * (1 - k / (n + 0.6)), 0.13 if n > 1 else 0.4, 0.09, col, top=STONE_L)
    else:
        q = [(-a, 0), (a, 0), (a * 0.86, 0.16), (a * 0.5, 0.26), (a * 0.4, 0.44), (0, 0.56), (-a * 0.4, 0.44), (-a * 0.5, 0.26), (-a * 0.86, 0.16)]
        m.face([(x + u, y + v, z) for u, v in q], col, jit=0.02)
        m.face([(x + u, y + v, z - 0.07) for u, v in q[::-1]], col, jit=0.02)
        for (u, v), (s, t) in zip(q[1:], q[2:] + q[:1]):
            if v or t:
                m.face([(x + u, y + v, z), (x + u, y + v, z - 0.07), (x + s, y + t, z - 0.07), (x + s, y + t, z)], STONE_L, jit=0.02)
    if not ms.FAR:
        m.pane(x, y + 0.12, z + 0.006, 0.11, 0.17, 0)
        # Loading beam in the gable, a finial on top.
        m.beam((x, y + 0.36, z), (x, y + 0.36, z + 0.1), 0.02, WOOD_D)
        top = y + (0.52 if kind == "steps" else 0.56)
        m.prism(x, top, z - 0.035, 0.022, 0.05, 6, STONE_L)
        m.prism(x, top + 0.05, z - 0.035, 0.03, 0.06, 6, STONE_L, top=0.0)


@dt.near
def shutters(m, x, w, floors, col):
    """Folded back beside the upper windows, laid out as Big.windows does."""
    n = max(1, round((w - 0.08) / 0.3))
    for f in range(floors - 1):
        for k in range(n):
            u = x + ((k + 0.5) / n - 0.5) * (w - 0.08)
            for s in (-1, 1):
                m.box(u + s * 0.115, 0.6 + f * FLOOR, FRONT + 0.012, 0.045, 0.24, 0.016, col, jit=0.03)


@dt.near
def timbers(m, x, w, floors, col=WOOD_D):
    """Framed walls: posts, rails and braces over the plaster."""
    z = FRONT + 0.008
    n = max(1, round((w - 0.08) / 0.3))
    for f in range(1, floors):
        y = f * FLOOR + 0.06
        for v in (y, y + 0.09, y + FLOOR - 0.04):
            m.box(x, v, z, w - 0.01, 0.026, 0.018, col)
        for k in range(n + 1):
            u = x + (k / n - 0.5) * (w - 0.04)
            m.box(u, y, z, 0.026, FLOOR - 0.03, 0.018, col)
        for s in (-1, 1):
            a = x + s * (w / 2 - 0.02)
            m.beam((a, y + 0.1, z), (a - s * 0.07, y + 0.38, z), 0.02, col)


@dt.near
def front(m, x, w, h, floors, col, look, shop, plain):
    """What sets one house apart from the next."""
    z = FRONT
    pale = blend(col, WHITE, 0.45)
    if look == "timber":
        timbers(m, x, w, floors)
    elif look == "shutters":
        shutters(m, x, w, floors, m.rng.choice((GREEN, BLUE, RED, WOOD)))
    elif look == "pilasters":
        for s in (-1, 1):
            m.box(x + s * (w / 2 - 0.035), 0.52, z + 0.008, 0.055, h - 0.58, 0.026, pale, jit=0.02)
        for f in range(2, floors):
            m.box(x, f * FLOOR + 0.04, z + 0.008, w - 0.02, 0.028, 0.03, pale, jit=0.02)
    elif look == "brick":
        dt.bricks(m, x, MID, w, DEEP, h, col, sides=(0, 2), thick=16)
    if look != "timber":
        # Corner stones on the two edges of the front.
        n = round((h - 0.52) / 0.11)
        for s in (-1, 1):
            for k in range(0 if look == "pilasters" else n):
                a = 0.075 if k % 2 else 0.045
                m.box(x + s * (w / 2 - a / 2 - 0.003), 0.52 + k * 0.11, z + 0.004, a, 0.095, 0.02, STONE_L, jit=0.05)
    # Ground floor of cut stone, flowers under a window or two.
    for k in range(1, 4):
        m.box(x, k * 0.12, z - 0.004, w - 0.006, 0.01, 0.014, blend(col, DARK, 0.35), jit=0.0)
    n = max(1, round((w - 0.08) / 0.3))
    for k in range(n):
        if m.rng.random() < 0.45:
            u = x + ((k + 0.5) / n - 0.5) * (w - 0.08)
            m.box(u, 0.545, z + 0.045, 0.17, 0.04, 0.05, WOOD_D, bottom=True)
            c = m.rng.choice(BLOOMS)
            for i in range(4):
                m.box(u + (i - 1.5) * 0.04, 0.585, z + 0.045, 0.035, 0.03, 0.045, c if i % 2 else ms.LEAF_A, jit=0.1)
    if shop:
        # Sign on an iron arm, wares outside, stripes on the blind.
        m.beam((x + w * 0.46, 0.62, z), (x + w * 0.46, 0.62, z + 0.15), 0.012, DARK)
        m.box(x + w * 0.46, 0.51, z + 0.095, 0.014, 0.1, 0.09, ml.GOLD, bottom=True)
        k = x - w * 0.12
        for i in range(-2, 3, 2):
            u, a = k + i * w * 0.104, w * 0.05
            m.face([(u - a, 0.315, z + 0.172), (u + a, 0.315, z + 0.172), (u + a, 0.395, z + 0.012), (u - a, 0.395, z + 0.012)], WHITE, jit=0.02)
    if plain:
        dt.lamp(m, x + w * 0.46, 0.4, z)
    m.box(x - w / 2 + 0.02, 0.04, z + 0.028, 0.022, h - 0.08, 0.022, ROOF_D)


BLOOMS = (rgb("b8433f"), rgb("d9b24a"), rgb("8c5a94"), rgb("d8d2c4"))


def house(m, x, w, floors, col, gable=None, shop=None, gate=False, look="pilasters"):
    """One house of a row, its middle at x."""
    # Side walls show at the ends of a row only.
    end = mb.GROUND[m.size][0] / 2 - 0.05
    m.fine = (0, 2) + ((1,) if x + w / 2 > end else ()) + ((3,) if x - w / 2 < -end else ())
    h = floors * FLOOR + 0.05 + m.rng.uniform(0.0, 0.08)
    m.block(x, MID, w - 0.004, DEEP, h, col)
    m.windows(x, MID, w, DEEP, floors - 1, y=0.6, every=0.3, w=0.15, h=0.24, sides=(0,), wall=col)
    m.windows(x, MID, w, DEEP, floors, every=0.36, w=0.15, sides=(1, 2, 3), wall=col)
    if gable:
        m.pitched(x, h, MID, w - 0.004, DEEP, 0.5, col, along="z", over=0.0, courses=6)
        crown(m, x, h, w * 0.98, col, gable)
    else:
        m.pitched(x, h, MID, w - 0.004, DEEP, 0.5, col, over=0.01, courses=7)
        if not ms.FAR:
            m.box(x, h - 0.05, FRONT + 0.02, w, 0.05, 0.07, STONE_L)
            n = max(1, round(w / 0.5))
            for k in range(n):
                u = x + ((k + 0.5) / n - 0.5) * w
                dt.dormer(m, u, h + 0.06, FRONT - 0.11, col, 0.2, 0.2, 0.32)
                dt.skylight(m, u, h, MID, DEEP, 0.5, 0.42, 0.13, 0.2, s=-1)
    if not ms.FAR:
        m.box(x, 0.49, FRONT + 0.006, w, 0.035, 0.03, STONE_L)
    if gate:
        ml.arch(m, x, 0.0, FRONT, 0.3, 0.42, 0, DARK, STONE_L)
    elif shop:
        m.awning(x - w * 0.12, FRONT, w * 0.52, shop)
        m.entry(x + w * 0.33, FRONT, w=0.14)
    else:
        n = max(1, round(w / 0.32)) - 1
        for k in range(n):
            m.pane(x - w / 2 + (k + 0.5) * w / (n + 1), 0.12, FRONT, 0.17, 0.25, 0)
        m.entry(x + w / 2 - w / (n + 1) / 2, FRONT, w=0.15)
    if ms.FAR:
        m.chimney(x + w * 0.32, h + 0.18, MID - 0.3, 0.42)
        return
    dt.pots(m, x + w * 0.32, h + 0.12, MID - 0.3, 0.14, 0.1, 0.46)
    front(m, x, w, h, floors, col, look, shop, not shop and not gate)
    m.pane(x - w * 0.3, 0.02, BACK, 0.15, 0.31, 2, WOOD_D)


def back(m, sheds=(), trees=()):
    """What stands behind a row, within the plot."""
    for x, w, col in sheds:
        m.block(x, -0.76, w, 0.4, 0.42, col)
        m.flat(x, 0.42, -0.76, w, 0.4)
        m.pane(x, 0.02, -0.96, 0.18, 0.28, 2, GREEN, WOOD_D)
        if not ms.FAR:
            m.box(x + w * 0.2, 0.43, -0.76, 0.12, 0.09, 0.14, STEEL)
            dt.bricks(m, x, -0.76, w, 0.4, 0.42, col, sides=(1, 2, 3))
    for x in trees:
        m.tree(x, -0.8, 0.15, 0.5)
    if ms.FAR or not (trees or sheds):
        return
    # Washing, barrels and boxes of the yard.
    x = trees[0] if trees else sheds[0][0] - math.copysign(sheds[0][1] / 2 + 0.36, sheds[0][0])
    a, b = (x - 0.32, x + 0.12)
    for u in (a, b):
        m.box(u, 0, -0.68, 0.018, 0.3, 0.018, WOOD_D)
    m.beam((a, 0.29, -0.68), (b, 0.29, -0.68), 0.006, WHITE)
    for k in range(4):
        m.box(a + 0.07 + k * 0.1, 0.17, -0.68, 0.07, 0.115, 0.008, m.rng.choice((WHITE, SKY, ROSE, CREAM)), bottom=True)
    dt.barrels(m, (x + 0.2, -0.64), (x + 0.24, -0.74))
    dt.crates(m, (x + 0.22, -0.88))


def terrace1_a(m):
    house(m, -0.55, 0.9, 4, ROSE, "scroll", GREEN, look="pilasters")
    house(m, 0.45, 1.1, 3, CREAM, look="timber")
    back(m, [(-0.6, 0.6, BRICK)], (0.5,))


def terrace2_a(m):
    house(m, 0, 2.0, 3, OCHRE, None, None, gate=True, look="shutters")
    back(m, [(0.68, 0.6, OCHRE)])


def terrace3_a(m):
    house(m, -0.67, 0.66, 3, SKY, "steps", RED, look="shutters")
    house(m, 0.0, 0.68, 4, SAND, "scroll", None)
    house(m, 0.67, 0.66, 3, SAGE, "steps", BLUE, look="quoins")
    back(m, [], (-0.5, 0.6))


def terrace1_b(m):
    x = -1.5
    for w, floors, col, gable, shop, look in ((0.72, 3, SAND, "steps", RED, "timber"), (0.8, 4, BRICK, "scroll", None, "brick"),
                                              (0.7, 3, SKY, "scroll", BLUE, "pilasters"), (0.78, 4, CREAM, "steps", GREEN, "shutters")):
        house(m, x + w / 2, w, floors, col, gable, shop, look=look)
        x += w
    back(m, [(-1.0, 0.7, BRICK)], (0.3, 1.1))


def terrace2_b(m):
    house(m, -0.55, 1.9, 4, SAGE, None, None, gate=True, look="pilasters")
    house(m, 0.95, 1.1, 3, PLUM, "scroll", GREEN, look="quoins")
    back(m, [(-1.2, 0.5, SAGE), (0.0, 0.5, SAGE)])


def terrace3_b(m):
    house(m, -1.0, 1.0, 3, CREAM, None, BLUE, look="timber")
    house(m, 0.0, 1.0, 4, OCHRE, "steps", None, look="pilasters")
    house(m, 1.0, 1.0, 3, ROSE, None, RED, look="shutters")
    back(m, [(0.9, 0.8, BRICK)], (-0.7,))


def corner(m, col, floors, shop, tower):
    m.fine = (0, 1, 2, 3)
    lo, side = -1.0, FRONT + 1.0
    mid = (lo + FRONT) / 2
    h = floors * FLOOR + 0.06
    m.block(mid, mid, side, side, h, col)
    m.hip(mid, h, mid, side, side, 0.55, over=0.04, courses=7)
    m.windows(mid, mid, side, side, floors - 1, y=0.6, every=0.33, w=0.16, h=0.24, sides=(0, 1), wall=col)
    m.windows(mid, mid, side, side, floors, sides=(2, 3), wall=col)
    m.box(mid, h - 0.05, mid, side + 0.06, 0.05, side + 0.06, STONE_L)
    m.box(mid, 0.49, mid, side + 0.03, 0.035, side + 0.03, STONE_L)
    for x in (-0.6, 0.0):
        m.awning(x, FRONT, 0.46, shop)
    for z in (0.35, -0.2, -0.7):
        m.pane(FRONT, 0.06, z, 0.38, 0.32, 1, GLASS_L, WOOD_D)
    if tower:
        # Round oriel on the corner with a pointed roof.
        n = 8 if ms.FAR else 14
        m.prism(FRONT - 0.12, 0.5, FRONT - 0.12, 0.22, h - 0.3, n, STONE_L, ms.WALL)
        m.prism(FRONT - 0.12, h + 0.2, FRONT - 0.12, 0.27, 0.6, n, BRONZE, top=0.03)
        if not ms.FAR:
            for f in range(1, floors):
                for a in (0.1, 0.8, 1.5):
                    m.box(FRONT - 0.12 + 0.2 * math.cos(a), f * FLOOR + 0.14, FRONT - 0.12 + 0.2 * math.sin(a), 0.09, 0.2, 0.09, DARK)
    m.entry(0.5, FRONT, w=0.2)
    if ms.FAR:
        m.chimney(-0.5, h + 0.2, -0.4, 0.4)
        m.chimney(0.4, h + 0.2, -0.5, 0.4)
        return
    for x, z in ((-0.5, -0.4), (0.4, -0.5)):
        dt.pots(m, x, h + 0.15, z, 0.18, 0.11, 0.42, n=3)
    dt.quoins(m, mid, mid, side, side, h, y=0.53, s=0.085)
    for f in range(2, floors):
        dt.ledge(m, mid, mid, side, side, f * FLOOR + 0.04, blend(col, WHITE, 0.45), 0.014, 0.028)
    for x in (-0.62, -0.05):
        dt.dormer(m, x, h + 0.1, FRONT - 0.16, col, 0.22, 0.2, 0.4)
    # Balconies on the side street, a sign and lamps by the door, cafe tables.
    for f in range(1, floors - 1):
        y = f * FLOOR + 0.12
        m.box(FRONT + 0.045, y, -0.2, 0.09, 0.025, 0.7, STONE_L, bottom=True)
        dt.rail(m, (FRONT + 0.08, -0.54), (FRONT + 0.08, 0.14), y + 0.025, 0.11, DARK, every=0.07, t=0.01)
    m.box(-0.3, 0.42, FRONT + 0.02, 1.1, 0.075, 0.03, blend(shop, DARK, 0.3))
    for k in range(9):
        m.box(-0.72 + k * 0.105, 0.44, FRONT + 0.037, 0.05 if k % 3 else 0.03, 0.035, 0.006, ml.GOLD)
    for x in (0.34, 0.66):
        dt.lamp(m, x, 0.4, FRONT)
    n = max(1, round((side - 0.08) / 0.33))
    for k in range(n):
        if k % 2 == 0:
            u = mid + ((k + 0.5) / n - 0.5) * (side - 0.08)
            m.box(u, 0.545, FRONT + 0.05, 0.17, 0.04, 0.05, WOOD_D, bottom=True)
            for i in range(4):
                m.box(u + (i - 1.5) * 0.04, 0.585, FRONT + 0.05, 0.035, 0.03, 0.045, BLOOMS[k // 2 % 4] if i % 2 else ms.LEAF_A, jit=0.1)


def corner1_a(m):
    corner(m, CREAM, 4, RED, True)


def corner2_a(m):
    corner(m, PLUM, 3, GREEN, False)


def fountain_a(m):
    """Three basins, and the three founders of the city back to back on top."""
    n = 10 if ms.FAR else 24
    m.stands_on(0, 0, 1.8, 1.8)
    for r, y, col in ((0.98, 0.0, PAVING), (0.9, 0.06, STONE_L)):
        m.prism(0, y, 0, r, 0.06, n, col)
    for r, y, h, col in ((0.8, 0.12, 0.2, STONE), (0.42, 0.3, 0.42, STONE_L), (0.24, 0.72, 0.3, STONE_L)):
        m.prism(0, y, 0, r, h, n, col, lid=False)
        m.prism(0, y + h - 0.05, 0, r * 0.99, 0.02, n, WATER)
        m.prism(0, y + h, 0, r * 1.04, 0.03, n, STONE_L, top=0.97, lid=False)
    m.prism(0, 1.0, 0, 0.13, 0.42, 8, STONE_D, top=0.85)
    for k in range(3):
        a = math.tau * k / 3 + 0.4
        x, z = 0.09 * math.cos(a), 0.09 * math.sin(a)
        m.prism(x, 1.4, z, 0.075, 0.34, 6, BRONZE, top=0.7)
        m.prism(x, 1.74, z, 0.05, 0.1, 6, BRONZE, top=0.6)
    m.pipe((0.02, 1.5, 0.02), (0.02, 2.1, 0.02), 0.025, ml.GOLD)
    if not ms.FAR:
        for k in range(8):
            a = math.tau * k / 8
            c, s = math.cos(a), math.sin(a)
            m.beam((0.4 * c, 0.72, 0.4 * s), (0.52 * c, 0.58, 0.52 * s), 0.018, WHITE)
            m.beam((0.52 * c, 0.58, 0.52 * s), (0.6 * c, 0.29, 0.6 * s), 0.022, WHITE)
            m.prism(0.6 * c, 0.29, 0.6 * s, 0.05, 0.006, 8, WHITE)
            m.box(0.8 * c, 0.12, 0.8 * s, 0.1, 0.27, 0.1, STONE_D)
            m.prism(0.8 * c, 0.39, 0.8 * s, 0.04, 0.05, 6, STONE_L, top=1.3)
            m.blob(0.8 * c, 0.47, 0.8 * s, 0.045, 0.045, 0.045, [STONE_L], sub=1, rough=0.0)
            a += math.tau / 16
            c, s = math.cos(a), math.sin(a)
            m.prism(0.31 * c, 0.42, 0.31 * s, 0.035, 0.24, 6, STONE, top=0.8)
            m.beam((0.23 * c, 1.02, 0.23 * s), (0.33 * c, 0.74, 0.33 * s), 0.014, WHITE)
        # Cloaks and arms of the founders, one with a scroll, one a wheel.
        for k in range(3):
            a = math.tau * k / 3 + 0.4
            c, s = math.cos(a), math.sin(a)
            m.beam((0.13 * c - 0.05 * s, 1.66, 0.13 * s + 0.05 * c), (0.2 * c - 0.03 * s, 1.54, 0.2 * s + 0.03 * c), 0.03, BRONZE)
            m.beam((0.13 * c + 0.05 * s, 1.66, 0.13 * s - 0.05 * c), (0.2 * c + 0.03 * s, 1.54, 0.2 * s - 0.03 * c), 0.03, BRONZE)
            m.prism(0.2 * c, 1.5, 0.2 * s, 0.035, 0.07, 6, ml.GOLD)
            m.prism(0.09 * c, 1.825, 0.09 * s, 0.06, 0.015, 8, BRONZE)
        for k in range(24):
            a = math.tau * k / 24
            m.box(0.85 * math.cos(a), 0.12, 0.85 * math.sin(a), 0.03, 0.02, 0.03, STONE_D)


MODELS = (terrace1_a, terrace2_a, terrace3_a, terrace1_b, terrace2_b, terrace3_b, corner1_a, corner2_a, fountain_a)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = {}
    for k, make in enumerate(MODELS):
        for far in (False, True):
            m = ml.build(make, 1200 + k, far)
            gx, gz = mb.GROUND[m.size]
            out = max(max(abs(p.x) - gx / 2, abs(p.y) - gz / 2) for p in m.v)
            o = m.make()
            obs[o.name] = o
            print("MODEL %-18s %.1f high, %.2f inside its ground, %5d tris" % (o.name, max(p.z for p in m.v), -out, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    print("wrote", OUT, OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
