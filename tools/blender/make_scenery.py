"""Builds the low-poly scenery models of the 3D view in Blender and writes
art/models/scenery.glb (one mesh per model, named as Scenery3D looks them up).

    blender -b --factory-startup -P tools/blender/make_scenery.py [-- preview.png]

Units: 1 = one map cell (20 m). Axes as in the game: x east, y up, z south;
`P()` turns them into Blender's. Things are taller and thicker than life,
because soldiers are drawn 6 times and vehicles 4.4 times bigger than life.

Every mesh carries, per face corner:
  colour   paint (sRGB numbers as picked, the shader reads them so) times
           baked ambient occlusion
  UV.x     part: 0 plain, 1 roof (takes the building's roof tint), 2 leaves
           (takes the tree's tint), 3 wall (takes the building's wall tint)
  UV.y     how much the wind moves it (0..1)
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art" / "models" / "scenery.glb"
PLAIN, ROOF, LEAF, WALL = 0.0, 1.0, 2.0, 3.0
# While True, building parts come out plain: the "_lod" models, for the
# camera far away.
FAR = False


def rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


STONE, STONE_D, STONE_L = rgb("8f897c"), rgb("6d685e"), rgb("aaa394")
PLASTER, PLASTER_D = rgb("d8ccb2"), rgb("b7a98c")
BRICK, BRICK_D = rgb("a0604a"), rgb("7d4838")
GRAVEL = rgb("8c877c")
CONCRETE, CONCRETE_D = rgb("a5a39b"), rgb("7e7c75")
WOOD, WOOD_D, WOOD_L = rgb("7a5a3c"), rgb("553e2a"), rgb("a78358")
ROOF_C = rgb("c8c8c8")  # tinted in the game
ROOF_D = rgb("969696")
GLASS, FRAME = rgb("2e3a42"), rgb("e4dcc8")
DUST, DUST_D = rgb("8b7a66"), rgb("6b5c4c")
DARK, SOOT = rgb("2a2723"), rgb("3a342e")
EARTH, EARTH_D = rgb("6e573c"), rgb("4f3d2a")
BARK, BARK_D = rgb("5f4a36"), rgb("4a392a")
LEAF_A, LEAF_B, LEAF_C = rgb("6f8f45"), rgb("86a552"), rgb("587a3b")
PINE_A, PINE_B, PINE_C = rgb("3f6a43"), rgb("4e7b4c"), rgb("33583a")
SAND, SAND_D = rgb("b49f73"), rgb("93805a")
METAL, RUST = rgb("71777a"), rgb("8a5638")
HAY, HAY_D = rgb("cfae5a"), rgb("a98a40")


def P(x, y, z):
    return Vector((x, -z, y))


class Model:
    """Faces with a colour, a part and a sway each."""

    def __init__(self, name, seed=1):
        self.name = name
        self.v, self.f = [], []  # f: (indices, colour, part, sway per corner)
        self.rng = random.Random(seed)
        # While False, new faces throw no shade: thin trim over the corner of a
        # large wall would otherwise darken all of it.
        self.casts = True
        self.thin = set()
        self.m = Matrix.Identity(4)

    # -- basics --
    def at(self, x=0, y=0, z=0, yaw=0.0, pitch=0.0, roll=0.0, s=1.0):
        """Everything added next is moved / turned (degrees) like this."""
        self.m = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Y")
                  @ Matrix.Rotation(math.radians(pitch), 4, "X") @ Matrix.Rotation(math.radians(roll), 4, "Z") @ Matrix.Scale(s, 4))
        return self

    def face(self, pts, col, part=PLAIN, sway=0.0, jit=0.05):
        k = 1.0 + self.rng.uniform(-jit, jit)
        i0 = len(self.v)
        for p in pts:
            q = self.m @ Vector(p)
            self.v.append(P(q.x, q.y, q.z))
        if not self.casts:
            self.thin.add(len(self.f))
        sw = sway if isinstance(sway, (list, tuple)) else [sway] * len(pts)
        self.f.append((list(range(i0, i0 + len(pts))), tuple(min(1.0, c * k) for c in col), part, sw))

    def box(self, x, y, z, sx, sy, sz, col, part=PLAIN, top=None, jit=0.05, taper=1.0, bottom=False, sway=0.0):
        """Centred on x, z; standing on y. `top` colours the lid."""
        a, b = sx / 2, sz / 2
        ta, tb = a * taper, b * taper
        lo = [(x - a, y, z - b), (x + a, y, z - b), (x + a, y, z + b), (x - a, y, z + b)]
        hi = [(x - ta, y + sy, z - tb), (x + ta, y + sy, z - tb), (x + ta, y + sy, z + tb), (x - ta, y + sy, z + tb)]
        for k in range(4):
            n = (k + 1) % 4
            self.face([lo[n], lo[k], hi[k], hi[n]], col, part, sway, jit)
        self.face([hi[3], hi[2], hi[1], hi[0]], top or col, part, sway, jit)
        if bottom:
            self.face(lo, col, part, sway, jit)

    def prism(self, x, y, z, r, h, n, col, part=PLAIN, top=1.0, lid=True, jit=0.05, turn=0.0, lid_col=None, sway=0.0, sway_top=None):
        """Upright n-sided cylinder / cone (top = 0)."""
        st = sway if sway_top is None else sway_top
        lo = [(x + r * math.cos(turn + math.tau * k / n), y, z + r * math.sin(turn + math.tau * k / n)) for k in range(n)]
        hi = [(x + r * top * math.cos(turn + math.tau * k / n), y + h, z + r * top * math.sin(turn + math.tau * k / n)) for k in range(n)]
        for k in range(n):
            m = (k + 1) % n
            if top <= 0.001:
                self.face([lo[m], lo[k], (x, y + h, z)], col, part, [sway, sway, st], jit)
            else:
                self.face([lo[m], lo[k], hi[k], hi[m]], col, part, [sway, sway, st, st], jit)
        if lid and top > 0.001:
            self.face(hi[::-1], lid_col or col, part, st, jit)

    def lying(self, x, y, z, r, length, n, col, ends=None, jit=0.06):
        """Cylinder along x, its axis at height y."""
        ring = [(math.cos(math.tau * (k + 0.5) / n) * r, math.sin(math.tau * (k + 0.5) / n) * r) for k in range(n)]
        a, b = x - length / 2, x + length / 2
        for k in range(n):
            u, w = ring[k], ring[(k + 1) % n]
            self.face([(a, y + w[0], z + w[1]), (b, y + w[0], z + w[1]), (b, y + u[0], z + u[1]), (a, y + u[0], z + u[1])], col, jit=jit)
        self.face([(a, y + u[0], z + u[1]) for u in ring[::-1]], ends or col, jit=jit)
        self.face([(b, y + u[0], z + u[1]) for u in ring], ends or col, jit=jit)

    def blob(self, x, y, z, rx, ry, rz, cols, part=PLAIN, sub=1, rough=0.12, sway=0.0, flat=None, jit=0.07):
        """Lumpy ball; lower faces take cols[-1], upper ones cols[0]. `flat`
        cuts it off at that height."""
        vs, fs = ico(sub)
        off = [1.0 + self.rng.uniform(-rough, rough) for _ in vs]
        pts = []
        for v, o in zip(vs, off):
            p = [x + v[0] * rx * o, y + v[1] * ry * o, z + v[2] * rz * o]
            if flat is not None:
                p[1] = max(p[1], flat)
            pts.append(tuple(p))
        for f in fs:
            up = sum(vs[i][1] for i in f) / 3.0
            if flat is not None and all(pts[i][1] <= flat + 1e-6 for i in f):
                continue
            c = cols[0] if up > 0.45 else (cols[1 % len(cols)] if up > -0.2 else cols[-1])
            self.face([pts[i] for i in f], c, part, sway, jit)

    # -- building parts --
    def window(self, x, y, z, w, h, side, col=GLASS, frame=FRAME, lit=False):
        """On a wall facing `side`: 0 south, 1 east, 2 north, 3 west; x, z on
        the wall's surface, y its sill."""
        if FAR and side in (1, 2, 3):
            return
        keep = self.m.copy()
        self.m = self.m @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians([0, 90, 180, 270][side]), 4, "Y")
        t, d = 0.014, 0.012
        self.face([(-w / 2, 0, 0.004), (w / 2, 0, 0.004), (w / 2, h, 0.004), (-w / 2, h, 0.004)], col, jit=0.15)
        if FAR:
            self.m = keep
            return
        self.box(0, h, d / 2, w + 2 * t, t, d + 0.004, frame)
        self.box(0, -t * 1.3, d / 2 + 0.004, w + 3 * t, t * 1.3, d + 0.012, frame)
        for sx in (-1, 1):
            self.box(sx * (w / 2 + t / 2), 0, d / 2, t, h, d, frame)
        if w > 0.05:
            self.box(0, 0, d / 3, t * 0.6, h, d * 0.6, frame)
        self.m = keep

    def door(self, x, z, w, h, side, col=WOOD_D, y=0.0):
        if FAR:
            return
        keep = self.m.copy()
        self.m = self.m @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians([0, 90, 180, 270][side]), 4, "Y")
        self.box(0, 0, 0.006, w, h, 0.012, col)
        self.box(0, h, 0.012, w + 0.04, 0.018, 0.03, FRAME)
        self.box(0, 0, 0.03, w + 0.05, 0.02, 0.06, STONE)
        self.m = keep

    def gable(self, x, y, z, lx, lz, rise, over=0.035, courses=6, wall=PLASTER, along="x", part=ROOF, col=ROOF_C, wall_part=WALL):
        """Pitched roof over a lx × lz box, ridge along `along`."""
        courses = 1 if FAR else courses
        keep = self.m.copy()
        self.m = self.m @ Matrix.Translation((x, y, z))
        if along == "z":
            self.m = self.m @ Matrix.Rotation(math.radians(90), 4, "Y")
            lx, lz = lz, lx
        h, d = lx / 2 + over, lz / 2
        for sx in (-1, 1):
            tri = [(sx * lx / 2, 0, d), (sx * lx / 2, 0, -d), (sx * lx / 2, rise, 0)]
            self.face(tri if sx > 0 else [tri[1], tri[0], tri[2]], wall, wall_part)
        slope = rise / d
        for s in (-1, 1):
            for c in range(courses):
                z0, z1 = (d + over) * (1 - c / courses), (d + over) * (1 - (c + 1) / courses)
                y0, y1 = rise - z0 * slope, rise - z1 * slope
                lip = 0.014
                a = [(-h, y0 + lip, s * z0), (h, y0 + lip, s * z0), (h, y1 + lip * 0.35, s * z1), (-h, y1 + lip * 0.35, s * z1)]
                self.face(a if s > 0 else a[::-1], col, part, jit=0.06)
                e = [(-h, y0 - 0.004, s * z0), (h, y0 - 0.004, s * z0), (h, y0 + lip, s * z0), (-h, y0 + lip, s * z0)]
                self.face(e if s > 0 else e[::-1], ROOF_D, part)
            if FAR:
                continue
            for sx in (-1, 1):
                q = [(sx * h, -over * slope - 0.012, s * (d + over)), (sx * h, rise - 0.012, 0), (sx * h, rise + 0.012, 0), (sx * h, -over * slope + 0.014, s * (d + over))]
                self.face(q if s * sx > 0 else q[::-1], ROOF_D, part)
            # Underside, so the eaves throw their shade.
            u = [(-h, -over * slope - 0.006, s * (d + over)), (h, -over * slope - 0.006, s * (d + over)), (h, 0, s * d), (-h, 0, s * d)]
            self.face(u[::-1] if s > 0 else u, WOOD_D)
        self.box(0, rise + 0.002, 0, 2 * h, 0.022, 0.035, ROOF_D, part)
        self.m = keep

    def hip(self, x, y, z, lx, lz, rise, over=0.035, courses=6, part=ROOF, col=ROOF_C):
        courses = 1 if FAR else courses
        a0, b0 = lx / 2 + over, lz / 2 + over
        run = min(a0, b0)
        for c in range(courses):
            t0, t1 = c / courses, (c + 1) / courses
            r0 = [(a0 - run * t0), (b0 - run * t0)]
            r1 = [(a0 - run * t1), (b0 - run * t1)]
            y0, y1 = y + rise * t0 + 0.014, y + rise * t1 + 0.005
            lo = [(x - r0[0], y0, z - r0[1]), (x + r0[0], y0, z - r0[1]), (x + r0[0], y0, z + r0[1]), (x - r0[0], y0, z + r0[1])]
            hi = [(x - r1[0], y1, z - r1[1]), (x + r1[0], y1, z - r1[1]), (x + r1[0], y1, z + r1[1]), (x - r1[0], y1, z + r1[1])]
            for k in range(4):
                n = (k + 1) % 4
                self.face([lo[n], lo[k], hi[k], hi[n]], col, part, jit=0.06)
                dn = [(p[0], p[1] - 0.018, p[2]) for p in (lo[k], lo[n])]
                self.face([dn[1], dn[0], lo[k], lo[n]], ROOF_D, part)
        r = abs(a0 - b0)
        if r > 0.02:
            self.box(x, y + rise, z, 2 * r + 0.03 if a0 > b0 else 0.035, 0.02, 0.035 if a0 > b0 else 2 * r + 0.03, ROOF_D, part)

    def floor(self, x0, x1, z0, z1, y, col, n=4):
        """Level ground or roof in n × n parts, so its shaded corners do not
        darken all of it."""
        for i in range(n):
            for j in range(n):
                a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
                c, d = z0 + (z1 - z0) * j / n, z0 + (z1 - z0) * (j + 1) / n
                self.face([(a, y, d), (b, y, d), (b, y, c), (a, y, c)], col, jit=0.02)

    def flat_roof(self, x, y, z, lx, lz, col=GRAVEL, lip=0.045, edge=CONCRETE):
        up = y + 0.006  # clear of the lid of the walls below
        self.floor(x - lx / 2, x + lx / 2, z - lz / 2, z + lz / 2, up, col)
        t = 0.03
        for s in (-1, 1):
            self.box(x, y - 0.01, z + s * (lz / 2 - t / 2 + 0.008), lx + 0.016, lip + 0.01, t, edge)
            self.box(x + s * (lx / 2 - t / 2 + 0.008), y - 0.01, z, t, lip + 0.01, lz - 2 * t + 0.016, edge)

    def chimney(self, x, y, z, h, col=BRICK):
        self.box(x, y, z, 0.06, h, 0.06, col)
        self.box(x, y + h, z, 0.075, 0.015, 0.075, STONE_D, top=DARK)

    def rubble(self, x, z, rx, rz, h, n, cols, size=(0.03, 0.09), heap=(DUST, DUST, DUST_D)):
        """A heap of broken pieces."""
        self.blob(x, 0, z, rx, h, rz, list(heap), sub=2, rough=0.22, flat=0.0, jit=0.16)
        keep = self.m.copy()
        for _ in range(n):
            a, r = self.rng.uniform(0, math.tau), math.sqrt(self.rng.random())
            px, pz = x + math.cos(a) * rx * r, z + math.sin(a) * rz * r
            s = self.rng.uniform(*size)
            y = h * max(0.0, 1 - r * r) * 0.85
            self.m = keep @ Matrix.Translation((px, y, pz)) @ Matrix.Rotation(self.rng.uniform(0, 6), 4, "Y") @ Matrix.Rotation(self.rng.uniform(-0.6, 0.6), 4, "X")
            self.box(0, -s * 0.3, 0, s * self.rng.uniform(0.8, 1.6), s * 0.7, s, self.rng.choice(cols), jit=0.12)
        self.m = keep

    def beam(self, a, b, t, col):
        """Square timber from a to b."""
        if FAR:
            return
        va, vb = Vector(a), Vector(b)
        d = vb - va
        keep = self.m.copy()
        self.m = self.m @ Matrix.Translation(va) @ d.to_track_quat("Y", "Z").to_matrix().to_4x4()
        self.box(0, 0, 0, t, d.length, t, col, bottom=True)
        self.m = keep

    def wall_stub(self, a, b, y0, y1, t, col, steps=4, part=WALL, top=BRICK_D):
        """Broken-off wall from a to b (x, z), its top jagged between y0, y1."""
        for k in range(steps):
            u, w = k / steps, (k + 1) / steps
            m = (u + w) / 2
            x, z = a[0] + (b[0] - a[0]) * m, a[1] + (b[1] - a[1]) * m
            h = self.rng.uniform(y0, y1)
            dx, dz = abs(b[0] - a[0]) / steps, abs(b[1] - a[1]) / steps
            self.box(x, 0, z, max(dx, t), h, max(dz, t), col, part, top=top, jit=0.09)

    # -- output --
    def make(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], [f[0] for f in self.f])
        ao = self.occlusion()
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv = me.uv_layers.new(name="UVMap")
        k = 0
        for f in self.f:
            for j in range(len(f[0])):
                o = ao[f[0][j]]
                col.data[k].color = (f[1][0] * o, f[1][1] * o, f[1][2] * o, 1.0)
                uv.data[k].uv = (f[2], 1.0 - f[3][j])  # the exporter flips v
                k += 1
        me.color_attributes.active_color = col
        me.validate()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob

    def occlusion(self, rays=40, reach=0.4):
        """How open to the sky each corner is, the ground plane included."""
        tree = BVHTree.FromPolygons(self.v, [f[0] for k, f in enumerate(self.f) if k not in self.thin])
        rng = random.Random(5)
        dirs = []
        while len(dirs) < rays:
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1)))
            if d.length > 0.01:
                dirs.append(d.normalized())
        out = [1.0] * len(self.v)
        for f in self.f:
            p = [self.v[i] for i in f[0]]
            n = (p[1] - p[0]).cross(p[2] - p[0])
            if n.length < 1e-9:
                continue
            n.normalize()
            mid = sum(p, Vector()) / len(p)
            for i in f[0]:
                at = self.v[i].lerp(mid, 0.06) + n * 0.004
                open_, all_ = 0.0, 0.0
                for d in dirs:
                    if d.dot(n) < 0:
                        d = -d
                    w = d.dot(n)
                    all_ += w
                    dist = reach
                    if d.z < 0:
                        dist = min(dist, max(0.0, at.z) / -d.z)
                    hit = tree.ray_cast(at, d, reach)
                    if hit[0] is not None:
                        dist = min(dist, hit[3])
                    open_ += w * min(1.0, dist / reach)
                o = open_ / all_ if all_ else 1.0
                out[i] = 0.42 + 0.58 * min(1.0, o * 1.12)
        return out


