"""Builds the detailed vehicles the 3D view shows close up and writes
art/models/cars.glb, which UnitModels looks them up in.

    blender -b --factory-startup -P tools/blender/make_cars.py [-- preview.png]

They have the size, outline, mount and paints of their namesakes in
units.glb (make_units.py), so one can take the other's place when the camera
comes near; vehicles that are not here keep that model at every distance.

  <type>_hull, <type>_turret  the turret node stands at its mount on the hull
  <type>_gun, _mg, _mg_end    empty nodes, in the turret's space: the muzzle of
                              the main gun, and the roof gun's pivot and muzzle

Face corners carry what make_units.py says, and more kinds of moving parts in
UV.y, all on the turret:
  9   slides back when the gun fires; UV2: how far (z, y)
  10  hatch lid; UV2: its hinge (z, y), it opens to the back
  11  a man in a hatch, sinks through it when it shuts
  12  turns on its own pivot (UV.x, UV2.x are its x and z; plain paint only)
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
import bpy
from mathutils import Vector
from make_scenery import ROOT, P, preview, rgb
from make_units import (BLACK, BODY, CAMO, CANVAS, CANVAS_D, CANVAS_L, DEEP, GLASS, GUN, LENS, LIGHT, OLIVE, PLAIN, RED, ROAD_WHEEL, RUBBER, SHADE,
                        SHOE, SIDE, SKIN, STEEL, STEEL_D, STEEL_L, TREAD, WEBBING, WHITE, WOOD, YELLOW, LINK, PITCH, Unit, mark)

OUT = ROOT / "art" / "models" / "cars.glb"
RECOIL, LID, CREW, PIVOT = 9, 10, 11, 12
SINK = 0.95  # how deep a man goes; vehicle_model.gdshader has it too
MUD, MUD_D = rgb("7d6a4c"), rgb("5d4e39")
RUSTY = rgb("6b4a38")


class Car(Unit):
    def make(self):
        """The object, round where it is not sharp."""
        ob = super().make()
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle() < math.radians(38)
        bm.to_mesh(ob.data)
        bm.free()
        return ob

    def slab(self, x0, x1, y0, y1, z0, z1, bevel=0.0):
        return self.blk(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)), bevel)

    def rod(self, pts, r, n=5):
        """Bar or cable through `pts`."""
        for a, b in zip(pts, pts[1:]):
            self.tube(a, b, r, n)
        return self

    def ring(self, at, r, thick, n=16, h=0.03):
        """Flat ring lying at `at`."""
        x, y, z = at
        bands = [(r, y), (r, y + h), (r - thick, y + h), (r - thick, y)]
        for k in range(n):
            a, b = math.tau * k / n, math.tau * (k + 1) / n
            for (r0, y0), (r1, y1) in zip(bands, bands[1:]):
                self.face([(x + r0 * math.cos(b), y0, z + r0 * math.sin(b)), (x + r0 * math.cos(a), y0, z + r0 * math.sin(a)),
                           (x + r1 * math.cos(a), y1, z + r1 * math.sin(a)), (x + r1 * math.cos(b), y1, z + r1 * math.sin(b))],
                          self.col, self.mask, self.swing, 0.0)
        return self

    def bolts(self, spots, r=0.022, h=0.016):
        for x, y, z in spots:
            self.tap((x, y, z), (r * 2, r * 2), (r * 1.3, r * 1.3), h, 0, 0)
        return self

    def pivot(self, x, z):
        """What is added next turns round here."""
        self.moving(PIVOT, 1, z, 0.0)
        self.turns = (x, len(self.f))
        return self

    def still(self):
        """Ends a moving part."""
        if self.swing == PIVOT:
            x, first = self.turns
            self.f[first:] = [(f[0], f[1], x, f[3]) for f in self.f[first:]]
        return self.moving()


# --- Running gear ------------------------------------------------------------

def track_run(m, length, width, track_w, wheels, r=0.32):
    """Both tracks: links that run, road wheels with rubber rims, a toothed
    sprocket behind and an idler in front. Every wheel looks the same after
    half a turn, as the shader's cycle wants."""
    l = length / 2
    edge = [(-l + 0.02, 0.62), (-l + 0.14, 0.34), (-l + 0.55, 0.0), (l - 0.7, 0.0), (l - 0.16, 0.38), (l - 0.02, 0.66), (l - 0.16, 0.9), (-l + 0.16, 0.88)]
    inner = [(z * 0.975, 0.05 + y * 0.9) for z, y in edge]
    runs = [(Vector(a), Vector(b), (Vector(b) - Vector(a)).length) for a, b in zip(edge, edge[1:] + edge[:1])]
    belt = sum(d for _, _, d in runs)
    shoes = round(belt / PITCH)
    spots = []
    for k in range(shoes):
        on = belt * (k + 0.5) / shoes
        for a, b, d in runs:
            if on <= d:
                spots.append((a + (b - a) * on / d, (b - a).normalized()))
                break
            on -= d
    for s in (-1, 1):
        mid, outer = s * (width / 2 - track_w / 2), s * width / 2
        # The belt: a dark band, open in the middle behind the wheels.
        m.paint(RUBBER).prof(inner, *sorted((outer - s * 0.16, outer - s * (track_w - 0.02))), bevel=0)
        for k, (at, way) in enumerate(spots):
            if at.y > 0.8 and abs(at.x) < l - 0.55:
                continue  # under the guard
            to = spots[k - 1][0] - at
            m.moving(LINK, s, to.x, to.y)
            tilt = math.degrees(math.atan2(-way.y, way.x))
            m.at(mid, at.y, at.x, pitch=tilt)
            m.paint(SHOE).blk((0, 0, 0), (track_w, 0.075, 0.33), 0)
            m.paint(TREAD)
            for e in (-1, 1):
                m.blk((e * track_w * 0.24, -0.05, 0), (track_w * 0.4, 0.05, 0.2), 0)
            m.paint(STEEL_D).blk((s * track_w * 0.5, 0.01, PITCH / 2), (0.05, 0.07, 0.12), 0)
            m.at()
        for k in range(wheels):
            z = -l + 0.72 + (length - 1.6) * k / (wheels - 1)
            m.moving(ROAD_WHEEL, s, z, r)
            m.paint(RUBBER).tube((outer - s * 0.2, r, z), (outer - s * 0.02, r, z), r, 16)
            m.paint(SHADE, CAMO).tube((outer - s * 0.1, r, z), (outer - s * 0.005, r, z), r * 0.78, 14, r * 0.7)
            m.paint(DEEP, CAMO).tube((outer - s * 0.02, r, z), (outer + s * 0.002, r, z), r * 0.5, 10)
            m.paint(STEEL).tube((outer - s * 0.02, r, z), (outer + s * 0.035, r, z), r * 0.24, 8, r * 0.18)
            m.paint(STEEL_L)
            for b in range(6):
                a = math.tau * b / 6
                m.blk((outer - s * 0.0, r + math.cos(a) * r * 0.6, z + math.sin(a) * r * 0.6), (0.03, 0.04, 0.04), 0)
        # Sprocket: a crown of teeth on a drum.
        z, y = -l + 0.42, 0.6
        m.moving(ROAD_WHEEL, s, z, y)
        crown = [(y + math.cos(math.tau * k / 24) * (0.33 if k % 2 else 0.26), z + math.sin(math.tau * k / 24) * (0.33 if k % 2 else 0.26)) for k in range(24)]
        m.paint(STEEL).solid([[(x, a, b) for a, b in crown] for x in (outer - s * 0.09, outer - s * 0.02)])
        m.paint(SHADE, CAMO).tube((outer - s * 0.04, y, z), (outer + s * 0.01, y, z), 0.18, 12, 0.15)
        m.paint(STEEL_L)
        for b in range(4):
            a = math.tau * b / 4
            m.blk((outer + s * 0.008, y + math.cos(a) * 0.1, z + math.sin(a) * 0.1), (0.03, 0.035, 0.035), 0)
        # Idler with four spokes.
        z = l - 0.42
        m.moving(ROAD_WHEEL, s, z, y)
        m.paint(STEEL_D).tube((outer - s * 0.12, y, z), (outer - s * 0.02, y, z), 0.25, 14)
        m.paint(SHADE, CAMO)
        m.blk((outer - s * 0.01, y, z), (0.04, 0.4, 0.09), 0)
        m.blk((outer - s * 0.01, y, z), (0.042, 0.09, 0.4), 0)
        m.paint(STEEL).tube((outer - s * 0.02, y, z), (outer + s * 0.03, y, z), 0.07, 8)
        m.still()


