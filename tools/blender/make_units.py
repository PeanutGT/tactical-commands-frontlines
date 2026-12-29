"""Builds the soldiers and vehicles of the 3D view in Blender and writes
art/models/units.glb, which UnitModels looks them up in.

    blender -b --factory-startup -P tools/blender/make_units.py [-- preview.png]

Units: metres at life size, x across, y up, z forward (the game draws men 6
and vehicles 4.4 times bigger). The camera looks almost straight down, so the
work is in roofs, decks and outlines. Hull length and width are those
Traffic.HALF_SIZE keeps vehicles apart by: change both or neither.

  man_<kind>_<pose>           kinds and poses as UnitModels.Man and .Pose
  <type>_hull, <type>_turret  the turret node stands at its mount on the hull
  ..._far                     fewer, bigger faces for the camera far away

Every face corner carries:
  colour   paint times baked ambient occlusion
  UV.x     1 takes the side's colour, -1 its camouflage (the paint is then
           the brightness), 0 keeps the paint
  UV.y     men: which way the walk cycle swings it, -1..1
           vehicles: what turns it when they drive, one of the kinds below,
           odd on the left (+x), even on the right
  UV2      vehicles: a track link's way to the next one's place, or the
           middle of a wheel (both z, y)
shaders/unit_model.gdshader reads them for men, vehicle_model.gdshader for
vehicles.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
import bpy
from mathutils import Vector
from make_scenery import Model, ROOT, P, preview, rgb

OUT = ROOT / "art" / "models" / "units.glb"
CAMO, SIDE, PLAIN = -1.0, 1.0, 0.0
# Moving parts (left side; one more on the right). The tyres that steer carry
# the x of their middle in UV.x and take no side colour.
LINK, ROAD_WHEEL, TYRE, STEERED = 1, 3, 5, 7

# Brightness of parts in camouflage or the side's colour.
LIGHT, BODY, SHADE, DEEP = [(k, k, k) for k in (0.95, 0.86, 0.72, 0.5)]
STEEL, STEEL_L, STEEL_D = rgb("4d4f52"), rgb("74777a"), rgb("2f3133")
RUBBER, TREAD = rgb("33332f"), rgb("4a4740")
SHOE = rgb("6e6a5f")
PITCH = 0.45  # between track shoes; vehicle_model.gdshader's cycle is two
GLASS, LENS = rgb("2b4250"), rgb("5d8ea6")
CANVAS, CANVAS_D, CANVAS_L = rgb("736b4c"), rgb("585239"), rgb("8d8462")
VEST, WEBBING = rgb("5c5840"), rgb("48462f")
BOOT, GLOVE = rgb("3a3027"), rgb("45403a")
SKIN = rgb("cc9e7a")
WHITE, RED, YELLOW = rgb("ebebe6"), rgb("cc1f1a"), rgb("e6b226")
GUN, WOOD, OLIVE = rgb("37393a"), rgb("6d4c30"), rgb("667049")
BLACK = rgb("1a1a19")


class Unit(Model):
    def __init__(self, name, far=False, mount=(0, 0, 0), reach=0.9):
        super().__init__(name + ("_far" if far else ""), 3)
        self.far, self.mount, self.reach = far, mount, reach
        self.col, self.mask, self.swing = LIGHT, PLAIN, 0.0
        self.way, self.ways = (0.0, 0.0), []

    def paint(self, col, mask=PLAIN):
        self.col, self.mask = col, mask
        return self

    def moving(self, kind=0, s=1, z=0.0, y=0.0):
        """What is added next moves like this (see the kinds above)."""
        self.swing = float(kind + (1 if s < 0 else 0)) if kind else 0.0
        self.way = (z, y)
        return self

    def face(self, *args, **kw):
        super().face(*args, **kw)
        self.ways.append(self.way)

    # -- solids: every one closed, faces outwards, edges cut by `bevel` --
    def solid(self, rings, bevel=0.0):
        bm = bmesh.new()
        vs = [[bm.verts.new(p) for p in r] for r in rings]
        n = len(rings[0])
        for a, b in zip(vs, vs[1:]):
            for i in range(n):
                j = (i + 1) % n
                bm.faces.new([a[i], a[j], b[j], b[i]])
        bm.faces.new(vs[0])
        bm.faces.new(vs[-1])
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel and not self.far:
            sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle() > 0.45]
            bmesh.ops.bevel(bm, geom=sharp, offset=bevel, offset_type="OFFSET", segments=1, affect="EDGES", clamp_overlap=True)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            if f.calc_area() > 1e-7:
                self.face([v.co.copy() for v in f.verts], self.col, self.mask, self.swing, 0.02)
        bm.free()
        return self

    def tap(self, foot, bottom, top, h, lean=0.0, bevel=0.03):
        """Block standing on `foot`, `bottom` (x, z) wide there and `top` at
        its top, the top moved `lean` forward."""
        x, y, z = foot

        def ring(s, y, z):
            a, b = s[0] / 2, s[1] / 2
            return [(x - a, y, z - b), (x + a, y, z - b), (x + a, y, z + b), (x - a, y, z + b)]
        return self.solid([ring(bottom, y, z), ring(top, y + h, z + lean)], bevel)

    def blk(self, mid, size, bevel=0.02):
        return self.tap((mid[0], mid[1] - size[1] / 2, mid[2]), (size[0], size[2]), (size[0], size[2]), size[1], 0.0, bevel)

    def prof(self, pts, x0, x1, bevel=0.03):
        """Side view (z, y) drawn out across from x0 to x1."""
        return self.solid([[(x, y, z) for z, y in pts] for x in (x0, x1)], bevel)

    def plan(self, levels, bevel=0.03):
        """Top views, one a level: (y, [(x, z)...])."""
        return self.solid([[(x, y, z) for x, z in pts] for y, pts in levels], bevel)

    def tube(self, a, b, r, n=8, r2=None, bevel=0.0):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized()
        w = d.cross(u)
        if self.far:
            n = min(n, 5)

        def ring(c, r):
            return [c + (u * math.cos(math.tau * (i + 0.5) / n) + w * math.sin(math.tau * (i + 0.5) / n)) * r for i in range(n)]
        return self.solid([ring(a, r), ring(b, r if r2 is None else r2)], bevel)

    def dome(self, at, rx, ry, rz, n=10, rows=3):
        """Upper half of a ball."""
        if self.far:
            n, rows = 6, 2
        rings = []
        for k in range(rows + 1):
            t = min(k / rows, 0.93) * math.pi / 2
            rings.append([(at[0] + rx * math.cos(t) * math.cos(math.tau * i / n), at[1] + ry * math.sin(t),
                           at[2] + rz * math.cos(t) * math.sin(math.tau * i / n)) for i in range(n)])
        return self.solid(rings)

    # -- output --
    def occlusion(self):
        return [0.35 + 0.65 * o for o in super().occlusion(36, self.reach)]

    def make(self):
        ob = super().make()
        if any(w != (0.0, 0.0) for w in self.ways):
            uv = ob.data.uv_layers.new(name="Motion")
            k = 0
            for f, w in zip(self.f, self.ways):
                for _ in f[0]:
                    uv.data[k].uv = (w[0], 1.0 - w[1])  # the exporter flips v
                    k += 1
        ob.location = P(*self.mount)
        return ob


# --- Soldiers ----------------------------------------------------------------

KINDS = ["rifle", "leader", "mg", "medic", "launcher", "sniper"]
POSES = ["stand", "crouch", "prone"]


def oval(y, w, d, z=0.0):
    """Outline of a body part: a rectangle with its corners cut."""
    a, b = w / 2, d / 2
    return [(-a * 0.55, y, z - b), (a * 0.55, y, z - b), (a, y, z - b * 0.45), (a, y, z + b * 0.45),
            (a * 0.55, y, z + b), (-a * 0.55, y, z + b), (-a, y, z + b * 0.45), (-a, y, z - b * 0.45)]


def limb(m, a, b, c, r, col, mask, col2, mask2):
    n = 6
    m.paint(col, mask).tube(a, b, r, n, r * 0.86)
    m.paint(col2, mask2).tube(b, c, r * 0.86, n, r * 0.68)


def torso(m, kind, lift):
    y = lift
    m.paint(SHADE, CAMO).solid([oval(0.84 + y, 0.40, 0.28), oval(1.02 + y, 0.40, 0.27)])
    m.paint(BODY, CAMO).solid([oval(1.02 + y, 0.41, 0.27), oval(1.3 + y, 0.60, 0.34), oval(1.47 + y, 0.62, 0.30), oval(1.56 + y, 0.26, 0.2)])
    # Vest with pouches, belt.
    m.paint(VEST).solid([oval(1.04 + y, 0.45, 0.33, 0.01), oval(1.28 + y, 0.52, 0.41, 0.01), oval(1.44 + y, 0.40, 0.36, 0.01)])
    if m.far:
        return
    m.paint(WEBBING).solid([oval(0.98 + y, 0.45, 0.32), oval(1.05 + y, 0.45, 0.32)])
    for x in (-0.15, 0.0, 0.15):
        m.paint(CANVAS).blk((x, 1.14 + y, 0.22), (0.12, 0.17, 0.09), 0.015)
    for s in (-1, 1):
        m.paint(CANVAS_D).blk((s * 0.24, 0.97 + y, 0.02), (0.1, 0.16, 0.16), 0.015)
        m.paint(WEBBING).blk((s * 0.15, 1.5 + y, 0.0), (0.07, 0.05, 0.36), 0.01)


def pack(m, kind, y):
    """On the back of an upright body."""
    z = -0.31
    if kind == "medic":
        m.paint(WHITE).blk((0, 1.24 + y, z), (0.48, 0.54, 0.28), 0.04)
        for sx, sz in ((0.34, 0.1), (0.1, 0.24)):
            m.paint(RED).blk((0, 1.52 + y, z), (sx, 0.03, sz), 0)
        for sx, sy in ((0.34, 0.1), (0.1, 0.34)):
            m.paint(RED).blk((0, 1.25 + y, z - 0.145), (sx, sy, 0.02), 0)
        return
    if kind == "leader":
        m.paint(OLIVE).blk((0, 1.24 + y, z), (0.40, 0.46, 0.22), 0.03)
        m.paint(STEEL).blk((0.02, 1.48 + y, z), (0.3, 0.05, 0.16), 0.01)
        m.paint(STEEL_D).tube((-0.15, 1.45 + y, z), (-0.17, 2.3 + y, z - 0.14), 0.02, 4, 0.012)
        if not m.far:
            m.paint(YELLOW).blk((0.1, 1.515 + y, z), (0.06, 0.03, 0.06), 0)
        return
    big = 1.18 if kind in ("mg", "launcher") else 1.0
    m.paint(CANVAS).tap((0, 1.0 + y, z), (0.42 * big, 0.25), (0.37 * big, 0.19), 0.46, 0.02, 0.04)
    m.paint(CANVAS_L).tube((-0.23 * big, 1.5 + y, z + 0.02), (0.23 * big, 1.5 + y, z + 0.02), 0.085, 8)
    if not m.far:
        for x in (-0.12, 0.12):
            m.paint(WEBBING).blk((x, 1.5 + y, z + 0.02), (0.035, 0.18, 0.18), 0)
        for s in (-1, 1):
            m.paint(CANVAS_D).blk((s * 0.24 * big, 1.14 + y, z), (0.09, 0.2, 0.16), 0.02)


def head(m, kind, at):
    x, y, z = at
    m.paint(SKIN).solid([[(x + px * 0.9, y - 0.17, z + pz) for px, _, pz in oval(0, 0.2, 0.2, 0.03)],
                         [(px + x, y + 0.02, pz + z) for px, _, pz in oval(0, 0.24, 0.27, 0.03)]])
    col, mask = {"medic": (WHITE, PLAIN), "sniper": (BODY, CAMO)}.get(kind, (LIGHT, SIDE))
    m.paint(col, mask)
    if kind == "sniper":  # boonie hat
        m.tube((x, y - 0.005, z), (x, y + 0.02, z), 0.29, 10)
        m.tube((x, y + 0.02, z), (x, y + 0.15, z), 0.18, 8, 0.15)
        if not m.far:
            for a in range(7):
                t = a * 0.9
                m.paint(OLIVE).blk((x + 0.2 * math.cos(t), y + 0.05, z + 0.2 * math.sin(t)), (0.1, 0.05, 0.06), 0)
        return
    m.solid([[(px + x, y - 0.03, pz + z) for px, _, pz in oval(0, 0.41, 0.47)], [(px + x, y + 0.01, pz + z) for px, _, pz in oval(0, 0.41, 0.47)]])
    m.dome((x, y + 0.01, z), 0.195, 0.2, 0.225)
    if m.far:
        return
    m.paint(STEEL_D).blk((x, y + 0.05, z + 0.21), (0.3, 0.07, 0.07), 0.015)   # goggles
    m.paint(LENS).blk((x, y + 0.055, z + 0.24), (0.22, 0.04, 0.025), 0)
    m.paint(WEBBING).blk((x, y - 0.1, z + 0.15), (0.2, 0.04, 0.05), 0)       # chin strap
    if kind == "medic":
        m.paint(RED).blk((x, y + 0.205, z), (0.22, 0.02, 0.07), 0)
        m.blk((x, y + 0.205, z), (0.07, 0.021, 0.22), 0)


def weapon(m, kind, at, prone=False):
    x, y, z = at
    if kind == "launcher":
        m.paint(OLIVE).tube((x, y, z - 0.7), (x, y, z + 0.8), 0.115, 8)
        for a, b, r in ((-0.76, -0.62, 0.155), (0.72, 0.9, 0.165)):
            m.paint(STEEL_D).tube((x, y, z + a), (x, y, z + b), r, 8)
        m.paint(BLACK).tube((x, y, z + 0.9), (x, y, z + 0.91), 0.12, 8)
        m.paint(GUN).blk((x + 0.17, y + 0.02, z + 0.2), (0.18, 0.22, 0.32), 0.03)
        if not m.far:
            m.paint(LENS).blk((x + 0.17, y + 0.05, z + 0.365), (0.11, 0.1, 0.02), 0)
            m.paint(YELLOW).tube((x, y, z + 0.5), (x, y, z + 0.55), 0.12, 8)
            m.paint(GUN).blk((x, y - 0.16, z + 0.12), (0.05, 0.16, 0.08), 0.01)
        return
    long, r = {"mg": (0.62, 0.032), "sniper": (0.72, 0.026)}.get(kind, (0.3, 0.024))
    body = {"mg": 0.6, "sniper": 0.5}.get(kind, 0.42)
    stock = WOOD if kind == "sniper" else GUN
    m.paint(GUN).blk((x, y, z), (0.085, 0.14, body), 0.012)
    m.paint(stock).tap((x, y - 0.09, z - body / 2 - 0.12), (0.07, 0.26), (0.06, 0.26), 0.14, 0.0, 0.012)
    m.paint(OLIVE if kind == "sniper" else STEEL_D).blk((x, y + 0.005, z + body / 2 + 0.13), (0.075, 0.09, 0.28), 0.012)
    top = z + body / 2 + 0.24
    m.paint(STEEL).tube((x, y + 0.015, top), (x, y + 0.015, top + long), r, 6)
    if m.far:
        return
    if kind == "mg":
        m.paint(OLIVE).blk((x + 0.13, y - 0.06, z + 0.04), (0.17, 0.18, 0.22), 0.015)
        m.paint(YELLOW).blk((x + 0.07, y + 0.05, z + 0.04), (0.1, 0.03, 0.12), 0)
        m.paint(STEEL_L).tube((x, y + 0.015, top + long - 0.1), (x, y + 0.015, top + long + 0.02), 0.045, 6)
        m.paint(STEEL).blk((x, y + 0.11, z + 0.1), (0.03, 0.05, 0.2), 0)
        for s in (-1, 1):
            foot = (x + s * 0.16, y - 0.26, top + 0.16) if prone else (x + s * 0.05, y - 0.05, top + 0.34)
            m.paint(STEEL).tube((x, y, top + 0.08), foot, 0.015, 4)
    elif kind == "sniper":
        m.paint(BLACK).tube((x, y + 0.13, z - 0.12), (x, y + 0.13, z + 0.24), 0.045, 6)
        m.paint(LENS).tube((x, y + 0.13, z + 0.24), (x, y + 0.13, z + 0.26), 0.05, 6)
        m.paint(GUN).tube((x, y + 0.015, top + long - 0.05), (x, y + 0.015, top + long + 0.17), 0.045, 6)
    else:
        m.paint(STEEL_D).tap((x, y - 0.26, z + 0.08), (0.055, 0.09), (0.055, 0.11), 0.2, -0.04, 0.01)
        m.paint(BLACK).blk((x, y + 0.105, z + 0.02), (0.06, 0.07, 0.13), 0.01)
        m.paint(STEEL_L).tube((x, y + 0.015, top + long - 0.07), (x, y + 0.015, top + long), 0.034, 6)


def man(kind, pose, far):
    m = Unit("man_%s_%s" % (kind, pose), far, reach=0.5)
    trousers = (SHADE, CAMO)
    if pose == "prone":
        for s in (-1, 1):
            hip, knee, foot = (s * 0.12, 0.16, -0.28), (s * 0.24, 0.13, -0.7), (s * 0.31, 0.11, -1.05)
            limb(m, hip, knee, foot, 0.115, *trousers, *trousers)
            m.paint(BOOT).blk((s * 0.33, 0.09, -1.1), (0.14, 0.15, 0.2), 0.02)
        m.at(0, 0.2, -1.12, pitch=90)
        torso(m, kind, 0.0)
        pack(m, kind, 0.0)
        m.at()
        head(m, kind, (0, 0.42, 0.55))
        gun = (-0.3, 0.36, 0.75) if kind == "launcher" else (0.12, 0.3, 0.8)
        shoulder, elbow = (0.31, 0.24, 0.32), (0.38, 0.09, 0.62)
    else:
        y = 0.0 if pose == "stand" else -0.42
        for s in (-1, 1):
            if pose == "stand":
                m.swing = s
                hip, knee, foot = (s * 0.12, 0.9, 0), (s * 0.16, 0.5, 0.04), (s * 0.17, 0.12, -0.03)
                boot = (s * 0.18, 0.07, 0.03)
            elif s < 0:
                hip, knee, foot = (-0.12, 0.5, 0), (-0.2, 0.52, 0.42), (-0.2, 0.12, 0.36)
                boot = (-0.2, 0.07, 0.42)
            else:
                hip, knee, foot = (0.12, 0.5, 0), (0.19, 0.11, 0.1), (0.2, 0.11, -0.34)
                boot = (0.2, 0.09, -0.42)
            limb(m, hip, knee, foot, 0.13, *trousers, *trousers)
            m.paint(BOOT).blk(boot, (0.16, 0.14, 0.32), 0.025)
            if not far:
                m.paint(WEBBING).tube(Vector(knee) + Vector((0, 0.07, 0.03)), Vector(knee) - Vector((0, 0.07, -0.03)), 0.128, 6)
        m.swing = 0.0
        torso(m, kind, y)
        pack(m, kind, y)
        head(m, kind, (0, 1.7 + y, 0.03))
        gun = (-0.3, 1.6 + y, 0.12) if kind == "launcher" else (0.13, 1.27 + y, 0.36)
        shoulder, elbow = (0.33, 1.43 + y, 0.0), (0.41, 1.16 + y, 0.2)
    weapon(m, kind, gun, pose == "prone")
    gx, gy, gz = gun
    hands = {1: (gx + 0.02, gy - 0.06, gz - 0.08), -1: (gx - 0.02, gy - 0.03, gz + 0.32)}
    if kind == "launcher":
        hands = {1: (gx + 0.22, gy - 0.1, gz + 0.22), -1: (gx - 0.03, gy - 0.13, gz + 0.4)}
    for s in (-1, 1):
        a = (s * shoulder[0], shoulder[1], shoulder[2])
        b = (s * elbow[0], elbow[1], elbow[2])
        if s < 0:
            b = (b[0] * 0.95, b[1], b[2] + 0.1)
        limb(m, a, b, hands[s], 0.095, LIGHT, SIDE, BODY, CAMO)
        if kind == "medic" and not far:
            p = Vector(a).lerp(Vector(b), 0.45)
            d = (Vector(b) - Vector(a)).normalized() * 0.05
            m.paint(WHITE).tube(p - d, p + d, 0.105, 6)
        m.paint(GLOVE).blk(hands[s], (0.09, 0.09, 0.11), 0.02)
    return m


# --- Vehicles: parts they share ------------------------------------------------

def mark(m, at, w, l):
    """Recognition panel in the side's colour, lying on a part."""
    m.paint(LIGHT, SIDE).blk((at[0], at[1] + 0.02, at[2]), (w, 0.05, l), 0.015)