_ICO = {}


def ico(sub):
    if sub in _ICO:
        return _ICO[sub]
    t = (1 + math.sqrt(5)) / 2
    v = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    v = [tuple(Vector(p).normalized()) for p in v]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(sub):
        mid, g = {}, []

        def half(a, b):
            k = (min(a, b), max(a, b))
            if k not in mid:
                v.append(tuple((Vector(v[a]) + Vector(v[b])).normalized()))
                mid[k] = len(v) - 1
            return mid[k]
        for a, b, c in f:
            ab, bc, ca = half(a, b), half(b, c), half(c, a)
            g += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        f = g
    _ICO[sub] = (v, f)
    return _ICO[sub]


# --- Trees ------------------------------------------------------------------

def pine(name, h, r, layers, seed, sides=9):
    m = Model(name, seed)
    m.prism(0, 0, 0, 0.045, h * 0.35, 5, BARK, top=0.7, lid=False)
    y = h * 0.16
    for k in range(layers):
        t = k / layers
        lr = r * (1 - t) ** 0.8 * m.rng.uniform(0.92, 1.05)
        lh = h * (0.42 - 0.12 * t)
        col = [PINE_C, PINE_A, PINE_B][min(2, int(t * 3))]
        turn = m.rng.uniform(0, 1)
        # Drooping skirt: a star of points, short and long.
        lo, up = [], (0, min(h, y + lh), 0)
        for s in range(sides * 2):
            a = turn + math.tau * s / (sides * 2)
            q = lr * (1.0 if s % 2 == 0 else 0.74) * m.rng.uniform(0.92, 1.06)
            lo.append((math.cos(a) * q, y - (0.03 if s % 2 == 0 else -0.012), math.sin(a) * q))
        for s in range(sides * 2):
            n = (s + 1) % (sides * 2)
            sw = (y / h) ** 1.5
            m.face([lo[n], lo[s], up], col, LEAF, [sw, sw, min(1.0, ((y + lh) / h) ** 1.5)], 0.1)
        m.face(lo, PINE_C, LEAF, (y / h) ** 1.5)
        y += h * (0.84 / layers) * (1.0 - 0.18 * t)
    return m