# --- Things fixed to vehicles --------------------------------------------------

def periscope(m, x, y, z, turn=0.0, s=1.0):
    m.at(x, y, z, yaw=turn)
    m.paint(SHADE, CAMO).tap((0, 0, 0), (0.17 * s, 0.14 * s), (0.15 * s, 0.09 * s), 0.1 * s, -0.01, 0)
    m.paint(GLASS).blk((0, 0.055 * s, 0.062 * s), (0.12 * s, 0.05 * s, 0.03 * s), 0)
    m.at()


def louvre(m, x, y, z, w, l, slats):
    """Cooling grille: a frame round slanted slats."""
    m.paint(BLACK).blk((x, y, z), (w, 0.02, l), 0)
    m.paint(SHADE, CAMO)
    for s in (-1, 1):
        m.blk((x + s * w / 2, y + 0.02, z), (0.05, 0.06, l + 0.05), 0)
        m.blk((x, y + 0.02, z + s * l / 2), (w, 0.06, 0.05), 0)
    m.blk((x, y + 0.03, z), (0.04, 0.05, l), 0)
    for k in range(slats):
        at = z - l / 2 + l * (k + 0.5) / slats
        m.at(x, y + 0.025, at, pitch=28)
        m.paint(BODY if k % 2 else SHADE, CAMO).blk((0, 0, 0), (w - 0.04, 0.014, l / slats * 0.72), 0)
    m.at()