def hatch(m, x, y, z, r, scopes=0, h=0.07):
    m.paint(SHADE, CAMO).tube((x, y - 0.02, z), (x, y + h, z), r, 10, r * 0.92)
    m.paint(BODY, CAMO).tube((x, y + h, z), (x, y + h + 0.03, z), r * 0.76, 10)
    if m.far:
        return
    m.paint(STEEL).blk((x, y + h + 0.04, z), (r * 0.5, 0.025, 0.04), 0)
    for k in range(scopes):
        t = math.tau * k / scopes + 0.4
        m.paint(GLASS).blk((x + r * 0.95 * math.cos(t), y + h * 0.75, z + r * 0.95 * math.sin(t)), (0.1, 0.07, 0.1), 0)


def aerial(m, x, y, z, h=1.5):
    m.paint(STEEL_D).tube((x, y, z), (x, y + 0.12, z), 0.05, 5)
    m.tube((x, y + 0.1, z), (x, y + h, z - 0.12 * h), 0.022, 3, 0.012)


def smoke_pots(m, x, y, z, n=3):
    """A bank of smoke dischargers pointing ahead and outwards."""
    s = 1 if x > 0 else -1
    for k in range(n):
        a = (x, y, z + 0.14 * k)
        m.paint(STEEL_D).tube(a, (x + s * 0.13, y + 0.12, z + 0.14 * k + 0.12), 0.055, 6)