def pine_lod(name, h, r, seed):
    m = Model(name, seed)
    for k, (y, lr, lh) in enumerate([(0.14, 1.0, 0.55), (0.45, 0.66, 0.55)]):
        m.prism(0, y * h, 0, r * lr, lh * h, 6, [PINE_A, PINE_B][k], LEAF, top=0.0, jit=0.1, turn=k * 0.5, sway=y, sway_top=1.0)
    return m


def broad(name, h, blobs, seed, cols=(LEAF_B, LEAF_A, LEAF_C), sub=1):
    m = Model(name, seed)
    if sub > 0:
        m.prism(0, 0, 0, 0.04, h * 0.55, 5, BARK, top=0.6, lid=False)
        for a in (0.4, 2.5, 4.4):
            m.beam((0, h * 0.3, 0), (math.cos(a) * 0.13, h * 0.58, math.sin(a) * 0.13), 0.02, BARK_D)
    for (x, y, z, r, ry) in blobs:
        m.blob(x, y * h, z, r, ry * h, r, list(cols), LEAF, sub=sub, rough=0.13, sway=y ** 1.4, jit=0.09)
    return m


OAK = [(0, 0.66, 0, 0.27, 0.3), (0.16, 0.5, 0.08, 0.18, 0.2), (-0.15, 0.55, -0.1, 0.19, 0.2), (-0.06, 0.48, 0.17, 0.17, 0.18), (0.08, 0.6, -0.17, 0.16, 0.18)]
ELM = [(0, 0.72, 0, 0.2, 0.26), (0.09, 0.5, 0.06, 0.18, 0.2), (-0.1, 0.52, 0.0, 0.17, 0.2), (0.02, 0.5, -0.1, 0.16, 0.18)]
POPLAR = [(0, 0.5, 0, 0.13, 0.32), (0.01, 0.76, 0.01, 0.1, 0.22)]


def trees():
    out = [pine("pine_a", 1.05, 0.27, 5, 1), pine("pine_b", 0.82, 0.24, 4, 2), pine("pine_c", 1.2, 0.25, 6, 3),
           broad("broad_a", 0.85, OAK, 4), broad("broad_b", 0.95, ELM, 5, (rgb("94a44c"), rgb("7c9040"), rgb("627636"))),
           broad("broad_c", 1.15, POPLAR, 6, (rgb("7f9f55"), rgb("6b8c49"), rgb("54743c")))]
    out += [pine_lod("pine_a_lod", 1.05, 0.27, 1), pine_lod("pine_b_lod", 0.82, 0.24, 2), pine_lod("pine_c_lod", 1.2, 0.25, 3),
            broad("broad_a_lod", 0.85, [(0, 0.58, 0, 0.32, 0.36)], 4, sub=0),
            broad("broad_b_lod", 0.95, [(0, 0.6, 0, 0.25, 0.36)], 5, (rgb("94a44c"), rgb("7c9040"), rgb("627636")), sub=0),
            broad("broad_c_lod", 1.15, [(0, 0.55, 0, 0.14, 0.42)], 6, (rgb("7f9f55"), rgb("6b8c49"), rgb("54743c")), sub=0)]
    b = Model("bush", 7)
    for (x, z, r) in [(0, 0, 0.13), (0.1, 0.05, 0.09), (-0.09, 0.06, 0.1)]:
        b.blob(x, r * 0.5, z, r, r * 0.85, r, [LEAF_A, LEAF_C, PINE_C], LEAF, sub=1, rough=0.18, sway=0.15, flat=0.0, jit=0.1)
    out.append(b)
    s = Model("stump", 8)
    s.prism(0, 0, 0, 0.05, 0.09, 7, BARK, top=0.85, lid_col=WOOD_L)
    for a in (0.3, 2.2, 4.0):
        s.beam((0, 0.03, 0), (math.cos(a) * 0.1, 0.0, math.sin(a) * 0.1), 0.03, BARK_D)
    out.append(s)
    return out


# --- Buildings ----------------------------------------------------------------
# Footprints: 1 × 1, 2 × 1 (long side along x) and 2 × 2 cells, centred on the
# origin; fronts face south (+z), where the camera looks from.

def row(m, x0, x1, n, y, z, side, w=0.075, h=0.12, **kw):
    for k in range(n):
        u = x0 + (x1 - x0) * (k + 0.5) / n
        if side in (0, 2):
            m.window(u, y, z, w, h, side, **kw)
        else:
            m.window(z, y, u, w, h, side, **kw)


def body(m, x, z, lx, lz, h, col, base=STONE_D, y=0.0, part=WALL):
    m.box(x, y, z, lx + 0.02, 0.05, lz + 0.02, base)
    m.box(x, y + 0.05, z, lx, h - 0.05, lz, col, part)