def big_fan(m, x, y, z, r):
    m.paint(BLACK).tube((x, y - 0.03, z), (x, y + 0.005, z), r * 0.95, 18)
    m.paint(SHADE, CAMO).ring((x, y - 0.01, z), r, r * 0.13, 20, 0.07)
    m.paint(STEEL_D)
    for k in range(7):
        a = math.tau * k / 7
        m.at(x, y + 0.012, z, yaw=math.degrees(a))
        m.solid([[(-0.03, 0.0, 0.08), (0.05, 0.02, 0.08), (0.05, 0.03, 0.08), (-0.03, 0.01, 0.08)],
                 [(-0.09, 0.0, r * 0.84), (0.09, 0.02, r * 0.84), (0.09, 0.03, r * 0.84), (-0.09, 0.01, r * 0.84)]])
    m.at()
    m.paint(STEEL).tube((x, y, z), (x, y + 0.06, z), r * 0.17, 8, r * 0.12)
    for q in (0.42, 0.68):   # guard over it
        m.paint(STEEL_L).ring((x, y + 0.055, z), r * q, 0.018, 16, 0.012)
    for k in range(4):
        a = math.tau * (k + 0.5) / 8
        d = Vector((math.cos(a), 0, math.sin(a))) * r * 0.9
        m.tube(Vector((x, y + 0.06, z)) - d, Vector((x, y + 0.06, z)) + d, 0.01, 4)


def cable(m, pts, r=0.028):
    """Tow cable with an eye at both ends."""
    m.paint(STEEL_D).rod(pts, r, 6)
    for a, b in ((pts[0], pts[1]), (pts[-1], pts[-2])):
        d = (Vector(a) - Vector(b)).normalized() * 0.12
        m.paint(STEEL).tube(a, Vector(a) + d, r * 1.9, 6)
        m.ring(tuple(Vector(a) + d * 1.8 - Vector((0, 0.02, 0))), 0.075, 0.035, 8, 0.045)


def jerrycan(m, x, y, z, yaw=0.0, col=OLIVE):
    m.at(x, y, z, yaw=yaw)
    m.paint(col).blk((0, 0.2, 0), (0.15, 0.4, 0.3), 0.025)
    m.paint(DEEP, CAMO)
    for s in (-1, 1):
        m.at(x, y + 0.2, z, yaw=yaw, pitch=s * 38)
        m.blk((0, 0, 0), (0.158, 0.03, 0.36), 0)
    m.at(x, y, z, yaw=yaw)
    m.paint(col).blk((0, 0.44, 0.02), (0.1, 0.03, 0.2), 0)
    m.paint(STEEL).tube((0, 0.4, -0.1), (0, 0.45, -0.12), 0.035, 6)
    m.at()


def straps(m, x, y, z, w, h, n=2):
    """Bands round something lying across, `w` long and `h` thick."""
    for k in range(n):
        t = x - w / 2 + w * (k + 0.5) / n
        m.paint(WEBBING).tube((t - 0.022, y, z), (t + 0.022, y, z), h * 1.06, 10)


def bedroll(m, x, y, z, w, r, col):
    m.paint(col).tube((x - w / 2, y, z), (x + w / 2, y, z), r, 12, bevel=0.02)
    m.paint(DEEP, CAMO)
    for s in (-1, 1):
        m.tube((x + s * w / 2, y, z), (x + s * (w / 2 + 0.006), y, z), r * 0.6, 8)
    straps(m, x, y, z, w, r)


def mast(m, x, y, z, h):
    m.paint(STEEL_D).tube((x, y, z), (x, y + 0.05, z), 0.085, 8)
    m.paint(BLACK).tube((x, y + 0.05, z), (x, y + 0.2, z), 0.05, 7, 0.03)
    m.paint(STEEL_D).tube((x, y + 0.18, z), (x, y + h * 0.55, z - 0.05 * h), 0.02, 4, 0.016)
    m.tube((x, y + h * 0.55, z - 0.05 * h), (x, y + h, z - 0.14 * h), 0.015, 3, 0.008)


def dischargers(m, x, y, z, s):
    """Eight smoke pots in two rows on a bracket, fanned outwards."""
    m.paint(SHADE, CAMO).blk((x + s * 0.03, y + 0.03, z + 0.3), (0.06, 0.22, 0.78), 0)
    for row in range(2):
        for k in range(4):
            a = Vector((x + s * 0.05, y - 0.02 + row * 0.13, z + 0.05 + 0.17 * k))
            d = Vector((s * (0.95 - 0.17 * k), 0.55, 0.25 + 0.2 * k)).normalized()
            m.paint(STEEL_D).tube(a, a + d * 0.2, 0.052, 7)
            m.paint(BLACK).tube(a + d * 0.2, a + d * 0.205, 0.04, 6)