def cannon(m, at, length, r, rise=0.0, brake=False, sleeve=True, evac=0.5):
    """Barrel from the mantlet at `at`, `length` long to its muzzle."""
    a = Vector(at)
    b = a + Vector((0, rise, length))

    def on(t):
        return a.lerp(b, t)
    m.paint(SHADE, CAMO).tube(on(0), on(0.09), r * 2.1, 8, r * 1.7)
    if sleeve:
        m.paint(BODY, CAMO).tube(on(0.05), on(evac - 0.02), r * 1.25, 8, r * 1.18)
    m.paint(STEEL).tube(on(0), on(1), r, 8, r * 0.86)
    if evac:
        m.paint(SHADE, CAMO).tube(on(evac), on(evac + 0.13), r * 1.6, 8)
    if brake:
        d = (b - a).normalized()
        for t0, t1 in ((0.93, 0.955), (0.968, 0.993)):
            m.paint(STEEL_D).tube(on(t0), on(t1), r * 1.75, 8)
        m.paint(STEEL_D).tube(on(0.92), b + d * 0.04, r * 1.2, 8)
    m.paint(BLACK).tube(b - (b - a) * 0.002, b + (b - a) * 0.004, r * 0.6, 6)


def machine_gun(m, x, y, z, l=0.9, shield=False):
    m.paint(STEEL).tube((x, y, z), (x, y + 0.16, z), 0.04, 5)
    m.paint(GUN).blk((x, y + 0.2, z), (0.1, 0.11, 0.42), 0.015)
    m.paint(STEEL).tube((x, y + 0.21, z + 0.2), (x, y + 0.21, z + l), 0.028, 5)
    if m.far:
        return
    m.paint(OLIVE).blk((x + 0.14, y + 0.17, z + 0.02), (0.16, 0.16, 0.22), 0.01)
    if shield:
        for s in (-1, 1):
            m.paint(SHADE, CAMO).tap((x + s * 0.24, y + 0.02, z + 0.26), (0.3, 0.04), (0.24, 0.04), 0.4, -0.06, 0.01)


def grille(m, x, y, z, w, l, slats):
    m.paint(STEEL_D).blk((x, y, z), (w, 0.05, l), 0.01)
    if not m.far:
        for k in range(slats):
            m.paint(SHADE, CAMO).blk((x, y + 0.035, z - l / 2 + l * (k + 0.5) / slats), (w * 0.94, 0.035, l / slats * 0.45), 0)


def fan(m, x, y, z, r):
    m.paint(STEEL).tube((x, y - 0.02, z), (x, y + 0.045, z), r, 10)
    m.paint(BLACK).tube((x, y + 0.04, z), (x, y + 0.05, z), r * 0.8, 10)
    if not m.far:
        for k in range(3):
            t = math.pi * k / 3
            m.paint(STEEL_L).tube((x - r * 0.8 * math.cos(t), y + 0.055, z - r * 0.8 * math.sin(t)), (x + r * 0.8 * math.cos(t), y + 0.055, z + r * 0.8 * math.sin(t)), 0.02, 4)
        m.paint(STEEL).tube((x, y + 0.04, z), (x, y + 0.08, z), r * 0.22, 6)


def roll(m, x, y, z, w, r=0.13, col=CANVAS_L):
    """Rolled canvas lying across."""
    m.paint(col).tube((x - w / 2, y, z), (x + w / 2, y, z), r, 8)
    if not m.far:
        for t in (-0.3, 0.3):
            m.paint(WEBBING).tube((x + t * w - 0.025, y, z), (x + t * w + 0.025, y, z), r * 1.08, 8)


def basket(m, z, y, w, l, h):
    """Stowage rack at the back of a turret: floor, rails, and what is in it."""
    m.paint(STEEL_D).blk((0, y, z), (w, 0.04, l), 0)
    m.paint(CANVAS).blk((-w * 0.24, y + h * 0.45, z), (w * 0.4, h * 0.8, l * 0.72), 0.05)
    m.paint(OLIVE).blk((w * 0.12, y + h * 0.35, z), (w * 0.22, h * 0.62, l * 0.7), 0.03)
    roll(m, w * 0.36, y + h * 0.4, z, w * 0.2, h * 0.36)
    if m.far:
        return
    for t in (0.5, 1.0):
        m.paint(STEEL).tube((-w / 2, y + h * t, z - l / 2), (w / 2, y + h * t, z - l / 2), 0.02, 4)
        for s in (-1, 1):
            m.tube((s * w / 2, y + h * t, z - l / 2), (s * w / 2, y + h * t, z + l / 2), 0.02, 4)
    for x in (-0.5, -0.17, 0.17, 0.5):
        m.tube((x * w, y, z - l / 2), (x * w, y + h, z - l / 2), 0.02, 4)


def tracks(m, length, width, track_w, wheels, skirt=0.0, guard_y=1.0, r=0.3):
    """Running gear on both sides, `width` over the tracks, under track guards
    with the side's panel at the back. `skirt`: share of the length hung with
    side plates, from the front."""
    l = length / 2
    edge = [(-l + 0.02, 0.62), (-l + 0.14, 0.34), (-l + 0.55, 0.0), (l - 0.7, 0.0), (l - 0.16, 0.38), (l - 0.02, 0.66), (l - 0.16, 0.9), (-l + 0.16, 0.88)]
    for s in (-1, 1):
        mid, outer = s * (width / 2 - track_w / 2), s * width / 2
        m.paint(RUBBER).prof(edge, *sorted((outer - s * 0.05, outer - s * track_w)), bevel=0)
        if not m.far:
            # Track shoes evenly round the belt, each on its way to the place
            # of the next. Those along the ground and under the guard do not show.
            runs = [(Vector(a), Vector(b), (Vector(b) - Vector(a)).length) for a, b in zip(edge, edge[1:] + edge[:1])]
            belt = sum(d for _, _, d in runs)
            shoes = round(belt / PITCH)
            spots = []
            for k in range(shoes):
                on = belt * (k + 0.5) / shoes
                for a, b, d in runs:
                    if on <= d:
                        spots.append(a + (b - a) * on / d)
                        break
                    on -= d
            for k, at in enumerate(spots):
                if abs(at.x) < l - (1.35 if at.x > 0 and at.y > 0.3 else 0.85):
                    continue
                to = spots[k - 1] - at  # the belt runs forward on top
                m.moving(LINK, s, to.x, to.y).paint(SHOE).blk((mid, at.y, at.x), (track_w - 0.03, 0.1, 0.17), 0)
            for k in range(wheels):
                z = -l + 0.72 + (length - 1.6) * k / (wheels - 1)
                m.moving(ROAD_WHEEL, s, z, r)
                m.paint(SHADE, CAMO).tube((outer - s * 0.08, r, z), (outer, r, z), r * 0.86, 10)
                m.paint(STEEL_L).blk((outer, r, z), (0.04, r * 1.4, 0.1), 0)
            for z in (-l + 0.42, l - 0.42):
                m.moving(ROAD_WHEEL, s, z, 0.6)
                m.paint(STEEL).tube((outer - s * 0.08, 0.6, z), (outer, 0.6, z), 0.24, 8)
                m.paint(STEEL_D).blk((outer, 0.6, z), (0.03, 0.4, 0.08), 0)
            m.moving()
        # Track guard, open in front, and plates hanging from it.
        m.paint(SHADE, CAMO).blk((mid + s * 0.01, guard_y, -0.35), (track_w + 0.06, 0.07, length - 0.84), 0.015)
        n = 5
        run = (length - 0.5) * skirt
        for k in range(n if skirt else 0):
            z = l - 0.3 - run * (k + 0.5) / n
            m.paint(BODY if k % 2 else SHADE, CAMO).blk((outer + s * 0.015, guard_y - 0.27, z), (0.05, 0.52, run / n - 0.04), 0.01)
        mark(m, (mid + s * 0.01, guard_y + 0.045, -length * 0.3), track_w + 0.02, length * 0.26)
        # Mudguards and lamps in front.
        m.paint(RUBBER).tap((mid, guard_y - 0.18, l - 0.72), (track_w, 0.05), (track_w, 0.05), 0.2, -0.06, 0)


def lamps(m, x, y, z):
    for s in (-1, 1):
        m.paint(STEEL_D).blk((s * x, y, z), (0.24, 0.17, 0.14), 0.02)
        m.paint(rgb("d8d2b0")).tube((s * x, y, z + 0.06), (s * x, y, z + 0.09), 0.06, 6)


def toolbox(m, x, y, z, w, h, l, col=BODY, mask=CAMO):
    m.paint(col, mask).blk((x, y + h / 2, z), (w, h, l), 0.025)
    if not m.far:
        m.paint(DEEP, CAMO).blk((x, y + h + 0.003, z), (w * 0.9, 0.012, 0.03), 0)


# --- Vehicles --------------------------------------------------------------------