def house(name, seed, lx, lz, h, rise, wall, floors=2, roof="gable", along="x", courses=6, chimneys=1, porch=False, timber=False):
    m = Model(name, seed)
    body(m, 0, 0, lx, lz, h, wall)
    n = max(2, round(lx / 0.24))
    for f in range(floors):
        y = 0.1 + f * (h - 0.04) / floors
        wh = min(0.13, (h / floors) * 0.5)
        for side, z in ((0, lz / 2), (2, -lz / 2)):
            for k in range(n):
                if f == 0 and side == 0 and k == n // 2:
                    continue
                m.window(-lx / 2 + lx * (k + 0.5) / n, y, z, 0.08, wh, side)
        nz = max(1, round(lz / 0.3))
        for side, x in ((1, lx / 2), (3, -lx / 2)):
            for k in range(nz):
                m.window(x, y, -lz / 2 + lz * (k + 0.5) / nz, 0.08, wh, side)
    m.door(-lx / 2 + lx * (n // 2 + 0.5) / n, lz / 2, 0.1, 0.2, 0, y=0.02)
    if timber:
        for x in [-lx / 2 + lx * k / n for k in range(n + 1)]:
            for z in (lz / 2, -lz / 2):
                m.box(x, 0.05, z, 0.022, h - 0.05, 0.02, WOOD_D)
        for z in (lz / 2, -lz / 2):
            m.box(0, h * 0.5, z, lx + 0.02, 0.022, 0.022, WOOD_D)
        for x in (lx / 2, -lx / 2):
            m.box(x, h * 0.5, 0, 0.022, 0.022, lz + 0.02, WOOD_D)
    if roof == "gable":
        m.gable(0, h, 0, lx, lz, rise, wall=wall, along=along, courses=courses)
        ends = lx / 2 - 0.09
    else:
        m.hip(0, h, 0, lx, lz, rise, courses=courses)
        ends = lx / 2 - 0.2
    for k in range(chimneys):
        s = -1 if k else 1
        m.chimney(s * ends, h + rise * 0.35, -0.08, rise * 0.65 + 0.06)
    if porch:
        x = -lx / 2 + lx * (n // 2 + 0.5) / n
        for s in (-1, 1):
            m.box(x + s * 0.1, 0, lz / 2 + 0.1, 0.02, 0.24, 0.02, WOOD_L)
        m.at(x, 0.24, lz / 2 + 0.06, pitch=14)
        m.box(0, 0, 0, 0.26, 0.02, 0.15, ROOF_C, ROOF)
        m.at()
    return m


def buildings():
    out = []
    out.append(house("b11_a", 11, 0.76, 0.56, 0.44, 0.27, PLASTER, porch=True))
    out.append(house("b11_b", 12, 0.66, 0.66, 0.5, 0.24, BRICK, roof="hip", courses=5))
    m = house("b11_c", 13, 0.52, 0.72, 0.4, 0.27, PLASTER_D, along="z", timber=True)
    out.append(m)
    # Cottage with a wing.
    m = Model("b11_d", 14)
    body(m, 0.0, -0.1, 0.78, 0.44, 0.34, STONE_L)
    body(m, -0.19, 0.22, 0.38, 0.34, 0.32, STONE_L)
    m.gable(0, 0.34, -0.1, 0.78, 0.44, 0.24, wall=STONE_L)
    m.gable(-0.19, 0.32, 0.16, 0.38, 0.46, 0.2, wall=STONE_L, along="z", courses=5)
    m.window(-0.19, 0.12, 0.39, 0.1, 0.12, 0)
    row(m, 0.02, 0.38, 2, 0.12, 0.12, 0)
    m.door(0.19, 0.12, 0.09, 0.2, 0, y=0.02)
    row(m, -0.3, 0.1, 2, 0.12, 0.39, 1)
    row(m, -0.36, 0.36, 3, 0.12, -0.32, 2)
    m.chimney(0.3, 0.42, -0.14, 0.24, STONE_D)
    out.append(m)
    # Garage / workshop with a flat roof.
    m = Model("b11_e", 15)
    body(m, 0, 0, 0.78, 0.68, 0.38, CONCRETE)
    m.flat_roof(0, 0.38, 0, 0.78, 0.68)
    for x in (-0.19, 0.19):
        m.box(x, 0.02, 0.342, 0.28, 0.25, 0.014, METAL)
        for k in range(5):
            m.box(x, 0.05 + k * 0.045, 0.35, 0.27, 0.008, 0.01, rgb("565c5f"))
    row(m, -0.3, 0.3, 3, 0.2, 0.39, 1, h=0.08)
    row(m, -0.3, 0.3, 3, 0.2, -0.39, 3, h=0.08)
    m.box(0.2, 0.38, -0.15, 0.16, 0.08, 0.14, METAL)
    m.prism(-0.22, 0.38, -0.12, 0.05, 0.07, 8, METAL, lid_col=DARK)
    out.append(m)

    # 2 × 1
    out.append(house("b21_a", 21, 1.66, 0.6, 0.46, 0.3, PLASTER, chimneys=2, courses=7, porch=True))
    for x in (-0.45, 0.45):
        m = out[-1]
        m.box(x, 0.46, 0.2, 0.17, 0.2, 0.16, PLASTER, WALL)
        m.window(x, 0.52, 0.28, 0.08, 0.1, 0)
        m.gable(x, 0.66, 0.14, 0.17, 0.28, 0.09, over=0.02, courses=3, along="z")
    # Barn.
    m = Model("b21_b", 22)
    m.box(0, 0, 0, 1.62, 0.07, 0.72, STONE_D)
    m.box(0, 0.07, 0, 1.6, 0.37, 0.7, rgb("8a4a38"), WALL)
    for k in range(17):
        x = -0.8 + 1.6 * k / 16
        for z in (0.352, -0.352):
            m.box(x, 0.07, z, 0.018, 0.37, 0.012, rgb("6e392b"))
    for x in (-0.38, 0.38):
        m.box(x, 0.02, 0.36, 0.36, 0.34, 0.02, WOOD_D)
        for s in (-1, 1):
            m.beam((x - s * 0.16, 0.04, 0.374), (x + s * 0.16, 0.34, 0.374), 0.018, FRAME)
        m.box(x, 0.36, 0.366, 0.4, 0.02, 0.03, FRAME)
    m.gable(0, 0.44, 0, 1.6, 0.7, 0.36, wall=rgb("8a4a38"), courses=8, over=0.05)
    for s in (-1, 1):
        m.window(s * 0.8, 0.5, 0, 0.12, 0.14, 1 if s > 0 else 3, col=DARK)
    out.append(m)
    # Terrace of three.
    m = Model("b21_c", 23)
    for k, (c, h) in enumerate([(BRICK, 0.52), (PLASTER, 0.56), (rgb("b9a58a"), 0.5)]):
        x = -0.56 + k * 0.56
        body(m, x, 0, 0.55, 0.62, h, c)
        for f in (0.1, 0.33):
            for dx in (-0.13, 0.13):
                if f == 0.1 and dx > 0:
                    continue
                m.window(x + dx, f, 0.31, 0.09, 0.12, 0)
            for dx in (-0.13, 0.13):
                m.window(x + dx, f, -0.31, 0.09, 0.12, 2)
        m.door(x + 0.13, 0.31, 0.1, 0.2, 0, y=0.02)
        m.gable(x, h, 0, 0.55, 0.62, 0.26, wall=c, over=0.008)
        m.chimney(x + 0.21, h + 0.12, -0.1, 0.2)
    out.append(m)
    # Warehouse with a low sheet-metal roof.
    m = Model("b21_d", 24)
    body(m, 0, 0, 1.7, 0.74, 0.44, CONCRETE)
    m.gable(0, 0.44, 0, 1.7, 0.74, 0.14, wall=CONCRETE, courses=3, over=0.03)
    for k in range(18):
        x = -0.8 + 1.6 * k / 17
        for s in (-1, 1):
            m.beam((x, 0.44 + 0.012, s * 0.37), (x, 0.44 + 0.152, 0), 0.012, ROOF_D)
    for x in (-0.55, 0.0, 0.55):
        m.box(x, 0.06, 0.374, 0.32, 0.26, 0.016, METAL)
        for k in range(5):
            m.box(x, 0.09 + k * 0.045, 0.384, 0.31, 0.008, 0.01, rgb("565c5f"))
        m.box(x, 0, 0.42, 0.36, 0.05, 0.1, CONCRETE_D)
    row(m, -0.8, 0.8, 8, 0.28, -0.37, 2, h=0.08)
    out.append(m)
    # School / office: flat roof.
    m = Model("b21_e", 25)
    body(m, 0, 0, 1.64, 0.62, 0.62, rgb("c2b494"))
    for f in (0.1, 0.36):
        row(m, -0.78, 0.78, 8, f, 0.31, 0, w=0.1, h=0.14)
        row(m, -0.78, 0.78, 8, f, -0.31, 2, w=0.1, h=0.14)
        row(m, -0.26, 0.26, 2, f, 0.82, 1)
        row(m, -0.26, 0.26, 2, f, -0.82, 3)
    m.box(0, 0, 0.34, 0.24, 0.3, 0.08, STONE_L)
    m.door(0, 0.38, 0.14, 0.22, 0, y=0.0)
    m.flat_roof(0, 0.62, 0, 1.64, 0.62)
    m.box(-0.5, 0.62, -0.05, 0.22, 0.12, 0.2, CONCRETE)
    m.box(0.35, 0.62, 0.05, 0.14, 0.07, 0.12, METAL)
    m.box(0.58, 0.62, 0.05, 0.14, 0.07, 0.12, METAL)
    out.append(m)

    # 2 × 2
    # Farm: a U round a yard.
    m = Model("b22_a", 31)
    w = PLASTER_D
    body(m, 0, -0.6, 1.72, 0.5, 0.42, w)
    body(m, -0.62, 0.24, 0.48, 1.18, 0.36, STONE_L)
    body(m, 0.62, 0.24, 0.48, 1.18, 0.36, rgb("8a4a38"))
    m.gable(0, 0.42, -0.6, 1.72, 0.5, 0.28, wall=w, courses=6)
    m.gable(-0.62, 0.36, 0.24, 0.48, 1.18, 0.22, wall=STONE_L, along="z", courses=5)
    m.gable(0.62, 0.36, 0.24, 0.48, 1.18, 0.22, wall=rgb("8a4a38"), along="z", courses=5)
    row(m, -0.36, 0.36, 3, 0.16, -0.35, 0)
    m.door(0.0, -0.35, 0.1, 0.2, 0, y=0.02)
    row(m, -0.8, 0.8, 6, 0.16, -0.85, 2)
    for z in (-0.05, 0.3, 0.62):
        m.window(-0.38, 0.14, z, 0.08, 0.11, 1)
        m.window(-0.86, 0.14, z, 0.08, 0.11, 3)
    for z in (0.05, 0.5):
        m.box(0.376, 0.02, z, 0.014, 0.26, 0.26, WOOD_D)
        m.box(0.866, 0.02, z, 0.014, 0.26, 0.26, WOOD_D)
    m.window(-0.62, 0.14, 0.83, 0.1, 0.12, 0)
    m.box(0.62, 0.02, 0.835, 0.26, 0.26, 0.014, WOOD_D)
    m.floor(-0.38, 0.38, -0.34, 0.8, 0.006, rgb("94805f"))
    m.chimney(-0.5, 0.54, -0.64, 0.24)
    m.prism(0.12, 0, 0.35, 0.09, 0.07, 9, STONE_D, lid_col=GLASS)
    m.lying(-0.2, 0.07, 0.62, 0.07, 0.16, 9, HAY, HAY_D)
    out.append(m)
    # Works: saw-tooth roof and a stack.
    m = Model("b22_b", 32)
    body(m, 0, 0.05, 1.7, 1.55, 0.5, BRICK)
    for k in range(4):
        z1 = 0.825 - k * 0.3875
        z0 = z1 - 0.3875
        y0, y1 = 0.5, 0.72
        m.face([(-0.86, y0, z1), (0.86, y0, z1), (0.86, y1, z0), (-0.86, y1, z0)], ROOF_C, ROOF)
        m.face([(0.86, y0, z0), (-0.86, y0, z0), (-0.86, y1, z0), (0.86, y1, z0)], GLASS)
        m.face([(0.86, y0, z1), (0.86, y0, z0), (0.86, y1, z0)], BRICK_D)
        m.face([(-0.86, y0, z0), (-0.86, y0, z1), (-0.86, y1, z0)], BRICK_D)
        for x in (-0.43, 0.0, 0.43):
            m.beam((x, y0 + 0.004, z1), (x, y1 + 0.004, z0), 0.014, ROOF_D)
    row(m, -0.8, 0.0, 3, 0.18, 0.825, 0, w=0.16, h=0.18)
    m.box(0.45, 0.02, 0.83, 0.4, 0.34, 0.016, METAL)
    for k in range(6):
        m.box(0.45, 0.06 + k * 0.05, 0.84, 0.39, 0.008, 0.01, rgb("565c5f"))
    row(m, -0.6, 0.75, 5, 0.18, 0.85, 1, w=0.14, h=0.18)
    row(m, -0.6, 0.75, 5, 0.18, -0.85, 3, w=0.14, h=0.18)
    m.prism(0.68, 0, -0.84, 0.1, 1.25, 10, BRICK, top=0.68, lid_col=DARK)
    m.prism(0.68, 1.12, -0.84, 0.078, 0.03, 10, STONE_L)
    out.append(m)
    # Block of flats.
    m = Model("b22_c", 33)
    body(m, 0, 0, 1.6, 1.3, 0.86, rgb("bcb29c"))
    for f in (0.1, 0.36, 0.62):
        row(m, -0.75, 0.75, 7, f, 0.65, 0, w=0.1, h=0.14)
        row(m, -0.75, 0.75, 7, f, -0.65, 2, w=0.1, h=0.14)
        row(m, -0.6, 0.6, 5, f, 0.8, 1, w=0.1, h=0.14)
        row(m, -0.6, 0.6, 5, f, -0.8, 3, w=0.1, h=0.14)
        if f > 0.2:
            for x in (-0.54, 0.54):
                m.box(x, f - 0.03, 0.69, 0.3, 0.02, 0.09, CONCRETE_D)
                m.box(x, f - 0.01, 0.73, 0.3, 0.07, 0.012, METAL)
    m.door(0, 0.65, 0.16, 0.22, 0, y=0.0)
    m.flat_roof(0, 0.86, 0, 1.6, 1.3)
    m.box(0.3, 0.86, -0.25, 0.32, 0.14, 0.28, CONCRETE)
    m.box(-0.4, 0.86, 0.1, 0.16, 0.08, 0.14, METAL)
    m.box(-0.4, 0.86, -0.2, 0.16, 0.08, 0.14, METAL)
    m.prism(-0.05, 0.86, 0.3, 0.09, 0.13, 9, WOOD, lid_col=WOOD_D)
    out.append(m)
    # Church.
    m = Model("b22_d", 34)
    w = rgb("cfc6b0")
    body(m, 0.2, 0, 1.3, 0.66, 0.52, w)
    m.gable(0.2, 0.52, 0, 1.3, 0.66, 0.42, wall=w, courses=9)
    body(m, 0.3, 0.5, 0.36, 0.4, 0.4, w)
    m.gable(0.3, 0.4, 0.44, 0.36, 0.52, 0.2, wall=w, along="z", courses=5)
    m.box(-0.62, 0, 0, 0.42, 0.95, 0.42, w, WALL)
    m.box(-0.62, 0.95, 0, 0.47, 0.03, 0.47, STONE_D)
    m.prism(-0.62, 0.98, 0, 0.31, 0.5, 4, ROOF_C, ROOF, top=0.0, turn=math.pi / 4)
    m.box(-0.62, 1.44, 0, 0.012, 0.12, 0.012, DARK)
    m.box(-0.62, 1.51, 0, 0.05, 0.012, 0.012, DARK)
    for side, dx, dz in ((0, 0, 0.21), (1, 0.21, 0), (2, 0, -0.21), (3, -0.21, 0)):
        m.window(-0.62 + dx, 0.7, dz, 0.12, 0.17, side, col=DARK, frame=STONE_D)
    m.door(-0.62, 0.21, 0.14, 0.26, 0)
    for x in (-0.2, 0.02, 0.6, 0.76):
        m.window(x, 0.18, 0.33, 0.07, 0.24, 0, frame=STONE_D)
    row(m, -0.4, 0.8, 5, 0.18, -0.33, 2, w=0.07, h=0.24, frame=STONE_D)
    m.window(0.3, 0.16, 0.7, 0.1, 0.18, 0, frame=STONE_D)
    for (x, z) in [(-0.3, 0.72), (-0.1, 0.8), (0.72, 0.72), (0.85, 0.6), (-0.5, 0.82)]:
        m.box(x, 0, z, 0.05, 0.08, 0.02, STONE)
    out.append(m)
    # Town houses round a corner.
    m = Model("b22_e", 35)
    body(m, 0, -0.45, 1.7, 0.66, 0.6, rgb("c9a27c"))
    body(m, 0.52, 0.38, 0.66, 1.0, 0.56, BRICK)
    m.hip(0, 0.6, -0.45, 1.7, 0.66, 0.28, courses=6)
    m.gable(0.52, 0.56, 0.32, 0.66, 1.12, 0.3, wall=BRICK, along="z", courses=6)
    for f in (0.1, 0.36):
        row(m, -0.8, 0.18, 4, f, -0.12, 0, w=0.09, h=0.13)
        row(m, -0.8, 0.8, 7, f, -0.78, 2, w=0.09, h=0.13)
        row(m, 0.0, 0.85, 3, f, 0.19, 3, w=0.09, h=0.13)
        row(m, -0.7, 0.85, 6, f, 0.85, 1, w=0.09, h=0.13)
        row(m, 0.24, 0.8, 2, f, 0.88, 0, w=0.09, h=0.13)
    m.chimney(-0.5, 0.72, -0.5, 0.22)
    m.chimney(0.62, 0.68, 0.5, 0.22)
    m.floor(-0.82, 0.18, -0.11, 0.85, 0.006, STONE)
    for x in (-0.82, -0.36):
        m.box(x, 0, 0.84, 0.03, 0.14, 0.03, STONE)
    m.box(-0.59, 0, 0.84, 0.44, 0.1, 0.025, STONE)
    m.box(-0.83, 0, 0.36, 0.025, 0.1, 0.94, STONE)
    m.blob(-0.45, 0.2, 0.35, 0.17, 0.17, 0.17, [LEAF_B, LEAF_A, LEAF_C], LEAF, rough=0.14, sway=0.2)
    m.prism(-0.45, 0, 0.35, 0.02, 0.12, 5, BARK)
    out.append(m)
    return out


def far(make):
    """The models of `make` once more, plain."""
    global FAR
    FAR = True
    out = make()
    FAR = False
    for m in out:
        m.name += "_lod"
    return out


def far_objects():
    out = []
    for name, length, seed in (("hedge_long_lod", 0.75, 56), ("hedge_short_lod", 0.3, 57)):
        m = Model(name, seed)
        n = 4 if length > 0.5 else 2
        for k in range(n):
            m.blob(-length / 2 + length * (k + 0.5) / n, 0.08, 0, length / n * 0.62, 0.13, 0.08, [LEAF_A, LEAF_C, PINE_C], LEAF, sub=0, flat=0.0, jit=0.1)
        out.append(m)
    m = Model("low_wall_lod", 51)
    m.box(0, 0, 0, 0.5, 0.145, 0.07, STONE, top=STONE_L)
    out.append(m)
    m = Model("ruin_a_lod", 53)
    m.wall_stub((-0.2, -0.15), (0.2, -0.15), 0.12, 0.34, 0.04, BRICK, 3)
    m.wall_stub((-0.2, -0.11), (-0.2, 0.15), 0.08, 0.28, 0.04, BRICK, 2)
    m.blob(0.03, 0, 0.02, 0.17, 0.06, 0.13, [DUST, DUST, DUST_D], sub=1, rough=0.2, flat=0.0)
    out.append(m)
    return out


def ruins_of_buildings():
    out = []
    mix = [CONCRETE, BRICK, STONE, PLASTER_D, BRICK_D]
    for name, lx, lz, seed in (("w11_a", 0.8, 0.7, 41), ("w11_b", 0.7, 0.74, 42), ("w21_a", 1.66, 0.7, 43), ("w22_a", 1.7, 1.6, 44)):
        m = Model(name, seed)
        a, b = lx / 2, lz / 2
        steps = max(3, round(lx / 0.16))
        zs = max(3, round(lz / 0.16))
        m.wall_stub((-a, -b), (a * 0.7, -b), 0.12, 0.4, 0.05, PLASTER_D, steps)
        m.wall_stub((-a, -b), (-a, b * 0.4), 0.08, 0.34, 0.05, PLASTER_D, zs)
        m.wall_stub((a, -b * 0.2), (a, b), 0.04, 0.2, 0.05, BRICK, zs)
        m.wall_stub((-a * 0.3, b), (a, b), 0.03, 0.13, 0.05, BRICK, steps)
        area = lx * lz
        for k in range(max(1, round(area * 1.6))):
            m.rubble(m.rng.uniform(-a * 0.55, a * 0.55), m.rng.uniform(-b * 0.5, b * 0.5), min(a, 0.42) * 0.85, min(b, 0.42) * 0.8,
                     m.rng.uniform(0.1, 0.17), 14, mix)
        for k in range(round(5 + area * 3)):
            x, z = m.rng.uniform(-a * 0.8, a * 0.8), m.rng.uniform(-b * 0.8, b * 0.8)
            t = m.rng.uniform(0, math.tau)
            l = m.rng.uniform(0.2, 0.42)
            m.beam((x, 0.05, z), (x + math.cos(t) * l, m.rng.uniform(0.1, 0.32), z + math.sin(t) * l), 0.026, m.rng.choice([SOOT, WOOD_D, DARK]))
        out.append(m)
    return out


# --- Things to hide behind ----------------------------------------------------

def stones(m, x0, x1, y0, h, t, cols, size=0.075, gap=0.0):
    """Courses of rough stones along x."""
    rows = max(1, round(h / 0.052))
    for r in range(rows):
        x = x0 + (size * 0.4 if r % 2 else 0)
        while x < x1 - 0.01:
            w = min(size * m.rng.uniform(0.75, 1.3), x1 - x)
            if m.rng.random() >= gap:
                m.box(x + w / 2, y0 + r * h / rows, m.rng.uniform(-0.004, 0.004), w * 0.96, h / rows * 0.97, t * m.rng.uniform(0.88, 1.08), m.rng.choice(cols), jit=0.1)
            x += w


def objects():
    out = []
    greys = [STONE, STONE_D, STONE_L, rgb("99907c")]
    m = Model("low_wall", 51)  # 10 m
    stones(m, -0.25, 0.25, 0, 0.12, 0.062, greys)
    for k in range(5):
        m.box(-0.2 + k * 0.1, 0.12, 0, 0.096, 0.028, 0.08, STONE_L, jit=0.08)
    out.append(m)
    m = Model("low_wall_broken", 52)
    stones(m, -0.25, 0.25, 0, 0.055, 0.062, greys, gap=0.25)
    for _ in range(16):
        m.at(m.rng.uniform(-0.25, 0.25), 0, m.rng.uniform(-0.12, 0.12), yaw=m.rng.uniform(0, 180), pitch=m.rng.uniform(-20, 20))
        m.box(0, 0, 0, m.rng.uniform(0.03, 0.07), 0.035, 0.04, m.rng.choice(greys), jit=0.1)
    m.at()
    out.append(m)

    for name, seed in (("ruin_a", 53), ("ruin_b", 54)):  # 8 × 6 m
        m = Model(name, seed)
        c = [PLASTER_D, BRICK][seed % 2]
        m.wall_stub((-0.2, -0.15), (0.2, -0.15), 0.12, 0.34, 0.04, c, 5)
        m.wall_stub((-0.2, -0.11), (-0.2, 0.15), 0.08, 0.28, 0.04, c, 4)
        if seed == 54:
            m.wall_stub((0.2, -0.1), (0.2, 0.05), 0.05, 0.16, 0.04, c, 2)
        m.rubble(0.03, 0.02, 0.17, 0.13, 0.05, 12, [BRICK, STONE, c, BRICK_D], (0.02, 0.06))
        m.beam((-0.12, 0.02, 0.1), (0.14, 0.12, -0.08), 0.022, WOOD_D)
        out.append(m)
    m = Model("ruin_broken", 55)
    m.wall_stub((-0.2, -0.15), (0.2, -0.15), 0.02, 0.09, 0.04, PLASTER_D, 5)
    m.rubble(0.0, 0.0, 0.22, 0.17, 0.06, 22, [BRICK, STONE, PLASTER_D, BRICK_D], (0.02, 0.065))
    out.append(m)

    for name, length, seed in (("hedge_long", 0.75, 56), ("hedge_short", 0.3, 57)):  # 15 m, 6 m
        m = Model(name, seed)
        n = round(length / 0.095)
        for k in range(n):
            x = -length / 2 + length * (k + 0.5) / n
            r = m.rng.uniform(0.065, 0.085)
            m.blob(x, 0.09, m.rng.uniform(-0.012, 0.012), r, m.rng.uniform(0.1, 0.14), r * 0.95, [LEAF_A, LEAF_C, PINE_C], LEAF, sub=1 if length < 0.5 else 1, rough=0.16, sway=0.12, flat=0.0, jit=0.12)
        out.append(m)
    # Two more short ones, grown out: uneven bushes, some taller, and a thin one.
    for name, seed, bushes in (("hedge_short_b", 71, ((-0.12, 0.09, 0.13), (-0.055, 0.075, 0.1), (0.01, 0.1, 0.19), (0.075, 0.08, 0.12), (0.125, 0.07, 0.09))),
                               ("hedge_short_c", 72, ((-0.125, 0.06, 0.08), (-0.07, 0.07, 0.11), (-0.015, 0.055, 0.075), (0.04, 0.085, 0.14), (0.11, 0.075, 0.1)))):
        m = Model(name, seed)
        for x, r, h in bushes:
            m.blob(x, h * 0.55, m.rng.uniform(-0.03, 0.03), r, h, r * m.rng.uniform(0.85, 1.1), [LEAF_A, LEAF_C, PINE_C], LEAF, sub=1, rough=0.2, sway=0.12, flat=0.0, jit=0.14)
        out.append(m)
    m = Model("hedge_broken", 58)
    for k in range(9):
        x = -0.375 + 0.75 * (k + 0.5) / 9
        if k in (3, 6):
            continue
        m.blob(x, 0.0, m.rng.uniform(-0.04, 0.04), 0.07, 0.035, 0.07, [LEAF_C, PINE_C, EARTH_D], LEAF, sub=1, rough=0.25, flat=0.0, jit=0.15)
        m.beam((x, 0.01, 0), (x + m.rng.uniform(-0.1, 0.1), 0.06, m.rng.uniform(-0.1, 0.1)), 0.01, BARK)
    out.append(m)

    m = Model("trench_bank", 59)  # 10 m of spoil and boards along a trench
    m.face([(-0.25, 0.008, 0.05), (0.25, 0.008, 0.05), (0.25, 0.008, -0.05), (-0.25, 0.008, -0.05)], rgb("3a2d1e"))
    for s in (-1, 1):
        for k in range(7):
            x = -0.25 + 0.5 * (k + 0.5) / 7
            m.blob(x, 0, s * 0.085, 0.05, m.rng.uniform(0.035, 0.055), 0.04, [EARTH, EARTH, EARTH_D], sub=1, rough=0.2, flat=0.0, jit=0.1)
        for k in range(4):
            m.box(-0.19 + k * 0.127, 0, s * 0.05, 0.1, 0.035, 0.008, WOOD)
    out.append(m)

    def bag(m, x, y, z, yaw):
        m.at(x, y, z, yaw=yaw)
        m.box(0, 0, 0, 0.072, 0.02, 0.044, SAND_D, jit=0.08, taper=1.08)
        m.box(0, 0.02, 0, 0.076, 0.016, 0.047, SAND, jit=0.08, taper=0.82)
        m.at()

    m = Model("sandbag", 60)  # 4 m, drawn twice as long
    for r in range(4):
        n = 5 - (r % 2)
        for k in range(n):
            u = (k + 0.5) / n - 0.5
            x = u * 0.36
            bag(m, x, r * 0.034, -0.06 + 1.6 * x * x + (0.02 if r == 0 else 0), -x * 130 + m.rng.uniform(-5, 5))
        if r == 0:
            for k in range(5):
                x = ((k + 0.5) / 5 - 0.5) * 0.36
                bag(m, x, 0, -0.012 + 1.6 * x * x, -x * 130)
    out.append(m)
    m = Model("sandbag_broken", 61)
    for k in range(9):
        bag(m, m.rng.uniform(-0.18, 0.18), 0 if k < 7 else 0.034, m.rng.uniform(-0.09, 0.08), m.rng.uniform(0, 180))
    m.blob(0, 0, 0, 0.14, 0.02, 0.07, [SAND_D], sub=1, rough=0.2, flat=0.0)
    out.append(m)

    rock = [rgb("9a9484"), rgb("837d70"), rgb("655f55")]
    for name, seed, parts in (("rock_a", 62, [(0, 0, 0.13, 0.14, 0.1), (0.12, 0.05, 0.07, 0.07, 0.06), (-0.13, 0.04, 0.06, 0.05, 0.05)]),
                              ("rock_b", 63, [(-0.05, 0, 0.1, 0.17, 0.09), (0.07, 0.02, 0.09, 0.1, 0.08), (0.02, 0.1, 0.05, 0.05, 0.05)])):
        m = Model(name, seed)
        for (x, z, rx, ry, rz) in parts:
            m.blob(x, ry * 0.25, z, rx, ry, rz, rock, sub=1, rough=0.2, flat=0.0, jit=0.09)
        out.append(m)

    m = Model("log", 64)  # 8 m
    m.lying(0, 0.055, 0, 0.055, 0.42, 8, BARK, WOOD_L)
    m.lying(0.02, 0.045, 0.09, 0.04, 0.34, 7, BARK_D, WOOD_L)
    m.beam((-0.08, 0.08, 0), (-0.12, 0.17, -0.05), 0.022, BARK_D)
    m.beam((0.1, 0.07, 0.02), (0.15, 0.14, 0.1), 0.018, BARK_D)
    out.append(m)
    m = Model("log_broken", 65)
    for k in range(5):
        m.at(-0.17 + k * 0.085, 0.0, m.rng.uniform(-0.05, 0.07), yaw=m.rng.uniform(-50, 50))
        m.lying(0, 0.03, 0, 0.032, 0.1, 6, BARK, WOOD_L)
    m.at()
    out.append(m)

    m = Model("fence", 66)  # 10 m
    for k in range(5):
        m.box(-0.24 + k * 0.12, 0, 0, 0.018, 0.17, 0.018, WOOD_D, top=WOOD_L)
    for y in (0.05, 0.095, 0.14):
        m.beam((-0.25, y, 0.012), (0.25, y + m.rng.uniform(-0.006, 0.006), 0.012), 0.013, WOOD_L)
    out.append(m)
    m = Model("fence_broken", 67)
    for k in range(5):
        x = -0.24 + k * 0.12
        m.beam((x, 0, 0), (x + m.rng.uniform(-0.05, 0.05), m.rng.uniform(0.02, 0.09), m.rng.uniform(-0.05, 0.05)), 0.016, WOOD_D)
    for k in range(5):
        m.at(m.rng.uniform(-0.18, 0.18), 0.004, m.rng.uniform(-0.06, 0.06), yaw=m.rng.uniform(-40, 40))
        m.box(0, 0, 0, 0.2, 0.012, 0.014, WOOD_L)
    m.at()
    out.append(m)

    def crate(m, x, y, z, s, yaw, col=WOOD_L):
        m.at(x, y, z, yaw=yaw)
        m.box(0, 0, 0, s, s * 0.8, s, col)
        for sx in (-1, 1):
            m.box(sx * s * 0.46, 0, 0, s * 0.12, s * 0.83, s * 1.04, WOOD)
        m.box(0, s * 0.36, 0, s * 1.03, s * 0.1, s * 1.03, WOOD)
        m.at()

    green = rgb("5f6a46")
    for name, seed, c2 in (("crates_a", 68, WOOD_L), ("crates_b", 69, green)):
        m = Model(name, seed)
        crate(m, -0.06, 0, 0, 0.11, 6)
        crate(m, 0.065, 0, 0.012, 0.1, -9, c2)
        crate(m, -0.03, 0.09, 0.0, 0.085, 24, c2)
        crate(m, 0.02, 0, -0.105, 0.08, 40)
        if seed == 69:
            crate(m, -0.13, 0, 0.09, 0.07, 15, green)
        out.append(m)
    m = Model("crates_broken", 70)
    for k in range(13):
        m.at(m.rng.uniform(-0.13, 0.13), 0.002, m.rng.uniform(-0.12, 0.12), yaw=m.rng.uniform(0, 180), pitch=m.rng.uniform(-15, 15))
        m.box(0, 0, 0, m.rng.uniform(0.05, 0.11), 0.01, 0.022, m.rng.choice([WOOD_L, WOOD, WOOD_D]))
    m.at()
    out.append(m)

    m = Model("fuel", 71)
    red = rgb("b03a26")
    for (x, z, c) in [(-0.055, 0, red), (0.035, -0.035, rgb("4f6a72")), (0.03, 0.055, red), (-0.03, -0.09, red)]:
        m.prism(x, 0, z, 0.042, 0.12, 9, c, lid_col=METAL)
        for y in (0.038, 0.078):
            m.prism(x, y, z, 0.0455, 0.007, 9, c)
    m.at(0.12, 0, 0.02, yaw=65)
    m.lying(0, 0.042, 0, 0.042, 0.12, 9, red, METAL)
    m.at()
    out.append(m)
    m = Model("fuel_broken", 72)
    m.face([(math.cos(-math.tau * k / 12) * m.rng.uniform(0.17, 0.25), 0.006, math.sin(-math.tau * k / 12) * m.rng.uniform(0.17, 0.25)) for k in range(12)], rgb("231f1b"))
    for k in range(3):
        m.at(m.rng.uniform(-0.12, 0.12), 0, m.rng.uniform(-0.1, 0.1), yaw=m.rng.uniform(0, 180))
        m.lying(0, 0.03, 0, 0.036, 0.1, 7, rgb("4a3a30"), SOOT, jit=0.2)
    m.at()
    out.append(m)

    m = Model("hay", 73)
    m.lying(-0.0, 0.085, 0, 0.085, 0.14, 12, HAY, HAY_D)
    m.at(0.02, 0, 0.17, yaw=24)
    m.lying(0, 0.08, 0, 0.08, 0.13, 12, HAY, HAY_D)
    m.at()
    out.append(m)
    m = Model("hay_broken", 74)
    m.blob(0, 0, 0.06, 0.17, 0.045, 0.15, [HAY, HAY_D, HAY_D], sub=2, rough=0.25, flat=0.0, jit=0.12)
    out.append(m)

    for name, seed, c, van in (("car_a", 75, rgb("6f8791"), False), ("car_b", 76, rgb("a8a18a"), True)):  # 4.5 m
        m = Model(name, seed)
        car(m, c, van)
        out.append(m)
    m = Model("car_wreck", 77)
    car(m, rgb("40352d"), False, wreck=True)
    out.append(m)
    return out


def car(m, c, van, wreck=False):
    """Civilian car along x, 1.7 times bigger than life."""
    dark = rgb("22252a")
    for x in (-0.12, 0.125):
        for z in (-0.075, 0.075):
            if wreck and x < 0 < z:
                continue
            m.at(x, 0.034, z, yaw=90)
            m.lying(0, 0, 0, 0.034, 0.03, 9, dark, METAL)
            m.at()
    m.box(0, 0.03, 0, 0.4, 0.055, 0.165, c)
    if van:
        m.box(-0.035, 0.085, 0, 0.33, 0.09, 0.16, c, taper=0.93)
        m.box(0.136, 0.095, 0, 0.008, 0.055, 0.13, GLASS)
        for s in (-1, 1):
            m.box(0.07, 0.1, s * 0.079, 0.07, 0.045, 0.004, GLASS)
    else:
        m.box(-0.02, 0.085, 0, 0.23, 0.06, 0.15, SOOT if wreck else GLASS, taper=0.8, top=c)
        m.box(-0.02, 0.144, 0, 0.175, 0.008, 0.118, c)
    if wreck:
        m.at(0.16, 0.09, 0.02, roll=35, yaw=10)
        m.box(0, 0, 0, 0.1, 0.008, 0.14, RUST)
        m.at()
        m.face([(math.cos(-math.tau * k / 10) * 0.25, 0.005, math.sin(-math.tau * k / 10) * 0.16) for k in range(10)], rgb("28231f"))
    else:
        for s in (-1, 1):
            m.box(0.201, 0.055, s * 0.06, 0.004, 0.018, 0.026, FRAME)
            m.box(-0.201, 0.055, s * 0.06, 0.004, 0.016, 0.026, rgb("a03a2a"))
    m.box(0.2, 0.035, 0, 0.012, 0.014, 0.16, METAL)
    m.box(-0.2, 0.035, 0, 0.012, 0.014, 0.16, METAL)


# --- Field works, cliffs and bridges --------------------------------------------

def works():
    out = []
    m = Model("mg_nest", 81)
    for r in range(4):
        for k in range(14):
            a = math.tau * (k + (r % 2) * 0.5) / 14
            if abs(math.atan2(math.sin(a + math.pi / 2), math.cos(a + math.pi / 2))) < 0.3 and r > 1:
                continue
            q = 0.34 - r * 0.008
            m.at(math.cos(a) * q, r * 0.042, math.sin(a) * q, yaw=90 - math.degrees(a))
            m.box(0, 0, 0, 0.145, 0.024, 0.075, SAND_D, jit=0.08, taper=1.06)
            m.box(0, 0.024, 0, 0.15, 0.02, 0.08, SAND, jit=0.08, taper=0.84)
    m.at()
    m.face([(math.cos(-math.tau * k / 14) * 0.31, 0.008, math.sin(-math.tau * k / 14) * 0.31) for k in range(14)], EARTH_D)
    m.box(0.12, 0, 0.1, 0.1, 0.07, 0.07, rgb("5f6a46"))
    out.append(m)
    m = Model("obs_post", 82)
    for x in (-1, 1):
        for z in (-1, 1):
            m.beam((x * 0.25, 0, z * 0.25), (x * 0.19, 1.0, z * 0.19), 0.032, WOOD_D)
    for (a, b) in (((-0.24, 0.08, 0.24), (0.2, 0.62, 0.2)), ((0.24, 0.08, 0.24), (0.2, 0.62, -0.2)), ((-0.24, 0.08, -0.24), (-0.2, 0.62, 0.2)), ((0.24, 0.08, -0.24), (-0.2, 0.62, -0.2))):
        m.beam(a, b, 0.018, WOOD)
    m.box(0, 0.66, 0, 0.52, 0.03, 0.52, WOOD_L, bottom=True)
    for s in (-1, 1):
        m.box(0, 0.69, s * 0.245, 0.52, 0.12, 0.022, WOOD)
        m.box(s * 0.245, 0.69, 0, 0.022, 0.12, 0.47, WOOD)
    m.hip(0, 0.99, 0, 0.46, 0.46, 0.13, over=0.05, courses=2, part=PLAIN, col=rgb("6a6f4b"))
    for k in range(7):
        m.box(0.3, 0.08 + k * 0.085, 0.0, 0.012, 0.012, 0.12, WOOD_L)
    for s in (-1, 1):
        m.beam((0.32, 0, s * 0.06), (0.27, 0.68, s * 0.06), 0.014, WOOD_L)
    out.append(m)
    m = Model("wire", 83)  # one cell along x
    n, turns = 60, 6
    pts = [Vector((k / n - 0.5, 0.115 + math.sin(math.tau * turns * k / n) * 0.1, math.cos(math.tau * turns * k / n) * 0.1)) for k in range(n + 1)]
    for a, b in zip(pts, pts[1:]):
        m.beam(a, b, 0.011, rgb("4c4a45"))
    for x in (-0.42, 0, 0.42):
        m.beam((x, 0, -0.03), (x + 0.01, 0.27, 0.02), 0.022, WOOD_D)
    m.beam((-0.5, 0.2, 0.0), (0.5, 0.2, 0.0), 0.007, rgb("4c4a45"))
    out.append(m)
    rock = [rgb("8d8068"), rgb("75694f"), rgb("5a503e")]
    for name, seed in (("cliff_a", 84), ("cliff_b", 85)):  # rocks at the foot of a one-level cliff facing +z
        m = Model(name, seed)
        for k in range(5):
            x = -0.42 + 0.21 * k + m.rng.uniform(-0.04, 0.04)
            h = m.rng.uniform(0.35, 0.85)
            m.blob(x, h * 0.4, -0.02, m.rng.uniform(0.11, 0.16), h * 0.6, m.rng.uniform(0.09, 0.14), rock, sub=1, rough=0.2, flat=0.0, jit=0.09)
        for k in range(5):
            r = m.rng.uniform(0.03, 0.07)
            m.blob(m.rng.uniform(-0.45, 0.45), 0, m.rng.uniform(0.1, 0.25), r, r, r, rock, sub=0, rough=0.2, flat=0.0)
        out.append(m)
    m = Model("rail", 86)  # one cell of bridge parapet along x
    m.box(0, 0, 0, 1.0, 0.03, 0.06, STONE_D)
    m.box(0, 0.12, 0, 1.0, 0.035, 0.05, STONE_L)
    for k in range(6):
        m.box(-0.417 + k * 0.1667, 0.03, 0, 0.045, 0.09, 0.035, STONE)
    out.append(m)
    return out


# --------------------------------------------------------------------------------

def preview(obs, path):
    """A contact sheet of everything, to look at."""
    sc = bpy.context.scene
    x = z = 0.0
    line = 0.0
    for o in obs:
        w = max(o.dimensions.x, 0.4) + 0.25
        if x + w > 11:
            x, z, line = 0.0, z + line + 0.35, 0.0
        o.location = P(x + w / 2, 0, z)
        x += w
        line = max(line, o.dimensions.y, 0.45)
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
    ground = bpy.data.meshes.new("g")
    ground.from_pydata([P(-1, -0.002, -2), P(12, -0.002, -2), P(12, -0.002, z + 2), P(-1, -0.002, z + 2)], [], [(3, 2, 1, 0)])
    go = bpy.data.objects.new("g", ground)
    sc.collection.objects.link(go)
    gm = bpy.data.materials.new("gm")
    gm.use_nodes = True
    next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.2, 0.24, 0.1, 1)
    ground.materials.append(gm)
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 4
    sun.rotation_euler = (math.radians(40), math.radians(-25), 0)
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 12
    cam.location = P(5.5, 20, z / 2 + 20 * math.tan(math.radians(30)))
    cam.rotation_euler = (math.radians(30), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.render.resolution_x = 1400
    sc.render.resolution_y = int(1400 * ((z + 2) * 0.87 + 0.8) / 12)
    if sc.render.resolution_y > 1400:
        cam.data.ortho_scale = 12 * sc.render.resolution_y / 1400
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 6
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    models = trees() + buildings() + far(buildings) + ruins_of_buildings() + objects() + far_objects() + works()
    obs = [m.make() for m in models]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    total = 0
    for o in obs:
        t = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += t
        print("MODEL %-16s %5d tris" % (o.name, t))
    print("wrote", OUT, len(obs), "models", total, "tris")
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args:
        preview(obs, args[0])


if __name__ == "__main__":
    main()