def commander(m, x, y, z):
    """The commander out to his chest, hands on the rim."""
    m.moving(CREW)
    m.paint(BODY, CAMO).solid([[(x + a * k, h + y, z + b * k) for a, b in ((-0.2, -0.13), (0.2, -0.13), (0.25, 0.0), (0.2, 0.13), (-0.2, 0.13), (-0.25, 0.0))]
                               for h, k in ((-0.1, 0.9), (0.2, 1.0), (0.36, 0.95), (0.42, 0.45))], 0.02)
    m.paint(CANVAS).blk((x, y + 0.2, z + 0.13), (0.3, 0.26, 0.05), 0.015)
    m.paint(SKIN).tube((x, y + 0.4, z), (x, y + 0.48, z), 0.06, 7)
    m.dome((x, y + 0.52, z + 0.015), 0.1, 0.1, 0.12, 10, 3)
    m.tube((x, y + 0.45, z + 0.02), (x, y + 0.53, z + 0.015), 0.07, 8, 0.1)
    m.paint(LIGHT, SIDE).dome((x, y + 0.54, z), 0.135, 0.13, 0.15, 12, 4)         # helmet
    m.paint(STEEL_D).blk((x, y + 0.6, z + 0.13), (0.2, 0.06, 0.05), 0.01)          # goggles up
    m.paint(LENS).blk((x, y + 0.6, z + 0.158), (0.16, 0.04, 0.012), 0)
    for s in (-1, 1):
        m.paint(BLACK).tube((x + s * 0.1, y + 0.53, z), (x + s * 0.155, y + 0.53, z), 0.055, 8)
        shoulder, elbow, hand = Vector((x + s * 0.23, y + 0.31, z)), Vector((x + s * 0.34, y + 0.12, z + 0.1)), Vector((x + s * 0.2, y + 0.1, z + 0.32))
        m.paint(BODY, CAMO).tube(shoulder, elbow, 0.07, 8, 0.06).tube(elbow, hand, 0.06, 8, 0.045)
        m.paint(rgb("45403a")).blk(tuple(hand), (0.08, 0.06, 0.1), 0.015)
    m.paint(BLACK).tube((x + 0.12, y + 0.5, z + 0.03), (x + 0.04, y + 0.47, z + 0.13), 0.01, 4)
    m.still()


def lid(m, x, y, z, r):
    """Hatch lid, hinged behind."""
    m.moving(LID, 1, z - r, y)
    m.paint(BODY, CAMO).tube((x, y, z), (x, y + 0.05, z), r, 16, r * 0.93)
    m.paint(SHADE, CAMO).tube((x, y + 0.05, z), (x, y + 0.075, z), r * 0.62, 12)
    m.paint(CANVAS_D).tube((x, y - 0.025, z), (x, y, z), r * 0.8, 10)               # padding
    m.paint(STEEL).blk((x, y + 0.09, z), (r * 0.5, 0.03, 0.035), 0)
    for s in (-1, 1):
        m.paint(STEEL_D).blk((x + s * r * 0.4, y + 0.02, z - r), (0.07, 0.07, 0.12), 0)
    m.still()


# --- Vehicles --------------------------------------------------------------------