def tank(h, t):
    L, W = 6.8, 3.6
    tracks(h, L, W, 0.62, 7, 0.72, 1.02)
    h.paint(BODY, CAMO).prof([(-3.3, 0.5), (2.8, 0.36), (3.34, 0.78), (1.75, 1.36), (-0.9, 1.36), (-1.1, 1.42), (-3.2, 1.42), (-3.38, 1.1)], -1.2, 1.2, 0.04)
    # Glacis: driver's hatch, spare shoes, lamps, tow hooks.
    hatch(h, 0.0, 1.36, 1.42, 0.27)
    lamps(h, 1.0, 1.12, 2.62)
    if not h.far:
        for x in (-0.52, -0.26, 0.0, 0.26, 0.52):
            h.paint(TREAD).blk((x, 1.12, 2.5), (0.2, 0.1, 0.3), 0.015)
        for s in (-1, 1):
            h.paint(STEEL).blk((s * 0.85, 0.72, 3.3), (0.12, 0.14, 0.14), 0.02)
            # Tow cable along the side of the deck.
            h.paint(STEEL_D).tube((s * 1.1, 1.45, -0.7), (s * 1.1, 1.38, 1.5), 0.03, 4)
            toolbox(h, s * 1.5, 1.05, 0.65, 0.42, 0.2, 1.0)
    grille(h, 0, 1.43, -1.6, 1.9, 0.62, 5)
    for x in (-0.55, 0.55):
        fan(h, x, 1.43, -2.5, 0.42)
    for s in (-1, 1):
        h.paint(STEEL_D).blk((s * 0.95, 1.2, -3.36), (0.4, 0.2, 0.08), 0.02)
    # Turret: long wedge cheeks, flat roof, rack behind.
    foot = [(-0.55, 1.45), (0.55, 1.45), (1.28, 0.55), (1.25, -1.35), (-1.25, -1.35), (-1.28, 0.55)]
    waist = [(-0.62, 1.62), (0.62, 1.62), (1.38, 0.55), (1.3, -1.5), (-1.3, -1.5), (-1.38, 0.55)]
    roof = [(-0.5, 0.75), (0.5, 0.75), (1.0, 0.35), (1.0, -1.35), (-1.0, -1.35), (-1.0, 0.35)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.18, 14)
    t.paint(LIGHT, CAMO).plan([(0.04, foot), (0.26, waist), (0.74, roof)], 0.04)
    mark(t, (0, 0.74, -0.72), 1.9, 1.15)
    hatch(t, 0.48, 0.76, -0.42, 0.34, 6, 0.13)
    hatch(t, -0.5, 0.76, -0.42, 0.29)
    machine_gun(t, -0.5, 0.86, -0.02, 0.95)
    t.paint(SHADE, CAMO).blk((0.52, 0.85, 0.3), (0.34, 0.26, 0.36), 0.03)    # gunner's sight
    t.paint(LENS).blk((0.52, 0.87, 0.485), (0.22, 0.14, 0.02), 0)
    t.paint(STEEL).tube((0.0, 0.74, -1.1), (0.0, 0.92, -1.1), 0.07, 6)       # wind mast
    basket(t, -1.78, 0.2, 2.3, 0.55, 0.42)
    for s in (-1, 1):
        if not t.far:
            smoke_pots(t, s * 1.18, 0.42, 0.1)
            toolbox(t, s * 1.27, 0.2, -0.85, 0.2, 0.34, 0.8)
        aerial(t, s * 0.92, 0.74, -1.28)
    t.paint(SHADE, CAMO).tap((0, 0.1, 1.35), (0.85, 0.6), (0.7, 0.4), 0.52, -0.05, 0.04)
    cannon(t, (0, 0.38, 1.55), 3.45, 0.12)
    return (0, 1.4, -0.1)


def hull(m, length, half, deck, glacis=1.5, step=0.0, bevel=0.04):
    """Body between the tracks: sloped nose, flat deck, the back `step` higher."""
    l = length / 2
    pts = [(-l + 0.1, 0.5), (l - 0.6, 0.36), (l - 0.06, 0.78), (l - glacis, deck)]
    if step:
        pts += [(-l + 2.5, deck), (-l + 2.3, deck + step)]
    pts += [(-l + 0.2, deck + step), (-l + 0.02, 0.9 + step)]
    m.paint(BODY, CAMO).prof(pts, -half, half, bevel)


def tyres(m, places, width, r, w=0.3, steered=1):
    """A pair of wheels at each z of `places`, from the back; the last
    `steered` pairs steer."""
    for k, z in enumerate(places):
        for s in (-1, 1):
            o = s * width / 2
            steers = k >= len(places) - steered
            m.moving(STEERED if steers else TYRE, s, z, r)
            first = len(m.f)
            m.paint(RUBBER).tube((o - s * w, r, z), (o - s * 0.02, r, z), r, 12, bevel=0.04)
            if not m.far:
                m.paint(SHADE, CAMO).tube((o - s * 0.06, r, z), (o - s * 0.005, r, z), r * 0.56, 8)
                m.paint(STEEL).tube((o - s * 0.03, r, z), (o, r, z), r * 0.2, 6)
                # Bolts on the hub and lugs on the tread show it rolling.
                for b in range(3):
                    a = math.tau * b / 3
                    m.paint(STEEL_L).blk((o - s * 0.005, r + math.cos(a) * r * 0.38, z + math.sin(a) * r * 0.38), (0.03, 0.09, 0.09), 0)
                for b in range(6):
                    a = math.tau * (b + 0.5) / 6
                    m.paint(SHOE).blk((o - s * (w / 2 + 0.01), r + math.cos(a) * r * 0.94, z + math.sin(a) * r * 0.94), (w - 0.08, 0.09, 0.09), 0)
            if steers:
                m.f[first:] = [(f[0], f[1] if f[2] != CAMO else STEEL, o - s * w / 2, f[3]) for f in m.f[first:]]
            m.moving()


def cab(m, z0, z1, w, y0, y1, roof_w, mark_l):
    """Truck cab from z0 to z1 with windscreen, side windows, doors, mirrors."""
    mid = y0 + (y1 - y0) * 0.5
    m.paint(BODY, CAMO).solid([[(-w / 2, y0, z0), (w / 2, y0, z0), (w / 2, y0, z1), (-w / 2, y0, z1)],
                               [(-w / 2, mid, z0), (w / 2, mid, z0), (w / 2, mid, z1), (-w / 2, mid, z1)],
                               [(-roof_w / 2, y1, z0 + 0.03), (roof_w / 2, y1, z0 + 0.03), (roof_w / 2, y1, z1 - 0.42), (-roof_w / 2, y1, z1 - 0.42)]], 0.04)
    a, b = Vector((0, mid + 0.06, z1 + 0.0)), Vector((0, y1 - 0.06, z1 - 0.36))
    for s in (-1, 1):  # windscreen in two panes
        x0, x1 = sorted((s * 0.04, s * (roof_w / 2 - 0.08)))
        m.paint(GLASS).solid([[(x0, a.y, a.z - 0.1), (x1, a.y, a.z - 0.1), (x1, a.y, a.z + 0.01), (x0, a.y, a.z + 0.01)],
                              [(x0, b.y, b.z - 0.1), (x1, b.y, b.z - 0.1), (x1, b.y, b.z + 0.01), (x0, b.y, b.z + 0.01)]])
    mark(m, (0, y1, (z0 + z1 - 0.4) / 2), roof_w - 0.12, mark_l)
    if m.far:
        return
    for s in (-1, 1):
        m.paint(GLASS).blk((s * (w + roof_w) / 4, (mid + y1) / 2, (z0 + z1) / 2 - 0.1), (0.1, (y1 - mid) * 0.62, (z1 - z0) * 0.42), 0)
        m.paint(STEEL_D).blk((s * (w / 2 + 0.02), mid + 0.28, z1 - 0.12), (0.12, 0.26, 0.05), 0.01)
        m.paint(STEEL).blk((s * (w / 2 - 0.18), y0 + 0.02, z1 + 0.015), (0.2, 0.14, 0.05), 0.01)
    m.paint(STEEL_D).blk((0, y0 + (mid - y0) * 0.55, z1 + 0.005), (w * 0.5, (mid - y0) * 0.5, 0.04), 0)


def bricks(m, rows, size, gap=0.05):
    """Blocks of reactive armour; rows of (x from, x to, y, z, how many)."""
    for x0, x1, y, z, n in rows:
        w = (x1 - x0) / n
        for k in range(n):
            m.paint(LIGHT if k % 2 else SHADE, CAMO).blk((x0 + w * (k + 0.5), y, z), (w - gap, size[0], size[1]), 0.02)


def light_tank(h, t):
    L = 5.4
    tracks(h, L, 2.8, 0.5, 5, 0.0, 0.98)
    hull(h, L, 0.93, 1.3, 1.6)
    hatch(h, -0.42, 1.24, 1.2, 0.25)
    lamps(h, 0.72, 1.0, 2.2)
    grille(h, 0.35, 1.32, -1.75, 1.0, 1.0, 5)
    fan(h, -0.5, 1.32, -1.75, 0.32)
    if not h.far:
        for s in (-1, 1):
            toolbox(h, s * 1.16, 1.0, 0.55, 0.36, 0.18, 0.9)
    # Small rounded turret.
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.05, 0), 0.86, 12)
    foot = [(-0.35, 0.95), (0.35, 0.95), (0.86, 0.35), (0.86, -0.7), (0.5, -1.05), (-0.5, -1.05), (-0.86, -0.7), (-0.86, 0.35)]
    roof = [(x * 0.68, z * 0.72 - 0.05) for x, z in foot]
    t.paint(LIGHT, CAMO).plan([(0.03, foot), (0.3, [(x * 0.97, z * 0.98) for x, z in foot]), (0.62, roof)], 0.04)
    mark(t, (0, 0.62, -0.32), 1.0, 0.75)
    hatch(t, 0.28, 0.64, -0.2, 0.26, 5, 0.1)
    t.paint(SHADE, CAMO).blk((-0.3, 0.7, 0.18), (0.24, 0.2, 0.26), 0.02)
    t.paint(LENS).blk((-0.3, 0.72, 0.315), (0.15, 0.1, 0.02), 0)
    roll(t, 0, 0.32, -1.08, 1.1, 0.13)
    aerial(t, -0.45, 0.55, -0.72)
    if not t.far:
        for s in (-1, 1):
            smoke_pots(t, s * 0.78, 0.36, 0.2)
    cannon(t, (0, 0.32, 0.8), 2.5, 0.09, brake=True)
    return (0, 1.3, 0.1)


def heavy_tank(h, t):
    L = 7.6
    tracks(h, L, 4.1, 0.76, 7, 1.0, 1.04)
    hull(h, L, 1.32, 1.52, 1.7, 0.06)
    bricks(h, [(-1.2, 1.2, 1.27, 2.75, 6), (-1.2, 1.2, 1.03, 3.2, 6)], (0.16, 0.38))
    hatch(h, 0, 1.5, 1.75, 0.27)
    lamps(h, 1.1, 1.5, 2.1)
    grille(h, 0, 1.59, -1.95, 2.0, 0.6, 5)
    for x in (-0.62, 0.62):
        fan(h, x, 1.59, -2.9, 0.46)
    for s in (-1, 1):  # fuel drums across the back
        h.paint(BODY, CAMO).tube((s * 0.12, 1.5, -3.52), (s * 1.2, 1.5, -3.52), 0.25, 8, bevel=0.03)
    foot = [(-0.8, 1.55), (0.8, 1.55), (1.6, 0.6), (1.55, -1.7), (-1.55, -1.7), (-1.6, 0.6)]
    waist = [(-0.9, 1.75), (0.9, 1.75), (1.72, 0.6), (1.6, -1.85), (-1.6, -1.85), (-1.72, 0.6)]
    roof = [(-0.75, 0.8), (0.75, 0.8), (1.25, 0.35), (1.25, -1.7), (-1.25, -1.7), (-1.25, 0.35)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.45, 14)
    t.paint(LIGHT, CAMO).plan([(0.04, foot), (0.32, waist), (0.92, roof)], 0.05)
    mark(t, (0, 0.92, -0.92), 2.35, 1.4)
    hatch(t, 0.62, 0.95, -0.55, 0.38, 6, 0.16)
    hatch(t, -0.62, 0.95, -0.55, 0.32)
    machine_gun(t, 0.62, 1.1, -0.1, 1.05, True)
    for x in (-0.55, 0.62):
        t.paint(SHADE, CAMO).blk((x, 1.03, 0.45), (0.38, 0.26, 0.38), 0.03)
        t.paint(LENS).blk((x, 1.05, 0.645), (0.24, 0.14, 0.02), 0)
    if not t.far:
        # Reactive blocks on the cheeks.
        for s in (-1, 1):
            for k in range(3):
                t.at(s * (0.95 + 0.3 * k), 0.66, 1.18 - 0.38 * k, yaw=s * 45, pitch=0)
                t.paint(BODY if k % 2 else SHADE, CAMO).blk((0, 0, 0), (0.42, 0.18, 0.34), 0.03)
            t.at()
            smoke_pots(t, s * 1.5, 0.5, -0.3, 4)
    basket(t, -2.14, 0.24, 2.9, 0.55, 0.5)
    for s in (-1, 1):
        aerial(t, s * 1.15, 0.92, -1.6, 1.7)
    t.paint(SHADE, CAMO).tap((0, 0.12, 1.6), (1.1, 0.65), (0.9, 0.45), 0.64, -0.05, 0.05)
    cannon(t, (0, 0.45, 1.75), 3.8, 0.16, brake=True, evac=0.45)
    return (0, 1.55, -0.2)


def breakthrough_tank(h, t):
    L = 8.6
    tracks(h, L, 4.7, 0.95, 8, 1.0, 1.08)
    hull(h, L, 1.42, 1.68, 1.9, 0.06)
    # Mine plough: a blade in front on two arms, teeth below.
    h.paint(SHADE, CAMO).tap((0, 0.42, 4.14), (3.7, 0.18), (3.7, 0.22), 0.85, 0.03, 0.03)
    for s in (-1, 1):
        h.paint(STEEL).tube((s * 1.15, 0.8, 3.3), (s * 1.15, 0.95, 4.1), 0.1, 6)
    if not h.far:
        for k in range(9):
            h.paint(STEEL_D).tap((-1.68 + k * 0.42, 0.08, 4.17), (0.08, 0.1), (0.13, 0.14), 0.4, -0.02, 0)
    bricks(h, [(-1.3, 1.3, 1.36, 3.05, 6), (-1.3, 1.3, 1.1, 3.5, 6)], (0.18, 0.4))
    hatch(h, 0, 1.66, 1.95, 0.3)
    lamps(h, 1.2, 1.66, 2.25)
    grille(h, 0, 1.75, -2.3, 2.2, 0.62, 5)
    for x in (-0.68, 0.68):
        fan(h, x, 1.75, -3.3, 0.52)
    for s in (-1, 1):
        h.paint(STEEL_D).tube((s * 1.32, 1.6, -3.9), (s * 1.32, 2.0, -4.0), 0.12, 8)
    foot = [(-1.3, 1.75), (1.3, 1.75), (1.85, 0.9), (1.85, -1.7), (1.4, -2.2), (-1.4, -2.2), (-1.85, -1.7), (-1.85, 0.9)]
    waist = [(-1.35, 1.95), (1.35, 1.95), (2.0, 0.9), (1.95, -1.75), (1.45, -2.35), (-1.45, -2.35), (-1.95, -1.75), (-2.0, 0.9)]
    roof = [(-1.1, 1.0), (1.1, 1.0), (1.5, 0.5), (1.5, -1.55), (1.1, -2.0), (-1.1, -2.0), (-1.5, -1.55), (-1.5, 0.5)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.75, 16)
    t.paint(LIGHT, CAMO).plan([(0.04, foot), (0.38, waist), (1.08, roof)], 0.05)
    mark(t, (0, 1.08, -1.0), 2.7, 1.45)
    for s in (-1, 1):
        hatch(t, s * 0.8, 1.1, -0.65, 0.4, 6, 0.18)
        t.paint(SHADE, CAMO).blk((s * 0.62, 1.2, 0.5), (0.42, 0.28, 0.42), 0.03)
        t.paint(LENS).blk((s * 0.62, 1.22, 0.715), (0.28, 0.15, 0.02), 0)
        aerial(t, s * 1.35, 1.08, -1.75, 1.8)
        if not t.far:
            smoke_pots(t, s * 1.78, 0.6, -0.4, 5)
            for k in range(3):
                t.at(s * (1.2 + 0.24 * k), 0.82, 1.32 - 0.42 * k, yaw=s * 50)
                t.paint(BODY if k % 2 else SHADE, CAMO).blk((0, 0, 0), (0.46, 0.2, 0.36), 0.03)
            t.at()
    machine_gun(t, 0.8, 1.28, -0.2, 1.1, True)
    machine_gun(t, -0.8, 1.28, -0.2, 1.1, True)
    if not t.far:
        for k in range(4):  # stores along the back
            t.paint(CANVAS if k % 2 else OLIVE).blk((-0.9 + k * 0.6, 0.62, -2.45), (0.52, 0.42, 0.34), 0.04)
    t.paint(SHADE, CAMO).tap((0, 0.14, 1.9), (2.1, 0.6), (1.8, 0.42), 0.78, -0.05, 0.05)
    for s in (-0.55, 0.55):
        cannon(t, (s, 0.55, 2.0), 3.5, 0.15, brake=True, evac=0.45)
    return (0, 1.7, -0.3)


def tank_destroyer(h, t):
    """Low, open on top, with a gun longer than the vehicle."""
    L = 6.6
    tracks(h, L, 3.3, 0.55, 6, 0.0, 0.98)
    hull(h, L, 1.13, 1.12, 2.2)
    hatch(h, -0.5, 1.06, 1.35, 0.25)
    hatch(h, 0.5, 1.06, 1.35, 0.25)
    lamps(h, 0.95, 0.95, 2.5)
    grille(h, 0, 1.13, 0.55, 1.6, 0.6, 5)
    if not h.far:
        for s in (-1, 1):
            toolbox(h, s * 1.38, 1.0, 0.6, 0.4, 0.2, 1.1)
            h.paint(CANVAS_D).tube((s * 1.38, 1.14, -0.3), (s * 1.38, 1.14, 0.0), 0.12, 6)
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.05, 0), 1.05, 12)
    # Open mount: floor, sloped shield, side and back plates, breech, seats, shells.
    t.paint(DEEP, CAMO).blk((0, 0.08, -0.25), (2.1, 0.08, 2.1), 0.01)
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.02, s * 1.13))
        t.paint(LIGHT, CAMO).prof([(-1.28, 0.05), (1.0, 0.05), (0.62, 0.7), (-1.28, 0.62)], x0, x1, 0.015)
        mark(t, (s * 1.07, 0.64, -0.55), 0.24, 1.3)
        x0, x1 = sorted((s * 0.24, s * 1.13))
        t.paint(LIGHT, CAMO).solid([[(x0, 0.05, 1.62 - abs(x0) * 0.35), (x1, 0.05, 1.62 - abs(x1) * 0.35), (x1, 0.05, 1.5 - abs(x1) * 0.35), (x0, 0.05, 1.5 - abs(x0) * 0.35)],
                                    [(x0, 0.76, 0.95 - abs(x0) * 0.25), (x1, 0.76, 0.95 - abs(x1) * 0.25), (x1, 0.76, 0.83 - abs(x1) * 0.25), (x0, 0.76, 0.83 - abs(x0) * 0.25)]], 0.015)
    mark(t, (0, 0.58, -1.2), 2.2, 0.26)
    t.paint(LIGHT, CAMO).blk((0, 0.33, -1.24), (2.2, 0.5, 0.1), 0.015)
    t.paint(STEEL).blk((0, 0.4, 0.1), (0.4, 0.38, 0.9), 0.04)
    t.paint(STEEL_L).blk((0, 0.4, -0.42), (0.3, 0.28, 0.16), 0.02)
    if not t.far:
        for s in (-1, 1):
            t.paint(CANVAS_D).tube((s * 0.62, 0.12, -0.1), (s * 0.62, 0.34, -0.1), 0.17, 8)
        for k in range(6):
            t.paint(rgb("a8813c")).tube((-0.75 + k * 0.17, 0.2, -1.0), (-0.75 + k * 0.17, 0.2, -0.55), 0.065, 6)
        t.paint(OLIVE).blk((0.7, 0.24, -0.85), (0.42, 0.24, 0.42), 0.02)
    aerial(t, -1.05, 0.62, -1.15)
    t.paint(SHADE, CAMO).tap((0, 0.08, 1.15), (0.6, 0.7), (0.46, 0.4), 0.58, -0.15, 0.04)
    cannon(t, (0, 0.38, 1.3), 5.1, 0.125, brake=True, evac=0.0, sleeve=False)
    return (0, 1.15, -0.8)