def tank(h, t):
    L, W, TW = 6.8, 3.6, 0.62
    track_run(h, L, W, TW, 7)
    # -- hull --
    h.paint(MUD_D, -0.35).prof([(-3.3, 0.5), (2.8, 0.36), (3.05, 0.56), (3.05, 0.74), (-3.36, 0.8)], -1.18, 1.18, 0)
    h.paint(BODY, CAMO).prof([(-3.36, 0.78), (3.1, 0.6), (3.34, 0.8), (1.75, 1.36), (-0.9, 1.36), (-1.1, 1.42), (-3.2, 1.42), (-3.38, 1.1)], -1.2, 1.2, 0.03)
    h.paint(BLACK).tube((0, 1.36, -0.1), (0, 1.366, -0.1), 1.05, 24)              # seen when the turret is gone
    h.paint(STEEL_D).ring((0, 1.355, -0.1), 1.14, 0.1, 24, 0.03)
    slope = lambda z: 1.36 + (z - 1.75) * (0.8 - 1.36) / (3.34 - 1.75)
    tilt = math.degrees(math.atan2(0.56, 1.59))
    h.at(0, slope(2.62) + 0.02, 2.62, pitch=tilt)              # second plate on the glacis
    h.paint(LIGHT, CAMO).blk((0, 0, -0.1), (2.1, 0.05, 0.95), 0.015)
    h.paint(DEEP, CAMO)
    for x in (-0.36, 0.36):
        h.blk((x, 0.026, -0.1), (0.02, 0.006, 0.93), 0)
    h.paint(SHADE, CAMO).bolts([(x, 0.024, z) for x in (-0.98, -0.44, 0.44, 0.98) for z in (-0.5, -0.1, 0.3)], 0.03, 0.02)
    for x in (-0.66, -0.4, -0.14, 0.14, 0.4, 0.66):            # spare links
        h.paint(SHOE).blk((x, 0.075, 0.44), (0.23, 0.08, 0.3), 0)
        h.paint(TREAD)
        for e in (-1, 1):
            h.blk((x + e * 0.055, 0.12, 0.44), (0.085, 0.03, 0.18), 0)
    h.paint(STEEL_D).blk((0, 0.1, 0.44), (1.62, 0.035, 0.04), 0)
    h.at()
    h.paint(SHADE, CAMO).blk((0, slope(2.02) + 0.05, 2.02), (2.2, 0.1, 0.04), 0)     # splash board
    # Driver: hatch, three periscopes.
    h.paint(SHADE, CAMO).tube((0, 1.34, 1.42), (0, 1.39, 1.42), 0.33, 16)
    h.paint(BODY, CAMO).tube((0, 1.39, 1.42), (0, 1.43, 1.42), 0.28, 16, 0.25)
    h.paint(STEEL).blk((0, 1.44, 1.34), (0.16, 0.025, 0.035), 0)
    for x, a in ((-0.24, 28), (0, 0), (0.24, -28)):
        periscope(h, x, 1.34 if x else 1.33, 1.78 - abs(x) * 0.25, -a)
    # Lamps behind guards, tow hooks, number plate.
    for s in (-1, 1):
        x, y, z = s * 0.98, slope(2.72) + 0.13, 2.72
        h.paint(SHADE, CAMO).tube((x, y, z - 0.1), (x, y, z + 0.05), 0.1, 12)
        h.paint(rgb("e2dcba")).tube((x, y, z + 0.05), (x, y, z + 0.065), 0.08, 10)
        h.paint(BLACK).blk((x - s * 0.2, y - 0.03, z), (0.1, 0.09, 0.1), 0)
        h.paint(STEEL_D).rod([(x - 0.15, y - 0.13, z + 0.12), (x - 0.15, y + 0.13, z + 0.1), (x + 0.15, y + 0.13, z + 0.1), (x + 0.15, y - 0.13, z + 0.12)], 0.013, 4)
        for z, y in ((3.3, 0.74), (-3.42, 0.72)):
            h.paint(STEEL).blk((s * 0.82, y, z), (0.05, 0.16, 0.16), 0.01).blk((s * 0.98, y, z), (0.05, 0.16, 0.16), 0.01)
            h.paint(STEEL_D).tube((s * 0.76, y, z + 0.02 * (1 if z > 0 else -1)), (s * 1.04, y, z), 0.028, 6)
    h.paint(WHITE).blk((0.0, 0.72, 3.235), (0.42, 0.12, 0.02), 0)
    # -- engine deck --
    h.paint(DEEP, CAMO)
    for z in (-1.13, -2.03, -3.02):
        h.blk((0, 1.421, z), (2.34, 0.008, 0.022), 0)
    h.blk((0, 1.421, -2.55), (0.022, 0.008, 0.95), 0)
    for x in (-0.6, 0.6):
        louvre(h, x, 1.43, -1.58, 1.0, 0.72, 9)
        big_fan(h, x, 1.435, -2.52, 0.43)
    h.paint(SHADE, CAMO).bolts([(x, 1.42, z) for x in (-1.12, 1.12) for z in (-1.25, -1.55, -1.85, -2.2, -2.55, -2.9)], 0.028, 0.02)
    for s in (-1, 1):
        h.paint(SHADE, CAMO).tube((s * 0.98, 1.36, -0.55), (s * 0.98, 1.4, -0.55), 0.11, 10)    # filler caps
        h.paint(STEEL).blk((s * 0.98, 1.41, -0.55), (0.13, 0.02, 0.03), 0)
        for z in (1.1, -3.05):                                                                # lifting eyes
            h.paint(STEEL).blk((s * 1.08, 1.4 if z > 0 else 1.46, z), (0.04, 0.1, 0.12), 0)
    cable(h, [(1.12, 1.42, 1.2), (1.13, 1.42, 0.2), (1.12, 1.43, -0.75), (1.06, 1.46, -1.02), (0.98, 1.47, -1.1)])
    cable(h, [(-1.12, 1.42, 1.2), (-1.13, 1.42, 0.2), (-1.12, 1.43, -0.75), (-1.06, 1.46, -1.02), (-0.98, 1.47, -1.1)])
    # Back plate: exhaust louvres, tail lamps, ladder step, telephone box.
    for s in (-1, 1):
        h.paint(BLACK).blk((s * 0.72, 1.17, -3.36), (0.72, 0.26, 0.05), 0)
        h.paint(RUSTY)
        for k in range(5):
            h.at(s * 0.72, 1.07 + 0.05 * k, -3.385, pitch=-30)
            h.blk((0, 0, 0), (0.7, 0.012, 0.06), 0)
        h.at()
        h.paint(SHADE, CAMO).blk((s * 1.13, 1.17, -3.38), (0.06, 0.32, 0.1), 0)
        h.paint(RED).blk((s * 1.08, 0.94, -3.4), (0.1, 0.07, 0.05), 0)
    h.paint(SHADE, CAMO).blk((0, 1.02, -3.4), (0.3, 0.3, 0.12), 0.015)
    h.paint(WHITE).blk((0, 1.05, -3.465), (0.16, 0.16, 0.01), 0)
    # -- track guards, stowage, skirts --
    for s in (-1, 1):
        mid, outer = s * (W / 2 - TW / 2), s * W / 2
        h.paint(SHADE, CAMO).slab(mid - 0.34, mid + 0.34, 0.985, 1.05, -3.27, 2.6, 0.012)
        h.at(mid, 1.02, 2.6, pitch=24)                            # mudguard sloping down in front
        h.paint(SHADE, CAMO).blk((0, 0, 0.26), (0.66, 0.045, 0.55), 0.01)
        h.paint(DEEP, CAMO).blk((0, 0.026, 0.26), (0.03, 0.012, 0.5), 0)
        h.at()
        h.paint(RUBBER).blk((mid, 0.72, 3.1), (0.6, 0.22, 0.025), 0)
        h.paint(RUBBER).blk((mid, 0.82, -3.3), (0.6, 0.36, 0.025), 0)
        mark(h, (mid + s * 0.01, 1.05, -L * 0.3), TW + 0.02, L * 0.26)
        # Heavy front skirt plates, then rubber ones; hinges over them.
        for k in range(3):
            z = 2.62 - 0.92 * k
            h.paint(BODY if k % 2 else LIGHT, CAMO).tap((outer + s * 0.05, 0.42, z - 0.44), (0.09, 0.86), (0.07, 0.86), 0.62, 0, 0.018)
            h.paint(DEEP, CAMO).blk((outer + s * 0.1, 0.73, z - 0.44), (0.012, 0.02, 0.8), 0)
            h.paint(STEEL_D)
            for q in (-0.28, 0.28):
                for y in (0.55, 0.92):
                    h.blk((outer + s * 0.1, y, z - 0.44 + q), (0.03, 0.05, 0.05), 0)
        for k in range(4):
            z = -0.2 - 0.76 * k
            h.paint(rgb('6e6c5c') if k % 2 else rgb('626152'), -0.3).blk((outer + s * 0.03, 0.8, z - 0.34), (0.03, 0.46, 0.72), 0)
            h.paint(STEEL_D).blk((outer + s * 0.045, 0.97, z - 0.34), (0.03, 0.05, 0.6), 0)
        h.paint(SHADE, CAMO)
        for k in range(8):
            h.blk((outer + s * 0.01, 1.055, 2.3 - 0.74 * k), (0.1, 0.03, 0.1), 0)
        # Boxes with lids and catches on the guard.
        for z, lz, y in ((1.7, 0.95, 0.2), (0.62, 1.0, 0.24), (-0.42, 0.9, 0.2)):
            h.paint(BODY, CAMO).blk((mid, 1.05 + y / 2, z), (0.5, y, lz), 0.018)
            h.paint(LIGHT, CAMO).blk((mid, 1.055 + y, z), (0.52, 0.03, lz + 0.02), 0.008)
            h.paint(STEEL)
            for q in (-0.28, 0.28):
                h.blk((mid + s * 0.262, 1.02 + y, z + q * lz), (0.02, 0.09, 0.05), 0)
    # Tools on the left guard's boxes: shovel, axe, crowbar; jack block right.
    x = 1.49
    h.paint(WOOD).tube((x - 0.12, 1.32, 1.05), (x - 0.12, 1.32, 0.35), 0.022, 6)
    h.paint(STEEL).tap((x - 0.12, 1.305, 0.24), (0.17, 0.24), (0.15, 0.2), 0.02, 0, 0)
    h.paint(WOOD).tube((x + 0.05, 1.32, 1.02), (x + 0.05, 1.32, 0.3), 0.02, 6)
    h.paint(STEEL).blk((x + 0.05, 1.325, 0.3), (0.2, 0.03, 0.09), 0.005)
    h.paint(RED).blk((x + 0.13, 1.326, 0.3), (0.03, 0.032, 0.1), 0)
    h.paint(STEEL_D).tube((x + 0.17, 1.32, 1.05), (x + 0.17, 1.32, 0.18), 0.016, 5)
    h.paint(WOOD).blk((-x, 1.36, 0.62), (0.34, 0.1, 0.34), 0.012)
    h.paint(STEEL_D).blk((-x, 1.36, 0.62), (0.36, 0.11, 0.04), 0).tube((-x, 1.3, -0.05), (-x, 1.3, -0.75), 0.05, 8)

    # -- turret --
    foot = [(-0.55, 1.35), (0.55, 1.35), (1.2, 0.5), (1.22, -1.35), (-1.22, -1.35), (-1.2, 0.5)]
    waist = [(-0.58, 1.42), (0.58, 1.42), (1.26, 0.5), (1.28, -1.48), (-1.28, -1.48), (-1.26, 0.5)]
    roof = [(-0.5, 0.75), (0.5, 0.75), (1.0, 0.35), (1.0, -1.4), (-1.0, -1.4), (-1.0, 0.35)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.18, 24)
    t.paint(BODY, CAMO).plan([(0.04, foot), (0.26, waist), (0.74, roof)], 0.02)
    for s in (-1, 1):
        # Add-on wedge on the cheek, in two blocks with a gap behind.
        out = [(0.6, 1.62), (1.38, 0.58), (1.24, 0.46), (0.56, 1.36)]
        top = [(0.56, 0.98), (1.13, 0.42), (1.06, 0.36), (0.54, 0.86)]
        for f0, f1, c in ((0.0, 0.485, LIGHT), (0.515, 1.0, BODY)):
            def cut(p, a=f0, b=f1):
                (x0, z0), (x1, z1), (x2, z2), (x3, z3) = p
                return [(x0 + (x1 - x0) * a, z0 + (z1 - z0) * a), (x0 + (x1 - x0) * b, z0 + (z1 - z0) * b),
                        (x3 + (x2 - x3) * b, z3 + (z2 - z3) * b), (x3 + (x2 - x3) * a, z3 + (z2 - z3) * a)]
            t.paint(c, CAMO).plan([(y, [(s * x, z) for x, z in cut(p)]) for y, p in ((0.1, [(a * 0.94, b * 0.94) for a, b in out]), (0.3, out), (0.72, top))], 0.02)
        # Plates and boxes along the side.
        for k in range(2):
            z = -0.02 - 0.62 * k
            t.paint(LIGHT if k else BODY, CAMO).tap((s * 1.3, 0.14, z), (0.14, 0.58), (0.1, 0.58), 0.46, 0, 0.015)
        t.paint(BODY, CAMO).blk((s * 1.33, 0.36, -1.14), (0.22, 0.4, 0.5), 0.02)
        t.paint(DEEP, CAMO).blk((s * 1.33, 0.565, -1.14), (0.2, 0.012, 0.03), 0)
        t.paint(STEEL).blk((s * 1.45, 0.46, -1.14), (0.02, 0.08, 0.06), 0)
        dischargers(t, s * 1.36, 0.5, -0.5, s)
        mast(t, s * 0.9, 0.74, -1.28, 1.6)
        t.paint(STEEL).blk((s * 0.82, 0.78, 0.36), (0.04, 0.1, 0.12), 0)
    # Roof: panels that blow out, side's colour, seams, bolts.
    mark(t, (0, 0.74, -0.72), 1.9, 1.15)
    t.paint(DEEP, CAMO)
    for x in (-0.32, 0.32):
        t.blk((x, 0.79, -1.12), (0.02, 0.012, 0.36), 0)
    t.blk((0, 0.79, -0.94), (0.66, 0.012, 0.02), 0)
    t.paint(STEEL_D).bolts([(x, 0.785, z) for x in (-0.26, 0.0, 0.26) for z in (-1.02, -1.24)], 0.026, 0.02)
    # Commander's cupola with eight periscopes, its lid and the man himself.
    cx, cz = 0.48, -0.42
    t.paint(SHADE, CAMO).ring((cx, 0.74, cz), 0.44, 0.14, 24, 0.13)
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        periscope(t, cx + math.sin(a) * 0.385, 0.84, cz + math.cos(a) * 0.385, math.degrees(a), 0.85)
    t.paint(BLACK).tube((cx, 0.74, cz), (cx, 0.785, cz), 0.3, 16)
    lid(t, cx, 0.88, cz, 0.31)
    commander(t, cx, 0.8, cz)
    # Loader's hatch and his gun on a ring mount.
    lx, lz = -0.5, -0.42
    t.paint(SHADE, CAMO).tube((lx, 0.74, lz), (lx, 0.82, lz), 0.36, 20, 0.35)
    t.paint(BODY, CAMO).tube((lx, 0.82, lz), (lx, 0.86, lz), 0.29, 16, 0.27)
    t.paint(STEEL).blk((lx, 0.875, lz - 0.08), (0.16, 0.025, 0.035), 0)
    t.paint(STEEL_D).ring((lx, 0.83, lz), 0.35, 0.05, 20, 0.05)
    mx, mz = -0.5, -0.02
    t.paint(STEEL_D).tube((mx, 0.8, mz), (mx, 0.95, mz), 0.05, 8)
    t.pivot(mx, mz)
    t.paint(STEEL).blk((mx, 0.98, mz), (0.13, 0.08, 0.12), 0.01)
    t.paint(GUN).blk((mx, 1.07, mz + 0.02), (0.1, 0.13, 0.5), 0.012).blk((mx, 1.145, mz - 0.04), (0.11, 0.03, 0.26), 0)
    t.paint(STEEL).tube((mx, 1.08, mz + 0.25), (mx, 1.08, mz + 0.95), 0.026, 8)
    t.paint(GUN).tube((mx, 1.08, mz + 0.26), (mx, 1.08, mz + 0.55), 0.042, 8)
    t.paint(STEEL_D).tube((mx, 1.08, mz + 0.9), (mx, 1.08, mz + 1.02), 0.036, 8, 0.044)
    t.paint(OLIVE).blk((mx + 0.16, 1.02, mz + 0.02), (0.16, 0.2, 0.26), 0.012)
    t.paint(YELLOW).blk((mx + 0.085, 1.12, mz + 0.04), (0.08, 0.025, 0.1), 0)
    t.paint(BLACK)
    for s in (-1, 1):
        t.tube((mx + s * 0.05, 1.04, mz - 0.24), (mx + s * 0.05, 1.12, mz - 0.34), 0.016, 5)
    t.blk((mx, 1.18, mz + 0.2), (0.02, 0.06, 0.03), 0)
    t.still()
    # Gunner's sight behind its doors; the commander's own turning sight.
    t.paint(BODY, CAMO).tap((0.52, 0.74, 0.34), (0.4, 0.46), (0.36, 0.4), 0.24, -0.02, 0.02)
    t.paint(BLACK).blk((0.52, 0.86, 0.565), (0.27, 0.16, 0.02), 0)
    t.paint(LENS).blk((0.46, 0.86, 0.575), (0.12, 0.12, 0.015), 0).blk((0.6, 0.86, 0.575), (0.07, 0.12, 0.015), 0)
    t.paint(SHADE, CAMO)
    for x in (0.36, 0.68):
        t.blk((x, 0.86, 0.62), (0.02, 0.17, 0.12), 0)
    t.paint(SHADE, CAMO).tube((0.02, 0.74, 0.3), (0.02, 0.84, 0.3), 0.17, 14)
    t.pivot(0.02, 0.3)
    t.paint(OLIVE).tube((0.02, 0.84, 0.3), (0.02, 1.1, 0.3), 0.145, 14, 0.135, bevel=0.012)
    t.paint(BLACK).blk((0.02, 0.99, 0.435), (0.16, 0.15, 0.03), 0)
    t.paint(LENS).blk((0.02, 0.99, 0.452), (0.12, 0.11, 0.01), 0)
    t.still()
    t.paint(STEEL).tube((0, 0.74, -1.34), (0, 1.12, -1.34), 0.018, 5).tube((0, 1.1, -1.34), (0, 1.2, -1.34), 0.045, 8)  # wind sensor
    # Rack behind: rails, and what the crew carries.
    y, z, w, d = 0.2, -1.78, 2.3, 0.55
    t.paint(STEEL_D).blk((0, y, z), (w, 0.03, d), 0)
    for k in range(3):
        q = y + 0.21 * k
        t.paint(STEEL).rod([(-w / 2, q, z + d / 2), (-w / 2, q, z - d / 2), (w / 2, q, z - d / 2), (w / 2, q, z + d / 2)], 0.02, 5)
    for k in range(9):
        x = -w / 2 + w * k / 8
        t.tube((x, y, z - d / 2), (x, y + 0.42, z - d / 2), 0.014, 4)
    bedroll(t, -0.62, y + 0.3, z - 0.1, 0.92, 0.15, CANVAS_L)
    bedroll(t, -0.62, y + 0.14, z + 0.13, 0.86, 0.12, CANVAS)
    t.paint(CANVAS_D).tap((0.08, y + 0.02, z), (0.42, 0.42), (0.34, 0.34), 0.38, 0, 0.05)
    t.paint(WEBBING).blk((0.08, y + 0.4, z), (0.05, 0.03, 0.36), 0).blk((0.08, y + 0.2, z - 0.2), (0.3, 0.04, 0.04), 0)
    t.paint(OLIVE).blk((0.5, y + 0.14, z), (0.32, 0.24, 0.36), 0.012).blk((0.5, y + 0.36, z), (0.3, 0.2, 0.34), 0.012)
    t.paint(YELLOW).blk((0.5, y + 0.465, z + 0.05), (0.2, 0.006, 0.05), 0)
    for k in range(2):
        jerrycan(t, 0.82 + 0.18 * k, y + 0.02, z, 0, OLIVE if k else CANVAS_D)
    # -- gun --
    t.paint(SHADE, CAMO).tap((0, 0.08, 1.24), (0.98, 0.5), (0.8, 0.36), 0.56, -0.05, 0.03)
    t.paint(BLACK).tube((-0.3, 0.42, 1.44), (-0.3, 0.42, 1.52), 0.035, 7)            # machine gun beside it
    t.moving(RECOIL, 1, -0.45, 0.0)
    a, b, r, n = Vector((0, 0.38, 1.4)), Vector((0, 0.38, 5.0)), 0.115, 14

    def on(q):
        return a.lerp(b, q)
    t.paint(BODY, CAMO).solid([[(x, y, z) for x, y in ((-0.3, 0.16), (0.3, 0.16), (0.34, 0.38), (0.3, 0.6), (-0.3, 0.6), (-0.34, 0.38))] for z in (1.4, 1.62)], 0.03)
    t.paint(CANVAS_D).tube((0, 0.38, 1.6), (0, 0.38, 1.76), 0.24, n, 0.18)            # dust cover
    t.paint(STEEL).tube(on(0), on(1), r * 0.92, n, r * 0.82)
    for q0, q1, r0, r1 in ((0.09, 0.29, 1.32, 1.28), (0.3, 0.485, 1.28, 1.24), (0.655, 0.8, 1.1, 1.07), (0.81, 0.94, 1.07, 1.03)):
        t.paint(BODY, CAMO).tube(on(q0), on(q1), r * r0, n, r * r1)                     # thermal sleeve
        t.paint(DEEP, CAMO).tube(on(q0 + 0.006), on(q0 + 0.016), r * r0 * 1.08, n).tube(on(q1 - 0.016), on(q1 - 0.006), r * r1 * 1.08, n)
    t.paint(SHADE, CAMO).tube(on(0.49), on(0.505), r * 1.2, n, r * 1.72).tube(on(0.505), on(0.63), r * 1.72, n).tube(on(0.63), on(0.645), r * 1.72, n, r * 1.2)
    t.paint(STEEL_D).tube(on(0.955), on(1.0), r * 1.12, n)
    t.paint(STEEL).blk((0, 0.38 + r * 1.3, 4.9), (0.06, 0.05, 0.1), 0)                  # muzzle reference
    t.paint(BLACK).tube(on(0.998), on(1.002), r * 0.66, 10)
    t.still()
    return (0, 1.4, -0.1), {"gun": (0, 0.38, 5.0), "mg": (mx, 1.08, mz), "mg_end": (mx, 1.08, mz + 1.02)}


CARS = {"tank": tank}


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = []
    for name, build in CARS.items():
        h, t = Car(name + "_hull"), Car(name + "_turret")
        t.mount, points = build(h, t)
        for what, at in points.items():
            o = bpy.data.objects.new("%s_%s" % (name, what), None)
            o.location = P(*at)
            bpy.context.scene.collection.objects.link(o)
        obs += [m.make() for m in (h, t) if m.f]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    for o in obs:
        print("MODEL %-26s %5d tris" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    print("wrote", OUT)
    if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 1:
        preview(obs, sys.argv[-1])


if __name__ == "__main__":
    main()