def apc(h, t):
    tyres(h, (-2.55, -1.05, 0.85, 2.35), 3.0, 0.55, 0.36, 2)
    h.paint(DEEP, CAMO).prof([(-3.2, 0.42), (2.7, 0.42), (3.1, 0.75), (-3.3, 0.75)], -0.95, 0.95)
    # Boat-shaped body: widest at the waist, leaning in to the roof.
    low = [(-1.1, 2.95), (1.1, 2.95), (1.15, -3.3), (-1.15, -3.3)]
    waist = [(-1.2, 3.48), (1.2, 3.48), (1.42, 1.8), (1.42, -3.38), (-1.42, -3.38), (-1.42, 1.8)]
    roof = [(-0.95, 1.9), (0.95, 1.9), (1.08, 1.0), (1.08, -3.3), (-1.08, -3.3), (-1.08, 1.0)]
    low6 = [low[0], low[1], (1.15, 1.8), low[2], low[3], (-1.15, 1.8)]
    h.paint(BODY, CAMO).plan([(0.68, low6), (1.12, waist), (2.0, roof)], 0.04)
    mark(h, (0, 1.99, -2.05), 1.75, 1.9)
    if not h.far:
        for s in (-1, 1):
            h.paint(BODY, SIDE).blk((s * 0.4, 2.05, -2.05), (0.68, 0.05, 1.5), 0.015)   # troop hatches
            h.paint(STEEL).blk((s * 0.12, 2.09, -2.05), (0.05, 0.04, 0.3), 0)
            toolbox(h, s * 1.3, 1.36, -0.4, 0.2, 0.32, 1.2)
            h.paint(CANVAS).blk((s * 1.3, 1.5, -1.9), (0.22, 0.36, 0.9), 0.04)
            h.paint(STEEL_D).blk((s * 0.75, 1.3, 3.2), (0.3, 0.16, 0.14), 0.02)
            for z in (-1.8, -0.1, 1.6):
                h.paint(SHADE, CAMO).blk((s * 1.43, 0.98, z), (0.1, 0.12, 0.42), 0.01)
        h.paint(STEEL_D).tube((1.2, 1.7, 0.9), (1.2, 1.7, 1.9), 0.08, 6)      # exhaust
        h.paint(STEEL).tube((-0.6, 1.0, 3.42), (0.6, 1.0, 3.42), 0.05, 6)
    for x in (-0.55, 0.55):
        h.paint(GLASS).tap((x, 1.62, 2.38), (0.62, 0.3), (0.6, 0.12), 0.24, -0.16, 0)
    hatch(h, -0.52, 1.99, 1.45, 0.27, 4)
    grille(h, 0.5, 2.0, 1.35, 0.7, 0.7, 4)
    for s in (-1, 1):
        aerial(h, s * 0.98, 1.98, -3.15, 1.6)
    t.paint(SHADE, CAMO).tube((0, -0.02, 0), (0, 0.14, 0), 0.46, 10)
    t.paint(BODY, CAMO).blk((0, 0.32, 0.05), (0.36, 0.34, 0.6), 0.04)
    t.paint(OLIVE).blk((0.3, 0.32, 0.0), (0.22, 0.28, 0.4), 0.02)
    t.paint(LENS).blk((-0.24, 0.36, 0.2), (0.12, 0.16, 0.12), 0)
    t.paint(GUN).tube((0, 0.35, 0.3), (0, 0.35, 0.8), 0.075, 6)
    t.paint(STEEL).tube((0, 0.35, 0.8), (0, 0.35, 1.5), 0.05, 6)
    return (0, 2.0, 0.6)


def ifv(h, t):
    L = 6.4
    tracks(h, L, 3.2, 0.5, 6, 0.95, 1.12)
    hull(h, L, 1.13, 1.75, 2.1)
    for s in (-1, 1):  # upper sides over the tracks
        x0, x1 = sorted((s * 1.1, s * 1.5))
        h.paint(BODY, CAMO).prof([(-3.1, 1.15), (1.9, 1.15), (0.95, 1.62), (-3.1, 1.62)], x0, x1, 0.04)
    mark(h, (0, 1.74, -2.75), 1.9, 0.5)
    h.paint(SHADE, CAMO).blk((-0.42, 1.79, -1.85), (0.72, 0.07, 1.1), 0.02)
    h.paint(SHADE, CAMO).blk((0.42, 1.79, -1.85), (0.72, 0.07, 1.1), 0.02)
    hatch(h, -0.6, 1.62, 1.35, 0.26, 3)
    grille(h, 0.5, 1.68, 1.25, 0.85, 0.7, 5)
    lamps(h, 0.9, 1.1, 2.75)
    if not h.far:
        for s in (-1, 1):
            h.paint(CANVAS).blk((s * 1.32, 1.72, -1.2), (0.3, 0.2, 1.1), 0.04)
            toolbox(h, s * 1.32, 1.62, -2.4, 0.3, 0.16, 0.8)
        bricks(h, [(-0.95, 0.95, 1.2, 2.55, 4)], (0.12, 0.4))
    foot = [(-0.55, 1.0), (0.55, 1.0), (0.95, 0.4), (0.95, -0.95), (-0.95, -0.95), (-0.95, 0.4)]
    roof = [(-0.4, 0.5), (0.4, 0.5), (0.7, 0.2), (0.7, -0.85), (-0.7, -0.85), (-0.7, 0.2)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.05, 0), 0.92, 12)
    t.paint(LIGHT, CAMO).plan([(0.03, foot), (0.22, [(x * 1.04, z * 1.04) for x, z in foot]), (0.65, roof)], 0.04)
    mark(t, (0, 0.65, -0.52), 1.35, 0.6)
    hatch(t, 0.35, 0.67, -0.15, 0.25, 5, 0.1)
    hatch(t, -0.35, 0.67, -0.15, 0.23)
    t.paint(SHADE, CAMO).blk((0.0, 0.76, 0.25), (0.28, 0.22, 0.3), 0.02)
    t.paint(LENS).blk((0.0, 0.78, 0.405), (0.18, 0.12, 0.02), 0)
    # Twin missile box on the left.
    t.paint(OLIVE).blk((-1.2, 0.5, 0.1), (0.46, 0.46, 1.4), 0.03)
    for y in (0.39, 0.61):
        t.paint(BLACK).tube((-1.2, y, 0.79), (-1.2, y, 0.81), 0.09, 6)
    t.paint(STEEL).tube((-0.95, 0.4, 0.1), (-0.8, 0.4, 0.1), 0.08, 6)
    if not t.far:
        smoke_pots(t, 0.88, 0.35, 0.1)
        roll(t, 0.0, 0.3, -1.02, 1.3, 0.12)
    aerial(t, 0.6, 0.62, -0.78)
    cannon(t, (0.12, 0.35, 0.85), 2.45, 0.06, brake=True, evac=0.0, sleeve=False)
    return (0, 1.75, 0.2)


def scout_car(h, t):
    tyres(h, (-1.5, 1.45), 2.4, 0.55, 0.34)
    h.paint(DEEP, CAMO).blk((0, 0.62, 0), (1.5, 0.3, 4.3), 0.02)
    # Bonnet, cabin leaning in to the roof, tail.
    h.paint(BODY, CAMO).tap((0, 0.62, 1.5), (1.75, 1.6), (1.55, 1.4), 0.62, 0.0, 0.05)
    mark(h, (0, 1.23, 1.55), 1.35, 1.1)
    if not h.far:
        grille(h, 0, 1.28, 1.6, 0.6, 0.5, 4)
        for k in range(5):
            h.paint(STEEL_D).blk((-0.4 + k * 0.2, 0.92, 2.27), (0.1, 0.36, 0.05), 0)
    for z in (-1.5, 1.45):
        for s in (-1, 1):  # wheel arches
            h.paint(SHADE, CAMO).tap((s * 1.0, 1.08, z), (0.4, 1.25), (0.36, 0.9), 0.14, 0, 0.03)
    base = [(-0.98, 0.85), (0.98, 0.85), (1.05, -1.6), (-1.05, -1.6)]
    h.paint(BODY, CAMO).plan([(0.62, base), (1.2, base), (1.88, [(-0.72, 0.22), (0.72, 0.22), (0.78, -1.5), (-0.78, -1.5)])], 0.04)
    h.paint(BODY, CAMO).tap((0, 0.62, -1.9), (2.0, 0.9), (1.8, 0.8), 0.68, 0, 0.05)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.05, s * 0.78))
        h.paint(GLASS).solid([[(x0, 1.26, 0.74), (x1, 1.26, 0.74), (x1, 1.26, 0.84), (x0, 1.26, 0.84)], [(x0, 1.8, 0.22), (x1 * 0.93, 1.8, 0.22), (x1 * 0.93, 1.8, 0.32), (x0, 1.8, 0.32)]])
        for z in (-0.95, -0.15):
            h.paint(GLASS).tap((s * 0.96, 1.28, z), (0.1, 0.55), (0.1, 0.48), 0.42, 0, 0)
        h.paint(rgb("d8d2b0")).tube((s * 0.68, 0.98, 2.26), (s * 0.68, 0.98, 2.3), 0.1, 6)
        aerial(h, s * 0.85, 1.28, -2.05, 1.5)
    h.paint(STEEL).tube((-0.8, 0.72, 2.26), (0.8, 0.72, 2.26), 0.04, 5)
    h.paint(RUBBER).tube((0.35, 1.36, -1.95), (0.35, 1.5, -1.95), 0.36, 10)       # spare wheel
    h.paint(SHADE, CAMO).tube((0.35, 1.5, -1.95), (0.35, 1.52, -1.95), 0.18, 8)
    h.paint(OLIVE).blk((-0.5, 1.45, -1.95), (0.4, 0.32, 0.5), 0.03)
    h.paint(STEEL_D).blk((0, 0.75, -2.41), (1.7, 0.14, 0.08), 0.02)
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.08, 0), 0.42, 10)
    t.paint(BLACK).tube((0, 0.08, 0), (0, 0.09, 0), 0.3, 10)
    for s in (-1, 1):
        t.paint(BODY, CAMO).blk((s * 0.4, 0.26, 0.05), (0.06, 0.36, 0.62), 0.01)
        x0, x1 = sorted((s * 0.08, s * 0.43))
        t.solid([[(x0, 0.06, 0.4), (x1, 0.06, 0.34), (x1, 0.06, 0.4), (x0, 0.06, 0.46)], [(x0, 0.62, 0.3), (x1, 0.62, 0.24), (x1, 0.62, 0.3), (x0, 0.62, 0.36)]], 0.01)
    t.paint(GUN).blk((0, 0.38, 0.2), (0.12, 0.15, 0.6), 0.015)
    t.paint(OLIVE).blk((0.2, 0.34, 0.12), (0.2, 0.2, 0.28), 0.015)
    t.paint(STEEL).tube((0, 0.4, 0.45), (0, 0.4, 1.6), 0.045, 6)
    return (0, 1.9, -0.8)


def spg(h, t):
    """Big square turret at the back, very long raised barrel."""
    L = 6.8
    tracks(h, L, 3.4, 0.55, 7, 0.0, 1.0)
    hull(h, L, 1.18, 1.35, 1.7)
    hatch(h, -0.6, 1.33, 1.35, 0.27)
    grille(h, 0.45, 1.36, 1.2, 1.0, 0.8, 5)
    lamps(h, 0.95, 1.05, 2.75)
    if not h.far:
        h.paint(STEEL).tube((0, 1.2, 2.5), (0, 1.75, 2.3), 0.05, 5)     # barrel rest
        for s in (-1, 1):
            toolbox(h, s * 1.42, 1.02, 0.9, 0.4, 0.2, 1.2)
            h.paint(STEEL).tap((s * 0.7, 0.15, -3.32), (0.7, 0.08), (0.7, 0.08), 0.6, 0.05, 0.01)   # spades
    foot = [(-1.1, 1.3), (1.1, 1.3), (1.42, 0.75), (1.42, -1.75), (-1.42, -1.75), (-1.42, 0.75)]
    roof = [(-0.95, 0.85), (0.95, 0.85), (1.2, 0.45), (1.2, -1.65), (-1.2, -1.65), (-1.2, 0.45)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.3, 14)
    t.paint(LIGHT, CAMO).plan([(0.04, foot), (0.5, [(x * 1.02, z * 1.02) for x, z in foot]), (1.34, roof)], 0.05)
    mark(t, (0, 1.34, 0.3), 1.95, 0.9)
    hatch(t, 0.65, 1.36, -0.62, 0.34, 6, 0.14)
    t.paint(SHADE, CAMO).blk((-0.55, 1.39, -0.65), (0.8, 0.07, 0.95), 0.02)
    machine_gun(t, 0.65, 1.5, -0.25, 0.95)
    t.paint(SHADE, CAMO).blk((-0.55, 1.46, 0.62), (0.32, 0.24, 0.3), 0.02)
    t.paint(LENS).blk((-0.55, 1.48, 0.775), (0.2, 0.12, 0.02), 0)
    if not t.far:
        for s in (-1, 1):
            toolbox(t, s * 1.4, 0.35, -0.7, 0.16, 0.45, 1.3)
            smoke_pots(t, s * 1.22, 0.75, 0.5)
        for k in range(3):
            t.paint(CANVAS if k % 2 else OLIVE).blk((-0.75 + k * 0.75, 0.62, -1.88), (0.66, 0.5, 0.24), 0.04)
    aerial(t, -1.05, 1.32, -1.5, 1.6)
    t.paint(SHADE, CAMO).tap((0, 0.35, 1.2), (0.95, 0.7), (0.8, 0.45), 0.85, -0.1, 0.05)
    cannon(t, (0, 0.78, 1.3), 5.3, 0.15, 1.27, brake=True, evac=0.4, sleeve=False)
    return (0, 1.35, -1.3)


def mortar(h, t):
    """Open-topped carrier with a short fat tube pointing up."""
    L = 5.4
    tracks(h, L, 3.0, 0.5, 5, 0.0, 1.0)
    hull(h, L, 1.03, 1.2, 1.5)
    hatch(h, -0.5, 1.18, 1.5, 0.25)
    grille(h, 0.45, 1.2, 1.45, 0.8, 0.55, 4)
    lamps(h, 0.8, 0.98, 2.2)
    h.paint(DEEP, CAMO).blk((0, 1.22, -0.75), (1.9, 0.06, 3.1), 0)
    for s in (-1, 1):
        h.paint(BODY, CAMO).tap((s * 1.06, 1.15, -0.75), (0.16, 3.35), (0.12, 3.25), 0.66, 0, 0.02)
        mark(h, (s * 1.07, 1.81, -0.75), 0.28, 3.2)
        if not h.far:
            h.paint(CANVAS_D).blk((s * 0.86, 1.4, -1.9), (0.22, 0.2, 0.7), 0.03)   # benches
            for k in range(5):  # bombs along the wall
                h.paint(OLIVE).tube((s * 0.84, 1.26, -0.95 + k * 0.24), (s * 0.84, 1.6, -0.95 + k * 0.24), 0.08, 6, 0.03)
    h.paint(BODY, CAMO).blk((0, 1.48, 0.92), (2.2, 0.64, 0.14), 0.02)
    h.paint(BODY, CAMO).blk((0, 1.42, -2.36), (2.2, 0.5, 0.12), 0.02)
    aerial(h, 0.95, 1.78, 0.75)
    t.paint(SHADE, CAMO).tube((0, 0.0, 0), (0, 0.12, 0), 0.68, 12)
    t.paint(STEEL_L).tube((0, 0.12, 0), (0, 0.14, 0), 0.48, 12)
    a, b = Vector((0, 0.2, -0.45)), Vector((0, 1.72, 0.92))
    t.paint(STEEL_D).tube(a - (b - a) * 0.04, a + (b - a) * 0.12, 0.27, 10)
    t.paint(STEEL).tube(a, b, 0.2, 10, bevel=0)
    t.paint(SHADE, CAMO).tube(a.lerp(b, 0.52), a.lerp(b, 0.62), 0.27, 10)
    t.paint(STEEL).tube(a.lerp(b, 0.93), b, 0.24, 10)
    t.paint(BLACK).tube(b, b + (b - a) * 0.004, 0.16, 10)
    for s in (-1, 1):
        t.paint(STEEL).tube((s * 0.45, 0.12, 0.5), a.lerp(b, 0.57), 0.05, 5)
    t.paint(GUN).blk((0.3, 0.95, 0.12), (0.14, 0.18, 0.2), 0.02)
    return (0, 1.25, -0.8)


def mrl(h, t):
    """Truck with a slanted box of rocket tubes."""
    tyres(h, (-2.8, -1.65, 1.3, 2.7), 2.9, 0.52, 0.36, 2)
    h.paint(DEEP, CAMO).blk((0, 0.8, -0.1), (1.1, 0.3, 6.9), 0.02)
    h.paint(BODY, CAMO).blk((0, 1.02, -1.35), (2.5, 0.14, 4.4), 0.02)
    cab(h, 1.75, 3.6, 2.6, 0.62, 2.16, 2.3, 0.9)
    for s in (-1, 1):
        h.paint(SHADE, CAMO).tap((s * 1.24, 1.05, -2.22), (0.4, 2.3), (0.38, 2.1), 0.1, 0, 0.02)
        h.paint(STEEL).tube((s * 1.15, 0.75, 0.0), (s * 1.15, 0.75, 0.8), 0.24, 8)      # tanks
        if not h.far:
            toolbox(h, s * 1.05, 1.08, 0.35, 0.5, 0.42, 0.8)
            h.paint(STEEL).tube((s * 1.1, 0.25, -3.45), (s * 1.1, 1.0, -3.45), 0.07, 6)   # legs
            h.paint(STEEL_D).tube((s * 1.1, 0.2, -3.45), (s * 1.1, 0.25, -3.45), 0.14, 8)
    h.paint(RUBBER).tube((0.0, 1.1, 1.3), (0.0, 1.62, 1.3), 0.4, 10)
    aerial(h, 1.0, 2.14, 1.9)
    up = Vector((0, 0.45, 1.0)).normalized()
    lift = Vector((0, up.z, -up.y))
    back = Vector((0, 0.62, -1.75))
    t.paint(SHADE, CAMO).tube((0, 0, 0), (0, 0.26, 0), 0.72, 12)
    for s in (-1, 1):
        t.paint(STEEL).tube((s * 0.5, 0.2, 0.3), back + up * 2.2 + Vector((s * 0.5, -0.1, 0)), 0.08, 6)
    cols, rows, step = 6, 3, 0.39
    for x in range(cols):
        for y in range(rows):
            a = back + Vector(((x - (cols - 1) / 2) * step, 0, 0)) + lift * (y * step)
            top = y == rows - 1
            if top or x in (0, cols - 1) or not t.far:
                t.paint(LIGHT if (x + y) % 2 else BODY, CAMO).tube(a, a + up * 3.4, 0.185, 8 if top else 6)
                t.paint(BLACK).tube(a + up * 3.4, a + up * 3.41, 0.14, 6)
                if not (x + y) % 4 and not t.far:
                    t.paint(RED).tube(a + up * 3.38, a + up * 3.44, 0.1, 6, 0.04)
    for k in (0.5, 1.7, 2.9):  # frames round the tubes
        c = back + up * k + lift * (rows - 1 + 0.52) * step
        t.paint(STEEL_D).tube(c + Vector((-1.19, 0, 0)), c + Vector((1.19, 0, 0)), 0.05, 4)
        for s in (-1, 1):
            t.tube(c + Vector((s * 1.17, 0, 0)), c + Vector((s * 1.17, 0, 0)) - lift * step * 2.9, 0.05, 4)
    return (0, 1.1, -1.2)


def aa_vehicle(h, t):
    """Two pairs of barrels raised on either side of a radar dish."""
    L = 6.2
    tracks(h, L, 3.2, 0.55, 6, 0.0, 1.0)
    hull(h, L, 1.08, 1.35, 1.5)
    hatch(h, -0.45, 1.33, 1.45, 0.26)
    grille(h, 0, 1.36, -2.3, 1.6, 0.9, 6)
    lamps(h, 0.85, 1.02, 2.5)
    if not h.far:
        for s in (-1, 1):
            toolbox(h, s * 1.32, 1.02, 0.7, 0.4, 0.22, 1.1)
    foot = [(-0.6, 1.05), (0.6, 1.05), (0.82, 0.5), (0.82, -1.3), (-0.82, -1.3), (-0.82, 0.5)]
    roof = [(-0.45, 0.65), (0.45, 0.65), (0.64, 0.3), (0.64, -1.1), (-0.64, -1.1), (-0.64, 0.3)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.0, 12)
    t.paint(LIGHT, CAMO).plan([(0.04, foot), (0.4, [(x * 1.03, z * 1.03) for x, z in foot]), (0.9, roof)], 0.04)
    mark(t, (0, 0.9, -0.1), 1.2, 0.95)
    hatch(t, 0, 0.92, 0.05, 0.28, 5, 0.1)
    for s in (-1, 1):
        # Gun pod: drum, cradle, two barrels with flash hiders, belt chute.
        t.paint(SHADE, CAMO).tube((s * 0.78, 0.62, 0.0), (s * 1.42, 0.62, 0.0), 0.34, 10, bevel=0.03)
        t.paint(BODY, CAMO).blk((s * 1.14, 0.62, -0.25), (0.5, 0.56, 1.0), 0.04)
        for x in (1.02, 1.28):
            a, b = Vector((s * x, 0.72, 0.15)), Vector((s * x, 1.95, 2.7))
            t.paint(GUN).tube(a, a.lerp(b, 0.35), 0.085, 6)
            t.paint(STEEL).tube(a, b, 0.05, 6)
            t.paint(STEEL_D).tube(a.lerp(b, 0.93), b, 0.075, 6, 0.09)
        t.paint(OLIVE).blk((s * 1.14, 0.98, -0.45), (0.36, 0.18, 0.44), 0.03)
        if not t.far:
            smoke_pots(t, s * 0.76, 0.3, 0.45)
    # Search dish on a mast behind, tracking dish in front.
    t.paint(STEEL).tube((0, 0.85, -0.9), (0, 1.3, -0.95), 0.08, 6)
    dish = [(-0.78, 0.0), (-0.45, -0.1), (0.45, -0.1), (0.78, 0.0), (0.45, -0.18), (-0.45, -0.18)]
    t.paint(WHITE).plan([(1.12, [(x, z - 0.9) for x, z in dish]), (1.75, [(x * 0.9, z - 1.12) for x, z in dish])], 0)
    if not t.far:
        for k in range(3):
            y = 1.25 + k * 0.18
            t.paint(STEEL_L).tube((-0.68, y, -1.13 - k * 0.055), (0.68, y, -1.13 - k * 0.055), 0.02, 4)
        t.paint(STEEL).tube((0, 1.3, -0.95), (0, 1.45, -0.55), 0.03, 4)
    t.paint(WHITE).tube((0, 0.55, 1.0), (0, 0.62, 1.16), 0.2, 10, 0.27)
    t.paint(STEEL_D).tube((0, 0.62, 1.16), (0, 0.63, 1.18), 0.22, 10)
    return (0, 1.35, -0.2)


def bridge_layer(h, _t):
    """Folded bridge spans stacked over the whole length."""
    L = 6.8
    tracks(h, L, 3.5, 0.62, 7, 0.0, 1.02)
    hull(h, L, 1.15, 1.3, 1.6)
    for s in (-1, 1):
        for k, (y, l0, l1) in enumerate(((1.42, 6.9, 6.3), (1.72, 6.3, 5.2))):
            h.paint(CANVAS if k else CANVAS_D).tap((s * 0.88, y, 0.28), (0.92, l0), (0.92, l1), 0.28, 0, 0.02)
        if not h.far:
            for k in range(11):   # treads across each trackway
                h.paint(CANVAS_L).blk((s * 0.88, 2.015, -2.2 + k * 0.5), (0.86, 0.04, 0.09), 0)
            for e in (-1, 1):
                h.paint(STEEL).blk((s * 0.88 + e * 0.43, 2.02, 0.28), (0.05, 0.08, 5.1), 0)
    h.paint(STEEL)
    for k in range(5):
        h.blk((0, 1.86, -2.2 + k * 1.24), (0.9, 0.1, 0.16), 0.01)
    # Launching arm and foot in front.
    for s in (-1, 1):
        h.paint(YELLOW).tube((s * 0.28, 1.35, -1.2), (s * 0.28, 1.5, 3.2), 0.09, 6)
    h.paint(SHADE, CAMO).tap((0, 0.35, 3.42), (2.9, 0.16), (2.9, 0.12), 0.55, 0.0, 0.03)
    aerial(h, -1.45, 1.05, -3.0)
    return (0, 0, 0)


def recovery_vehicle(h, _t):
    """No turret: a cab to one side and a crane lying over the deck."""
    L = 6.8
    tracks(h, L, 3.5, 0.62, 7, 0.6, 1.02)
    hull(h, L, 1.15, 1.35, 1.5)
    foot = [(-1.3, 2.05), (0.15, 2.05), (0.3, 1.4), (0.3, -0.25), (-1.3, -0.25), (-1.42, 1.4)]
    roof = [(-1.05, 1.6), (0.0, 1.6), (0.1, 1.2), (0.1, -0.1), (-1.1, -0.1), (-1.15, 1.2)]
    h.paint(LIGHT, CAMO).plan([(1.3, foot), (1.55, foot), (2.15, roof)], 0.04)
    mark(h, (-0.52, 2.15, 0.3), 1.05, 0.7)
    hatch(h, -0.55, 2.17, 1.0, 0.3, 5, 0.1)
    for x in (-0.95, -0.2):
        h.paint(GLASS).tap((x, 1.62, 1.98), (0.5, 0.12), (0.46, 0.12), 0.24, -0.16, 0)
    # Crane: turntable, two-part boom, ram, hook at the back.
    h.paint(STEEL_D).tube((0.85, 1.35, 1.7), (0.85, 1.55, 1.7), 0.42, 10)
    h.paint(YELLOW).blk((0.85, 1.78, 1.7), (0.55, 0.5, 0.75), 0.05)
    h.paint(YELLOW).blk((0.85, 2.02, -0.1), (0.34, 0.34, 3.4), 0.03)
    h.paint(rgb("c4941c")).blk((0.85, 2.02, -2.3), (0.24, 0.24, 1.3), 0.02)
    h.paint(STEEL_L).tube((0.85, 1.6, 1.3), (0.85, 1.86, 0.1), 0.07, 6)
    h.paint(STEEL_D).tube((0.85, 1.9, -2.9), (0.85, 1.5, -2.9), 0.03, 4)
    h.paint(RED).blk((0.85, 1.46, -2.9), (0.16, 0.2, 0.12), 0.02)
    # Winch drum, spare wheels and tools on the back deck.
    h.paint(STEEL).tube((-0.95, 1.55, -1.0), (0.15, 1.55, -1.0), 0.26, 10)
    grille(h, -0.35, 1.37, -1.9, 1.2, 0.7, 4)
    if not h.far:
        for z in (-0.72, -1.28):
            for x in (-0.98, 0.18):
                h.paint(STEEL_D).blk((x, 1.5, (z - 1.0) / 2), (0.06, 0.4, 0.5), 0.01)
        for k in range(2):
            h.paint(RUBBER).tube((-0.75 + k * 0.72, 1.38, -2.8), (-0.75 + k * 0.72, 1.56, -2.8), 0.3, 10)
            h.paint(STEEL).tube((-0.75 + k * 0.72, 1.56, -2.8), (-0.75 + k * 0.72, 1.58, -2.8), 0.12, 6)
        toolbox(h, -1.44, 1.04, -0.9, 0.44, 0.3, 1.1)
    h.paint(STEEL).tap((0, 0.3, 3.42), (3.3, 0.14), (3.3, 0.18), 0.82, 0.02, 0.03)       # blade
    for s in (-1, 1):
        h.paint(STEEL_D).tube((s * 0.9, 0.7, 2.9), (s * 0.9, 0.75, 3.4), 0.08, 6)
    aerial(h, -1.0, 2.1, 0.0)
    return (0, 0, 0)


def supply_truck(h, _t):
    tyres(h, (-2.35, -1.25, 1.95), 2.6, 0.5, 0.34)
    h.paint(DEEP, CAMO).blk((0, 0.78, -0.1), (1.0, 0.28, 5.7), 0.02)
    cab(h, 1.2, 3.0, 2.35, 0.6, 2.08, 2.05, 0.8)
    for s in (-1, 1):
        h.paint(STEEL).tube((s * 0.98, 0.72, -0.3), (s * 0.98, 0.72, 0.5), 0.22, 8)
        # Dropsides of the bed.
        h.paint(BODY, CAMO).blk((s * 1.15, 1.2, -0.95), (0.08, 0.42, 4.1), 0.015)
        if not h.far:
            for k in range(5):
                h.paint(SHADE, CAMO).blk((s * 1.2, 1.2, -2.8 + k * 0.92), (0.05, 0.42, 0.07), 0)
    h.paint(SHADE, CAMO).blk((0, 1.0, -0.95), (2.35, 0.12, 4.1), 0.01)
    # Canvas over hoops, sagging between them; open at the back on crates.
    hoops = 5 if not h.far else 2
    z0, z1 = -2.65, 1.02
    arch = [(-1.1, 1.38), (-1.06, 1.95), (-0.62, 2.3), (0.62, 2.3), (1.06, 1.95), (1.1, 1.38)]
    rings = []
    for k in range(2 * hoops - 1):
        z = z0 + (z1 - z0) * k / (2 * hoops - 2)
        sag = 0.965 if k % 2 else 1.0
        rings.append([(x * sag, 1.38 + (y - 1.38) * sag, z) for x, y in arch])
    h.paint(CANVAS_L).solid(rings)
    if not h.far:
        for k in range(hoops):
            z = z0 + (z1 - z0) * k / (hoops - 1)
            for (xa, ya), (xb, yb) in zip(arch, arch[1:]):
                h.paint(CANVAS_D).tube((xa, ya + 0.01, z), (xb, yb + 0.01, z), 0.03, 4)
    mark(h, (0, 2.3, -0.82), 1.0, 0.95)
    for x, w, c in ((-0.6, 0.7, WOOD), (0.25, 0.8, OLIVE)):
        h.paint(c).blk((x, 1.35, -2.78), (w, 0.5, 0.4), 0.02)
    aerial(h, 0.9, 2.05, 1.35)
    return (0, 0, 0)


CARS = {f.__name__: f for f in (light_tank, tank, heavy_tank, breakthrough_tank, tank_destroyer, apc, ifv, scout_car, spg, mortar, mrl,
                                aa_vehicle, bridge_layer, recovery_vehicle, supply_truck)}


def cars(far):
    out = []
    for name, build in CARS.items():
        h, t = Unit(name + "_hull", far), Unit(name + "_turret", far)
        mount = build(h, t)
        out.append(h)
        if t.f:
            t.mount = mount
            out.append(t)
    return out


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    models = []
    for far in (False, True):
        models += [man(k, p, far) for k in KINDS for p in POSES] + cars(far)
    obs = [m.make() for m in models]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    for o in obs:
        print("MODEL %-26s %5d tris" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
