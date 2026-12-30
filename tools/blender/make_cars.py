"""Builds the detailed vehicles the 3D view shows close up and writes
art/models/cars.glb, which UnitModels looks them up in.

    blender -b --factory-startup -P tools/blender/make_cars.py [-- preview.png]

They have the size, outline, mount and paints of their namesakes in
units.glb (make_units.py), so one can take the other's place when the camera
comes near; vehicles that are not here keep that model at every distance.

  <type>_hull, <type>_turret  the turret node stands at its mount on the hull
  <type>_gun, _gun2, _mg, _mg_end  empty nodes, in the turret's space: the muzzle of
                              the main gun, and the roof gun's pivot and muzzle

Face corners carry what make_units.py says, and more kinds of moving parts in
UV.y, all on the turret:
  9   slides back when the gun fires; UV2: how far (z, y)
  10  hatch lid; UV2: its hinge (z, y), it opens to the back
  11  a man in a hatch, sinks through it when it shuts
  13  a man who is there until the vehicle is lost (hulls too)
  14  as 9, for the second of two barrels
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
                        SHOE, SIDE, SKIN, STEEL, STEEL_D, STEEL_L, TREAD, WEBBING, WHITE, WOOD, YELLOW, LINK, PITCH, STEERED, TYRE, Unit, bricks, cab, hull, mark)

OUT = ROOT / "art" / "models" / "cars.glb"
RECOIL, LID, CREW, PIVOT, RIDER, RECOIL2 = 9, 10, 11, 12, 13, 14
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


def commander(m, x, y, z, kind=CREW):
    """A man out to his chest, hands on the rim."""
    m.moving(kind)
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


def rider(m, x, y, z, yaw=0.0, legs=0.85):
    """A man of the crew in the open, his feet at `y`; short `legs`: he sits."""
    m.at(x, y + legs, z, yaw=yaw)
    commander(m, 0, 0, 0, RIDER)
    m.moving(RIDER)
    for s in (-1, 1):
        if legs > 0.6:
            m.paint(BODY, CAMO).tube((s * 0.1, 0, 0), (s * 0.13, -legs + 0.1, 0.02), 0.1, 8, 0.075)
            m.paint(BLACK).blk((s * 0.13, -legs + 0.06, 0.06), (0.12, 0.12, 0.28), 0.02)
        else:
            m.paint(BODY, CAMO).tube((s * 0.1, 0, 0), (s * 0.13, 0.02, 0.36), 0.1, 8, 0.08).tube((s * 0.13, 0.02, 0.36), (s * 0.13, -legs + 0.05, 0.4), 0.08, 8, 0.06)
            m.paint(BLACK).blk((s * 0.13, -legs + 0.06, 0.46), (0.12, 0.12, 0.26), 0.02)
    m.still()
    m.at()


def cupola(m, x, y, z, k=1.0, scopes=8):
    """Commander's cupola with its periscopes, its lid and the man himself."""
    m.paint(SHADE, CAMO).ring((x, y, z), 0.44 * k, 0.14 * k, 24, 0.13)
    for i in range(scopes):
        a = math.tau * (i + 0.5) / scopes
        periscope(m, x + math.sin(a) * 0.385 * k, y + 0.1, z + math.cos(a) * 0.385 * k, math.degrees(a), 0.85 * k)
    m.paint(BLACK).tube((x, y, z), (x, y + 0.045, z), 0.3 * k, 16)
    lid(m, x, y + 0.14, z, 0.31 * k)
    commander(m, x, y + 0.06, z)


def shut_hatch(m, x, y, z, r, scopes=0):
    m.paint(SHADE, CAMO).tube((x, y - 0.01, z), (x, y + 0.05, z), r * 1.15, 18)
    m.paint(BODY, CAMO).tube((x, y + 0.05, z), (x, y + 0.09, z), r, 16, r * 0.9)
    m.paint(STEEL).blk((x, y + 0.105, z - r * 0.25), (r * 0.55, 0.025, 0.035), 0)
    for s in (-1, 1):
        m.paint(STEEL_D).blk((x + s * r * 0.45, y + 0.06, z - r), (0.07, 0.06, 0.11), 0)
    for k in range(scopes):
        a = (k - (scopes - 1) / 2) * 0.62
        periscope(m, x + math.sin(a) * r * 1.25, y - 0.01, z + math.cos(a) * r * 1.25, math.degrees(a))


def roof_gun(m, x, y, z, shield=False):
    """Machine gun on its own pivot; returns its points."""
    m.paint(STEEL_D).tube((x, y - 0.02, z), (x, y + 0.13, z), 0.05, 8)
    m.pivot(x, z)
    m.paint(STEEL).blk((x, y + 0.16, z), (0.13, 0.08, 0.12), 0.01)
    m.paint(GUN).blk((x, y + 0.25, z + 0.02), (0.1, 0.13, 0.5), 0.012).blk((x, y + 0.325, z - 0.04), (0.11, 0.03, 0.26), 0)
    m.paint(STEEL).tube((x, y + 0.26, z + 0.25), (x, y + 0.26, z + 0.95), 0.026, 8)
    m.paint(GUN).tube((x, y + 0.26, z + 0.26), (x, y + 0.26, z + 0.55), 0.042, 8)
    m.paint(STEEL_D).tube((x, y + 0.26, z + 0.9), (x, y + 0.26, z + 1.02), 0.036, 8, 0.044)
    m.paint(OLIVE).blk((x + 0.16, y + 0.2, z + 0.02), (0.16, 0.2, 0.26), 0.012)
    m.paint(YELLOW).blk((x + 0.085, y + 0.3, z + 0.04), (0.08, 0.025, 0.1), 0)
    m.paint(BLACK)
    for s in (-1, 1):
        m.tube((x + s * 0.05, y + 0.22, z - 0.24), (x + s * 0.05, y + 0.3, z - 0.34), 0.016, 5)
    m.blk((x, y + 0.36, z + 0.2), (0.02, 0.06, 0.03), 0)
    if shield:
        for s in (-1, 1):
            m.paint(OLIVE).tap((x + s * 0.24, y + 0.06, z + 0.3), (0.32, 0.03), (0.24, 0.03), 0.46, -0.06, 0.008)
    m.still()
    return {"mg": (x, y + 0.26, z), "mg_end": (x, y + 0.26, z + 1.02)}


def gunner_sight(m, x, y, z, k=1.0):
    """Armoured box with two windows behind open doors."""
    m.paint(BODY, CAMO).tap((x, y, z), (0.4 * k, 0.46 * k), (0.36 * k, 0.4 * k), 0.24 * k, -0.02, 0.02)
    m.paint(BLACK).blk((x, y + 0.12 * k, z + 0.225 * k), (0.27 * k, 0.16 * k, 0.02), 0)
    m.paint(LENS).blk((x - 0.06 * k, y + 0.12 * k, z + 0.235 * k), (0.12 * k, 0.12 * k, 0.015), 0).blk((x + 0.08 * k, y + 0.12 * k, z + 0.235 * k), (0.07 * k, 0.12 * k, 0.015), 0)
    m.paint(SHADE, CAMO)
    for q in (-0.16, 0.16):
        m.blk((x + q * k, y + 0.12 * k, z + 0.28 * k), (0.02, 0.17 * k, 0.12 * k), 0)


def turning_sight(m, x, y, z, k=1.0):
    """The commander's sight; looks where the roof gun does."""
    m.paint(SHADE, CAMO).tube((x, y, z), (x, y + 0.1 * k, z), 0.17 * k, 14)
    m.pivot(x, z)
    m.paint(OLIVE).tube((x, y + 0.1 * k, z), (x, y + 0.36 * k, z), 0.145 * k, 14, 0.135 * k, bevel=0.012)
    m.paint(BLACK).blk((x, y + 0.25 * k, z + 0.135 * k), (0.16 * k, 0.15 * k, 0.03), 0)
    m.paint(LENS).blk((x, y + 0.25 * k, z + 0.152 * k), (0.12 * k, 0.11 * k, 0.01), 0)
    m.still()


def barrel(m, a, b, r, back=0.45, sleeve=True, evac=0.5, brake=False, collar=True, n=14, second=False):
    """Main gun from `a` to its muzzle at `b`; all of it runs `back` at a
    shot. `sleeve`: heat jacket; `evac`: where the fume extractor sits."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    m.moving(RECOIL2 if second else RECOIL, 1, -d.z * back, -d.y * back)

    def on(q):
        return a.lerp(b, q)

    def at(metres):
        return a + d * metres
    if collar:
        m.paint(CANVAS_D).tube(at(0.0), at(0.18), r * 2.1, n, r * 1.6)             # dust cover
    m.paint(STEEL).tube(on(0), on(1), r * 0.92, n, r * 0.82)
    e0, e1 = (evac - 0.01, evac + 0.145) if evac else (0.5, 0.5)
    if sleeve:
        for q0, q1, r0, r1 in ((0.09, 0.29, 1.32, 1.28), (0.3, e0 - 0.005, 1.28, 1.24), (e1 + 0.01, 0.8, 1.1, 1.07), (0.81, 0.91 if brake else 0.94, 1.07, 1.03)):
            if q1 - q0 < 0.04:
                continue
            m.paint(BODY, CAMO).tube(on(q0), on(q1), r * r0, n, r * r1)
            m.paint(DEEP, CAMO).tube(on(q0 + 0.006), on(q0 + 0.016), r * r0 * 1.08, n).tube(on(q1 - 0.016), on(q1 - 0.006), r * r1 * 1.08, n)
    if evac:
        m.paint(SHADE, CAMO).tube(on(e0), on(e0 + 0.015), r * 1.2, n, r * 1.72).tube(on(e0 + 0.015), on(e1 - 0.015), r * 1.72, n).tube(on(e1 - 0.015), on(e1), r * 1.72, n, r * 1.2)
    if brake:
        w = r * 4.4
        for q in (0.0, 0.42):
            c = b - d * (w * (1 - q))
            m.paint(STEEL_D).tube(c, c + d * w * 0.1, r * 1.1, n, r * 1.75).tube(c + d * w * 0.1, c + d * w * 0.3, r * 1.75, n)
        m.paint(STEEL).tube(b - d * w, b, r * 1.12, n)
        m.paint(STEEL_D).tube(b - d * w * 0.14, b, r * 1.4, n)
    else:
        m.paint(STEEL_D).tube(on(0.955), on(1.0), r * 1.12, n)
    m.paint(BLACK).tube(on(0.998), on(1.002), r * 0.66, 10)
    m.still()


def rack(m, y, z, w, d=0.55, rolls=True, side=-1):
    """Basket behind a turret with the crew's things."""
    m.paint(STEEL_D).blk((0, y, z), (w, 0.03, d), 0)
    for k in range(3):
        q = y + 0.21 * k
        m.paint(STEEL).rod([(-w / 2, q, z + d / 2), (-w / 2, q, z - d / 2), (w / 2, q, z - d / 2), (w / 2, q, z + d / 2)], 0.02, 5)
    n = max(5, round(w * 4))
    for k in range(n):
        x = -w / 2 + w * k / (n - 1)
        m.tube((x, y, z - d / 2), (x, y + 0.42, z - d / 2), 0.014, 4)
    if rolls:
        bedroll(m, side * w * 0.27, y + 0.3, z - 0.1, w * 0.4, 0.15, CANVAS_L)
        bedroll(m, side * w * 0.27, y + 0.14, z + 0.13, w * 0.37, 0.12, CANVAS)
    m.paint(CANVAS_D).tap((-side * w * 0.05, y + 0.02, z), (0.42, d * 0.76), (0.34, d * 0.62), 0.38, 0, 0.05)
    m.paint(WEBBING).blk((-side * w * 0.05, y + 0.4, z), (0.05, 0.03, d * 0.65), 0)
    m.paint(OLIVE).blk((-side * w * 0.24, y + 0.14, z), (0.32, 0.24, 0.36), 0.012).blk((-side * w * 0.24, y + 0.36, z), (0.3, 0.2, 0.34), 0.012)
    m.paint(YELLOW).blk((-side * w * 0.24, y + 0.465, z + 0.05), (0.2, 0.006, 0.05), 0)
    jerrycan(m, -side * w * 0.42, y + 0.02, z, 0, CANVAS_D)


def nose(L, deck, glacis):
    """Height of the sloped front of `hull` at z, and its tilt."""
    z0, z1 = L / 2 - glacis, L / 2 - 0.06
    return lambda z: deck + (z - z0) * (0.78 - deck) / (z1 - z0), math.degrees(math.atan2(deck - 0.78, z1 - z0))


def front(m, L, half, deck, glacis, x_lamp, plate=True):
    """Lamps behind guards, tow hooks, splash board, a plate and its bolts."""
    y_at, tilt = nose(L, deck, glacis)
    z = L / 2 - glacis * 0.42
    if plate:
        m.at(0, y_at(z), z, pitch=tilt)
        m.paint(LIGHT, CAMO).blk((0, 0.02, 0), (half * 1.75, 0.045, glacis * 0.55), 0.012)
        m.paint(DEEP, CAMO)
        for x in (-half * 0.3, half * 0.3):
            m.blk((x, 0.045, 0), (0.02, 0.006, glacis * 0.53), 0)
        m.paint(SHADE, CAMO).bolts([(x * half, 0.042, q * glacis) for x in (-0.8, -0.36, 0.36, 0.8) for q in (-0.23, 0.0, 0.23)], 0.028, 0.018)
        m.at()
    q = L / 2 - glacis * 0.82
    m.paint(SHADE, CAMO).blk((0, y_at(q) + 0.05, q), (half * 1.85, 0.1, 0.04), 0)
    z = L / 2 - glacis * 0.4
    for s in (-1, 1):
        x, y = s * x_lamp, y_at(z) + 0.14
        m.paint(SHADE, CAMO).tube((x, y, z - 0.1), (x, y, z + 0.05), 0.1, 12)
        m.paint(rgb("e2dcba")).tube((x, y, z + 0.05), (x, y, z + 0.065), 0.08, 10)
        m.paint(BLACK).blk((x - s * 0.2, y - 0.03, z), (0.1, 0.09, 0.1), 0)
        m.paint(STEEL_D).rod([(x - 0.15, y - 0.13, z + 0.12), (x - 0.15, y + 0.13, z + 0.1), (x + 0.15, y + 0.13, z + 0.1), (x + 0.15, y - 0.13, z + 0.12)], 0.013, 4)
        for zz, yy in ((L / 2 - 0.09, 0.68), (-L / 2 - 0.0, 0.72)):
            m.paint(STEEL).blk((s * half * 0.68, yy, zz), (0.05, 0.16, 0.14), 0.01).blk((s * half * 0.82, yy, zz), (0.05, 0.16, 0.14), 0.01)
            m.paint(STEEL_D).tube((s * half * 0.64, yy, zz), (s * half * 0.86, yy, zz), 0.028, 6)
    m.paint(WHITE).blk((0, 0.68, L / 2 - 0.09), (0.4, 0.12, 0.02), 0)


def back(m, L, half, y):
    """Exhaust louvres, tail lamps, box on the back plate."""
    z = -L / 2 + 0.02
    for s in (-1, 1):
        m.paint(BLACK).blk((s * half * 0.42, y, z), (half * 0.42, 0.24, 0.05), 0)
        m.paint(RUSTY)
        for k in range(5):
            m.at(s * half * 0.42, y - 0.1 + 0.05 * k, z - 0.025, pitch=-30)
            m.blk((0, 0, 0), (half * 0.4, 0.012, 0.06), 0)
        m.at()
        m.paint(RED).blk((s * half * 0.9, y + 0.08, z - 0.03), (0.1, 0.07, 0.05), 0)
    m.paint(SHADE, CAMO).blk((0, y - 0.14, z - 0.03), (0.28, 0.28, 0.1), 0.015)
    m.paint(WHITE).blk((0, y - 0.12, z - 0.085), (0.15, 0.15, 0.01), 0)


def guards(m, L, W, TW, y, boxes=(), heavy=0, rubber=0, box_h=0.2):
    """Track guards with mudguards, the side's panel and boxes on them;
    `heavy` armour plates from the front and `rubber` ones after them."""
    l = L / 2
    for s in (-1, 1):
        mid, outer = s * (W / 2 - TW / 2), s * W / 2
        m.paint(SHADE, CAMO).slab(mid - TW / 2 - 0.03, mid + TW / 2 + 0.03, y - 0.035, y + 0.03, -l + 0.13, l - 0.8, 0.012)
        m.at(mid, y, l - 0.8, pitch=24)
        m.paint(SHADE, CAMO).blk((0, 0, 0.26), (TW + 0.04, 0.045, 0.55), 0.01)
        m.paint(DEEP, CAMO).blk((0, 0.026, 0.26), (0.03, 0.012, 0.5), 0)
        m.at()
        m.paint(RUBBER).blk((mid, y - 0.3, l - 0.3), (TW - 0.02, 0.22, 0.025), 0).blk((mid, y - 0.2, -l + 0.1), (TW - 0.02, 0.36, 0.025), 0)
        mark(m, (mid, y + 0.03, -L * 0.3), TW + 0.02, L * 0.26)
        m.paint(SHADE, CAMO)
        for k in range(8):
            m.blk((outer + s * 0.01, y + 0.03, l - 1.1 - (L - 1.4) * k / 7), (0.1, 0.03, 0.1), 0)
        n = heavy + rubber
        run = (L - 0.75) / n if n else 0
        for k in range(n):
            z = l - 0.65 - run * (k + 0.5)
            if k < heavy:
                m.paint(BODY if k % 2 else LIGHT, CAMO).tap((outer + s * 0.05, y - 0.58, z), (0.09, run - 0.05), (0.07, run - 0.05), 0.6, 0, 0.018)
                m.paint(DEEP, CAMO).blk((outer + s * 0.1, y - 0.28, z), (0.012, 0.02, run - 0.12), 0)
                m.paint(STEEL_D)
                for q in (-0.3, 0.3):
                    for h in (-0.45, -0.1):
                        m.blk((outer + s * 0.1, y + h, z + q * run), (0.03, 0.05, 0.05), 0)
            else:
                m.paint(rgb("6e6c5c") if k % 2 else rgb("626152"), -0.3).blk((outer + s * 0.03, y - 0.22, z), (0.03, 0.46, run - 0.04), 0)
                m.paint(STEEL_D).blk((outer + s * 0.045, y - 0.05, z), (0.03, 0.05, run - 0.16), 0)
        for z, lz in boxes:
            m.paint(BODY, CAMO).blk((mid, y + 0.03 + box_h / 2, z), (TW - 0.12, box_h, lz), 0.018)
            m.paint(LIGHT, CAMO).blk((mid, y + 0.035 + box_h, z), (TW - 0.1, 0.03, lz + 0.02), 0.008)
            m.paint(STEEL)
            for q in (-0.28, 0.28):
                m.blk((mid + s * (TW / 2 - 0.05), y + box_h, z + q * lz), (0.02, 0.09, 0.05), 0)


def tools(m, x, y, z, s=1):
    """Shovel, axe and crowbar lying along the vehicle round `x`, `z`."""
    m.paint(WOOD).tube((x - 0.1 * s, y, z + 0.4), (x - 0.1 * s, y, z - 0.3), 0.022, 6)
    m.paint(STEEL).tap((x - 0.1 * s, y - 0.015, z - 0.41), (0.17, 0.24), (0.15, 0.2), 0.02, 0, 0)
    m.paint(WOOD).tube((x + 0.05 * s, y, z + 0.37), (x + 0.05 * s, y, z - 0.35), 0.02, 6)
    m.paint(STEEL).blk((x + 0.05 * s, y + 0.005, z - 0.35), (0.2, 0.03, 0.09), 0.005)
    m.paint(RED).blk((x + 0.13 * s, y + 0.006, z - 0.35), (0.03, 0.032, 0.1), 0)
    m.paint(STEEL_D).tube((x + 0.17 * s, y, z + 0.4), (x + 0.17 * s, y, z - 0.47), 0.016, 5)


def seams(m, y, lines):
    """Panel joints on a flat top; lines of (x0, z0, x1, z1), each straight."""
    m.paint(DEEP, CAMO)
    for x0, z0, x1, z1 in lines:
        m.blk(((x0 + x1) / 2, y + 0.002, (z0 + z1) / 2), (max(0.022, abs(x1 - x0)), 0.008, max(0.022, abs(z1 - z0))), 0)


def pit(m, y, z, r):
    """What is seen of the hull when the turret is gone."""
    m.paint(BLACK).tube((0, y + 0.004, z), (0, y + 0.01, z), r * 0.92, 24)
    m.paint(STEEL_D).ring((0, y - 0.005, z), r, r * 0.09, 24, 0.03)


def wheel_run(m, places, width, r, w=0.36, steered=1):
    """A pair of tyres at each z of `places`, from the back; the last
    `steered` pairs steer. Those cannot take camouflage (see STEERED)."""
    for k, z in enumerate(places):
        for s in (-1, 1):
            o = s * width / 2
            steers = k >= len(places) - steered
            m.moving(STEERED if steers else TYRE, s, z, r)
            first = len(m.f)
            m.paint(RUBBER).tube((o - s * w, r, z), (o - s * 0.02, r, z), r * 0.95, 20, bevel=0.035)
            for b in range(16):     # tread blocks, to both sides in turn
                a = math.tau * b / 16
                m.at(o - s * (w / 2 + 0.01 + (0.07 if b % 2 else -0.07)), r + math.cos(a) * r * 0.955, z + math.sin(a) * r * 0.955, pitch=math.degrees(a))
                m.paint(TREAD).blk((0, 0, 0), (w * 0.52, r * 0.1, r * 0.2), 0)
            m.at()
            m.paint(BLACK).tube((o - s * 0.04, r, z), (o - s * 0.012, r, z), r * 0.66, 16)
            m.paint(SHADE, CAMO).tube((o - s * 0.06, r, z), (o - s * 0.002, r, z), r * 0.56, 14, r * 0.46)
            m.paint(STEEL).tube((o - s * 0.03, r, z), (o + s * 0.03, r, z), r * 0.22, 8, r * 0.16)
            m.paint(STEEL_L)
            for b in range(6):
                a = math.tau * b / 6
                m.blk((o + s * 0.003, r + math.cos(a) * r * 0.36, z + math.sin(a) * r * 0.36), (0.025, 0.045, 0.045), 0)
            if steers:
                m.f[first:] = [(f[0], f[1] if f[2] != CAMO else rgb("5b6146"), o - s * w / 2, f[3]) for f in m.f[first:]]
            m.still()


def axles(m, places, width, r):
    for z in places:
        m.paint(STEEL_D).tube((-width / 2 + 0.3, r, z), (width / 2 - 0.3, r, z), 0.08, 8)
        m.dome((0, r - 0.05, z), 0.2, 0.2, 0.2, 10, 3)


def truck_front(m, z0, z1, w, y0, y1, roof_w, mark_l):
    """`cab` of make_units.py with what makes a lorry of it."""
    cab(m, z0, z1, w, y0, y1, roof_w, mark_l)
    z = z1 + 0.03
    mid = y0 + (y1 - y0) * 0.5
    m.paint(STEEL_D)
    for k in range(6):
        m.blk((0, y0 + 0.14 + 0.075 * k, z), (w * 0.48, 0.03, 0.04), 0)
    m.paint(SHADE, CAMO).blk((0, y0 - 0.02, z1 + 0.06), (w + 0.04, 0.2, 0.16), 0.02)     # bumper
    m.paint(WHITE).blk((0, y0 - 0.02, z1 + 0.145), (0.42, 0.12, 0.012), 0)
    for s in (-1, 1):
        x = s * w * 0.38
        m.paint(SHADE, CAMO).tube((x, y0 + 0.22, z1 - 0.02), (x, y0 + 0.22, z1 + 0.05), 0.14, 14)
        m.paint(rgb("e2dcba")).tube((x, y0 + 0.22, z1 + 0.05), (x, y0 + 0.22, z1 + 0.065), 0.11, 12)
        m.paint(rgb("d98a2b")).blk((s * w * 0.46, y0 + 0.44, z1 + 0.01), (0.09, 0.07, 0.05), 0)
        m.paint(STEEL).blk((s * w * 0.3, y0 - 0.04, z1 + 0.17), (0.05, 0.13, 0.1), 0.01)
        # Mirror on its arm, door seams, handle and steps.
        m.paint(STEEL_D).rod([(s * w * 0.49, mid + 0.42, z1 - 0.2), (s * (w * 0.5 + 0.18), mid + 0.46, z1 - 0.06), (s * (w * 0.5 + 0.18), mid + 0.06, z1 - 0.06), (s * w * 0.5, mid + 0.02, z1 - 0.12)], 0.014, 5)
        m.paint(BLACK).blk((s * (w * 0.5 + 0.18), mid + 0.27, z1 - 0.07), (0.17, 0.3, 0.05), 0.012)
        m.paint(DEEP, CAMO)
        for zz in (z0 + 0.22, z1 - 0.32):
            m.blk((s * (w / 2 + 0.003), (y0 + mid) / 2, zz), (0.012, mid - y0 - 0.06, 0.02), 0)
        m.paint(STEEL).blk((s * (w / 2 + 0.02), mid - 0.14, z0 + 0.4), (0.03, 0.03, 0.14), 0)
        for k in range(2):
            m.paint(STEEL_D).blk((s * (w / 2 - 0.06), y0 - 0.12 - 0.2 * k, (z0 + z1) / 2), (0.2, 0.03, 0.46), 0)
        # Wipers, marker lamps.
        m.paint(BLACK).tube((s * 0.12, mid + 0.09, z1 + 0.03), (s * roof_w * 0.32, mid + 0.34, z1 - 0.1), 0.012, 4)
        m.paint(rgb("d98a2b")).blk((s * roof_w * 0.4, y1 + 0.03, z1 - 0.47), (0.1, 0.05, 0.06), 0)
    shut_hatch(m, -roof_w * 0.22, y1 + 0.05, (z0 + z1 - 0.4) / 2, 0.24)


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
    tools(h, 1.49, 1.32, 0.65)
    h.paint(WOOD).blk((-1.49, 1.36, 0.62), (0.34, 0.1, 0.34), 0.012)                 # jack block
    h.paint(STEEL_D).blk((-1.49, 1.36, 0.62), (0.36, 0.11, 0.04), 0).tube((-1.49, 1.3, -0.05), (-1.49, 1.3, -0.75), 0.05, 8)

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
    cupola(t, 0.48, 0.74, -0.42)
    shut_hatch(t, -0.5, 0.74, -0.42, 0.3)
    t.paint(STEEL_D).ring((-0.5, 0.83, -0.42), 0.35, 0.05, 20, 0.05)               # rail his gun runs on
    points = roof_gun(t, -0.5, 0.82, -0.02)
    gunner_sight(t, 0.52, 0.74, 0.34)
    turning_sight(t, 0.02, 0.74, 0.3)
    t.paint(STEEL).tube((0, 0.74, -1.34), (0, 1.12, -1.34), 0.018, 5).tube((0, 1.1, -1.34), (0, 1.2, -1.34), 0.045, 8)  # wind sensor
    rack(t, 0.2, -1.78, 2.3)
    # -- gun --
    t.paint(SHADE, CAMO).tap((0, 0.08, 1.24), (0.98, 0.5), (0.8, 0.36), 0.56, -0.05, 0.03)
    t.paint(BLACK).tube((-0.3, 0.42, 1.44), (-0.3, 0.42, 1.52), 0.035, 7)            # machine gun beside it
    t.moving(RECOIL, 1, -0.45, 0.0)
    t.paint(BODY, CAMO).solid([[(x, y, z) for x, y in ((-0.3, 0.16), (0.3, 0.16), (0.34, 0.38), (0.3, 0.6), (-0.3, 0.6), (-0.34, 0.38))] for z in (1.4, 1.62)], 0.03)
    barrel(t, (0, 0.38, 1.6), (0, 0.38, 5.0), 0.115)
    return (0, 1.4, -0.1), {"gun": (0, 0.38, 5.0), **points}


def light_tank(h, t):
    L, W, TW, D, G = 5.4, 2.8, 0.5, 1.3, 1.6
    track_run(h, L, W, TW, 5, 0.33)
    hull(h, L, 0.93, D, G)
    pit(h, D, 0.1, 0.9)
    front(h, L, 0.93, D, G, 0.7)
    back(h, L, 0.93, 0.72)
    guards(h, L, W, TW, 0.98, ((0.95, 0.8), (0.0, 0.9)), 0, 0)
    shut_hatch(h, -0.42, 1.25, 1.25, 0.24, 3)
    louvre(h, 0.36, D + 0.01, -1.7, 0.95, 0.9, 9)
    big_fan(h, -0.46, D + 0.01, -1.75, 0.38)
    seams(h, D, [(-0.9, -1.1, 0.9, -1.1), (-0.9, -2.3, 0.9, -2.3)])
    h.paint(SHADE, CAMO).bolts([(s * 0.86, D, -1.2 - 0.27 * k) for s in (-1, 1) for k in range(5)], 0.025, 0.018)
    tools(h, 1.15, 1.25, 0.5)
    cable(h, [(-0.86, D + 0.02, 0.95), (-0.88, D + 0.02, 0.2), (-0.87, D + 0.02, -0.7), (-0.8, D + 0.02, -1.0)])
    jerrycan(h, -1.15, 1.01, -0.75, 0, OLIVE)
    # Rounded cast turret.
    foot = [(-0.35, 0.95), (0.35, 0.95), (0.7, 0.68), (0.86, 0.3), (0.86, -0.7), (0.5, -1.05), (-0.5, -1.05), (-0.86, -0.7), (-0.86, 0.3), (-0.7, 0.68)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.05, 0), 0.86, 22)
    t.paint(LIGHT, CAMO).plan([(0.03, foot), (0.16, [(x * 1.02, z * 1.02) for x, z in foot]), (0.34, [(x * 0.98, z * 0.98) for x, z in foot]),
                               (0.52, [(x * 0.84, z * 0.86 - 0.02) for x, z in foot]), (0.62, [(x * 0.68, z * 0.72 - 0.05) for x, z in foot])], 0.02)
    mark(t, (0, 0.62, -0.46), 1.0, 0.5)
    cupola(t, 0.28, 0.62, -0.14, 0.82, 6)
    points = roof_gun(t, -0.28, 0.62, -0.12)
    gunner_sight(t, -0.02, 0.6, 0.38, 0.62)
    for s in (-1, 1):
        t.paint(SHADE, CAMO).slab(s * 0.82, s * 0.98, 0.16, 0.42, -0.75, 0.1, 0.015)
        t.paint(STEEL).blk((s * 0.985, 0.34, -0.3), (0.02, 0.08, 0.06), 0)
        for k in range(3):
            a = Vector((s * 0.78, 0.42, 0.24 + 0.14 * k))
            d = Vector((s, 0.6, 0.6)).normalized()
            t.paint(STEEL_D).tube(a, a + d * 0.19, 0.05, 7)
            t.paint(BLACK).tube(a + d * 0.19, a + d * 0.195, 0.038, 6)
        t.paint(STEEL).blk((s * 0.62, 0.6, 0.42), (0.035, 0.09, 0.1), 0)
    rack(t, 0.12, -1.27, 1.4, 0.42)
    mast(t, -0.5, 0.5, -0.8, 1.5)
    t.paint(SHADE, CAMO).tap((0, 0.1, 0.84), (0.6, 0.36), (0.48, 0.26), 0.44, -0.03, 0.025)
    t.paint(BLACK).tube((-0.2, 0.36, 1.0), (-0.2, 0.36, 1.06), 0.03, 7)
    barrel(t, (0, 0.32, 0.98), (0, 0.32, 3.3), 0.09, 0.34, brake=True)
    return (0, 1.3, 0.1), {"gun": (0, 0.32, 3.3), **points}


def heavy_tank(h, t):
    L, W, TW, D, G = 7.6, 4.1, 0.76, 1.52, 1.7
    track_run(h, L, W, TW, 7, 0.34)
    hull(h, L, 1.32, D, G, 0.06)
    pit(h, D, -0.2, 1.45)
    front(h, L, 1.32, D, G, 1.12, False)
    back(h, L, 1.32, 0.72)
    guards(h, L, W, TW, 1.04, ((1.9, 1.0), (0.8, 1.0), (-0.3, 1.0)), 4, 3)
    y_at, tilt = nose(L, D, G)
    for z in (3.42, 3.08, 2.74):                       # reactive blocks on the nose
        h.at(0, y_at(z), z, pitch=tilt)
        for k in range(7):
            h.paint(LIGHT if k % 2 else BODY, CAMO).blk((-1.08 + 0.36 * k, 0.08, 0), (0.33, 0.15, 0.31), 0.02)
            h.paint(STEEL_D).bolts([(-1.08 + 0.36 * k + q, 0.15, 0) for q in (-0.09, 0.09)], 0.02, 0.015)
    h.at()
    shut_hatch(h, 0, D, 1.62, 0.28, 3)
    louvre(h, -0.55, 1.59, -1.95, 0.95, 0.6, 7)
    louvre(h, 0.55, 1.59, -1.95, 0.95, 0.6, 7)
    for x in (-0.62, 0.62):
        big_fan(h, x, 1.59, -2.85, 0.45)
    seams(h, 1.58, [(-1.3, -1.52, 1.3, -1.52), (-1.3, -2.36, 1.3, -2.36), (0, -3.4, 0, -2.4)])
    h.paint(SHADE, CAMO).bolts([(s * 1.22, 1.58, -1.65 - 0.33 * k) for s in (-1, 1) for k in range(6)], 0.028, 0.02)
    for s in (-1, 1):                                  # fuel drums across the back
        h.paint(BODY, CAMO).tube((s * 0.12, 1.5, -3.52), (s * 1.2, 1.5, -3.52), 0.25, 16, bevel=0.03)
        for q in (0.35, 0.95):
            h.paint(STEEL_D).tube((s * q - 0.025, 1.5, -3.52), (s * q + 0.025, 1.5, -3.52), 0.262, 16)
        h.paint(STEEL).tube((s * 0.66, 1.74, -3.52), (s * 0.66, 1.79, -3.52), 0.05, 8)
        cable(h, [(s * 1.22, D + 0.02, 1.5), (s * 1.25, D + 0.02, 0.4), (s * 1.24, D + 0.02, -0.8), (s * 1.15, 1.62, -1.3)])
    tools(h, 1.67, 1.3, 0.8)
    h.paint(WOOD).tube((-1.1, 0.98, -3.88), (1.1, 0.98, -3.88), 0.13, 10)          # log for soft ground
    foot = [(-0.8, 1.55), (0.8, 1.55), (1.6, 0.6), (1.55, -1.7), (-1.55, -1.7), (-1.6, 0.6)]
    waist = [(-0.9, 1.75), (0.9, 1.75), (1.72, 0.6), (1.6, -1.85), (-1.6, -1.85), (-1.72, 0.6)]
    roof = [(-0.75, 0.8), (0.75, 0.8), (1.25, 0.35), (1.25, -1.7), (-1.25, -1.7), (-1.25, 0.35)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.45, 26)
    t.paint(BODY, CAMO).plan([(0.04, foot), (0.32, waist), (0.92, roof)], 0.025)
    for s in (-1, 1):                                  # reactive blocks round the cheeks
        for k in range(4):
            f = (k + 0.5) / 4
            x, z = 0.9 + 0.82 * f, 1.75 - 1.15 * f
            for y, q, c in ((0.34, 1.0, LIGHT), (0.64, 0.86, BODY)):
                t.at(s * x * q, y, z * q - (0.0 if q == 1.0 else 0.02), yaw=s * 54, pitch=-24)
                t.paint(c if k % 2 else SHADE, CAMO).blk((0, 0, 0), (0.33, 0.26, 0.16), 0.02)
                t.paint(STEEL_D).blk((0, 0, 0.085), (0.05, 0.05, 0.02), 0)
        t.at()
        for k in range(4):
            t.paint(LIGHT if k % 2 else BODY, CAMO).tap((s * 1.62, 0.2, 0.2 - 0.46 * k), (0.2, 0.43), (0.16, 0.43), 0.42, 0, 0.018)
        dischargers(t, s * 1.44, 0.72, -1.4, s)
        mast(t, s * 1.12, 0.92, -1.58, 1.7)
        t.paint(STEEL).blk((s * 1.08, 0.96, 0.3), (0.04, 0.1, 0.12), 0)
    mark(t, (0, 0.92, -1.1), 2.35, 1.05)
    seams(t, 0.99, [(-0.4, -1.5, -0.4, -0.95), (0.4, -1.5, 0.4, -0.95), (-0.4, -0.95, 0.4, -0.95)])
    cupola(t, 0.62, 0.92, -0.42, 1.12)
    shut_hatch(t, -0.62, 0.92, -0.5, 0.32)
    points = roof_gun(t, -0.62, 1.0, 0.02, True)
    gunner_sight(t, 0.6, 0.92, 0.46, 0.95)
    turning_sight(t, -0.1, 0.92, 0.36, 1.1)
    rack(t, 0.24, -2.14, 2.9)
    t.paint(SHADE, CAMO).tap((0, 0.12, 1.6), (1.1, 0.65), (0.9, 0.45), 0.64, -0.05, 0.035)
    t.paint(BLACK).tube((-0.36, 0.5, 1.84), (-0.36, 0.5, 1.93), 0.04, 7)
    barrel(t, (0, 0.45, 1.8), (0, 0.45, 5.55), 0.16, 0.5, evac=0.42, brake=True)
    return (0, 1.55, -0.2), {"gun": (0, 0.45, 5.55), **points}


def breakthrough_tank(h, t):
    L, W, TW, D, G = 8.6, 4.7, 0.95, 1.68, 1.9
    track_run(h, L, W, TW, 8, 0.35)
    hull(h, L, 1.42, D, G, 0.06)
    pit(h, D, -0.3, 1.7)
    front(h, L, 1.42, D, G, 1.2, False)
    back(h, L, 1.42, 0.72)
    guards(h, L, W, TW, 1.08, ((2.2, 1.1), (1.0, 1.1), (-0.2, 1.1)), 8, 0, 0.24)
    # Mine plough: arms, blade in two halves, teeth.
    for s in (-1, 1):
        h.paint(STEEL).tube((s * 1.15, 0.8, 3.3), (s * 1.15, 0.95, 4.1), 0.1, 10)
        h.paint(STEEL_L).tube((s * 0.8, 1.15, 3.4), (s * 0.8, 1.05, 4.08), 0.06, 8)
        x0, x1 = sorted((s * 0.04, s * 1.85))
        h.paint(BODY, CAMO).solid([[(x0, 0.42, 4.05), (x1, 0.42, 4.05), (x1, 0.42, 4.23), (x0, 0.42, 4.23)],
                                   [(x0, 0.85, 3.98), (x1, 0.85, 3.98), (x1, 0.85, 4.12), (x0, 0.85, 4.12)],
                                   [(x0, 1.27, 4.06), (x1, 1.27, 4.06), (x1, 1.27, 4.28), (x0, 1.27, 4.28)]], 0.012)
        h.paint(STEEL).blk((s * 0.95, 0.44, 4.2), (1.8, 0.1, 0.1), 0.01)
        for k in range(3):
            h.paint(SHADE, CAMO).blk((s * (0.35 + 0.6 * k), 0.85, 4.02), (0.08, 0.76, 0.12), 0)
        h.paint(YELLOW).blk((s * 1.78, 1.29, 4.17), (0.12, 0.03, 0.2), 0)
    for k in range(10):
        h.paint(STEEL_D).tap((-1.68 + k * 0.373, 0.06, 4.17), (0.07, 0.08), (0.12, 0.16), 0.42, -0.03, 0)
    y_at, tilt = nose(L, D, G)
    for z in (3.65, 3.3, 2.95):
        h.at(0, y_at(z), z, pitch=tilt)
        for k in range(8):
            h.paint(LIGHT if k % 2 else BODY, CAMO).blk((-1.225 + 0.35 * k, 0.09, 0), (0.32, 0.17, 0.32), 0.02)
            h.paint(STEEL_D).bolts([(-1.225 + 0.35 * k, 0.17, 0)], 0.024, 0.015)
    h.at()
    shut_hatch(h, 0, D, 1.85, 0.3, 3)
    louvre(h, -0.62, 1.75, -2.3, 1.05, 0.62, 7)
    louvre(h, 0.62, 1.75, -2.3, 1.05, 0.62, 7)
    for x in (-0.68, 0.68):
        big_fan(h, x, 1.75, -3.25, 0.5)
    seams(h, 1.74, [(-1.4, -1.85, 1.4, -1.85), (-1.4, -2.72, 1.4, -2.72), (0, -3.9, 0, -2.75)])
    h.paint(SHADE, CAMO).bolts([(s * 1.33, 1.74, -2.0 - 0.36 * k) for s in (-1, 1) for k in range(6)], 0.03, 0.02)
    for s in (-1, 1):                                  # twin exhaust stacks
        h.paint(RUSTY).tube((s * 1.32, 1.6, -3.9), (s * 1.32, 2.0, -4.0), 0.12, 12)
        h.paint(STEEL_D).tube((s * 1.32, 1.68, -3.92), (s * 1.32, 1.9, -3.975), 0.15, 12)
        h.paint(BLACK).tube((s * 1.32, 2.0, -4.0), (s * 1.32, 2.005, -4.001), 0.095, 10)
        cable(h, [(s * 1.32, D + 0.02, 1.6), (s * 1.34, D + 0.02, 0.4), (s * 1.33, D + 0.02, -0.9), (s * 1.24, 1.78, -1.5)])
    tools(h, 1.87, 1.38, 1.0)
    foot = [(-1.3, 1.75), (1.3, 1.75), (1.85, 0.9), (1.85, -1.7), (1.4, -2.2), (-1.4, -2.2), (-1.85, -1.7), (-1.85, 0.9)]
    waist = [(-1.35, 1.95), (1.35, 1.95), (2.0, 0.9), (1.95, -1.75), (1.45, -2.35), (-1.45, -2.35), (-1.95, -1.75), (-2.0, 0.9)]
    roof = [(-1.1, 1.0), (1.1, 1.0), (1.5, 0.5), (1.5, -1.55), (1.1, -2.0), (-1.1, -2.0), (-1.5, -1.55), (-1.5, 0.5)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.75, 28)
    t.paint(BODY, CAMO).plan([(0.04, foot), (0.38, waist), (1.08, roof)], 0.025)
    mark(t, (0, 1.08, -1.35), 2.6, 1.0)
    seams(t, 1.15, [(-0.5, -1.8, -0.5, -1.0), (0.5, -1.8, 0.5, -1.0)])
    for s in (-1, 1):
        for k in range(3):
            f = (k + 0.5) / 3
            x, z = 1.35 + 0.65 * f, 1.95 - 1.05 * f
            for y, q, c in ((0.4, 1.0, LIGHT), (0.72, 0.88, BODY)):
                t.at(s * x * q, y, z * q, yaw=s * 58, pitch=-22)
                t.paint(c if k % 2 else SHADE, CAMO).blk((0, 0, 0), (0.38, 0.29, 0.18), 0.02)
                t.paint(STEEL_D).blk((0, 0, 0.095), (0.05, 0.05, 0.02), 0)
        t.at()
        for k in range(5):
            t.paint(LIGHT if k % 2 else BODY, CAMO).tap((s * 1.95, 0.24, 0.55 - 0.5 * k), (0.2, 0.46), (0.16, 0.46), 0.46, 0, 0.018)
        dischargers(t, s * 1.72, 0.84, -1.5, s)
        mast(t, s * 1.32, 1.08, -1.72, 1.8)
        t.paint(STEEL).blk((s * 1.3, 1.12, 0.45), (0.04, 0.1, 0.12), 0)
    cupola(t, 0.8, 1.08, -0.5, 1.15)
    shut_hatch(t, -0.8, 1.08, -0.6, 0.36)
    points = roof_gun(t, -0.8, 1.16, 0.0, True)
    gunner_sight(t, 0.62, 1.08, 0.55)
    gunner_sight(t, -0.62, 1.08, 0.62, 0.85)
    turning_sight(t, 0, 1.08, 0.2, 1.2)
    for k in range(4):                                 # stores along the back
        t.paint(CANVAS if k % 2 else OLIVE).blk((-0.9 + k * 0.6, 0.62, -2.45), (0.52, 0.42, 0.34), 0.035)
        t.paint(WEBBING).blk((-0.9 + k * 0.6, 0.62, -2.45), (0.05, 0.44, 0.36), 0)
        t.paint(STEEL).blk((-0.9 + k * 0.6, 0.76, -2.625), (0.09, 0.07, 0.02), 0)
    bedroll(t, 0, 0.98, -2.42, 2.1, 0.14, CANVAS_L)
    t.paint(SHADE, CAMO).tap((0, 0.14, 1.9), (2.1, 0.6), (1.8, 0.42), 0.78, -0.05, 0.035)
    t.paint(BLACK).tube((0, 0.55, 2.12), (0, 0.55, 2.22), 0.045, 7)
    for s in (-0.55, 0.55):
        barrel(t, (s, 0.55, 2.05), (s, 0.55, 5.5), 0.15, 0.5, evac=0.42, brake=True, second=s < 0)
    return (0, 1.7, -0.3), {"gun": (0.55, 0.55, 5.5), "gun2": (-0.55, 0.55, 5.5), **points}


def tank_destroyer(h, t):
    """Low, open on top with its crew, the gun longer than the vehicle."""
    L, W, TW, D, G = 6.6, 3.3, 0.55, 1.12, 2.2
    track_run(h, L, W, TW, 6, 0.33)
    hull(h, L, 1.13, D, G)
    pit(h, D, -0.8, 1.05)
    front(h, L, 1.13, D, G, 0.92)
    back(h, L, 1.13, 0.72)
    guards(h, L, W, TW, 0.98, ((1.55, 0.9), (0.55, 0.9)), 0, 0)
    for x in (-0.5, 0.5):
        shut_hatch(h, x, 1.0, 1.55, 0.25, 2)
    louvre(h, 0, D + 0.01, 0.62, 1.7, 0.62, 8)
    tools(h, 1.38, 1.25, 1.05)
    cable(h, [(-1.05, D + 0.02, 1.0), (-1.07, D + 0.02, 0.2), (-1.05, D + 0.02, -0.5)])
    for s in (-1, 1):
        bedroll(h, s * 1.38, 1.14, -0.3, 0.42, 0.11, CANVAS if s > 0 else CANVAS_L)
    h.paint(STEEL).tube((0, 0.95, 2.7), (0, 1.42, 2.55), 0.04, 7).rod([(-0.18, 1.55, 2.5), (-0.1, 1.42, 2.55), (0.1, 1.42, 2.55), (0.18, 1.55, 2.5)], 0.035, 6)
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.05, 0), 1.05, 22)
    t.paint(DEEP, CAMO).blk((0, 0.08, -0.25), (2.1, 0.08, 2.1), 0.01)
    t.paint(STEEL_D)
    for k in range(7):                                 # treads on the floor
        t.blk((0, 0.125, -1.1 + 0.28 * k), (2.0, 0.01, 0.03), 0)
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.02, s * 1.13))
        t.paint(LIGHT, CAMO).prof([(-1.28, 0.05), (1.0, 0.05), (0.62, 0.7), (-1.28, 0.62)], x0, x1, 0.012)
        mark(t, (s * 1.07, 0.64, -0.55), 0.24, 1.3)
        for k in range(4):
            t.paint(SHADE, CAMO).blk((s * 1.145, 0.34, -1.05 + 0.5 * k), (0.03, 0.5, 0.05), 0)
        x0, x1 = sorted((s * 0.24, s * 1.13))
        t.paint(LIGHT, CAMO).solid([[(x0, 0.05, 1.62 - abs(x0) * 0.35), (x1, 0.05, 1.62 - abs(x1) * 0.35), (x1, 0.05, 1.5 - abs(x1) * 0.35), (x0, 0.05, 1.5 - abs(x0) * 0.35)],
                                    [(x0, 0.76, 0.95 - abs(x0) * 0.25), (x1, 0.76, 0.95 - abs(x1) * 0.25), (x1, 0.76, 0.83 - abs(x1) * 0.25), (x0, 0.76, 0.83 - abs(x0) * 0.25)]], 0.012)
        jerrycan(t, s * 0.86, 0.1, -1.42, 90)
    mark(t, (0, 0.58, -1.2), 2.2, 0.26)
    t.paint(LIGHT, CAMO).blk((0, 0.33, -1.24), (2.2, 0.5, 0.1), 0.012)
    # Breech between rails, laying wheels, shells in their rack, the crew.
    for s in (-1, 1):
        t.paint(STEEL_D).blk((s * 0.25, 0.32, 0.2), (0.06, 0.16, 1.5), 0.01)
        t.paint(STEEL).ring((s * 0.42, 0.42, 0.42), 0.12, 0.03, 12, 0.025)
    t.moving(RECOIL, 1, -0.5, 0.0)
    t.paint(STEEL).blk((0, 0.4, 0.05), (0.38, 0.36, 0.8), 0.035)
    t.paint(STEEL_L).blk((0, 0.4, -0.42), (0.3, 0.28, 0.16), 0.02)
    t.paint(BLACK).tube((0, 0.4, -0.5), (0, 0.4, -0.505), 0.09, 10)
    t.still()
    for k in range(7):
        a = Vector((-0.86 + k * 0.15, 0.2, -1.12))
        t.paint(rgb("a8813c")).tube(a, a + Vector((0, 0, 0.42)), 0.062, 10)
        t.paint(OLIVE if k % 3 else BLACK).tube(a + Vector((0, 0, 0.42)), a + Vector((0, 0, 0.66)), 0.058, 10, 0.012)
    t.paint(OLIVE).blk((0.72, 0.24, -0.98), (0.42, 0.24, 0.34), 0.02)
    t.paint(YELLOW).blk((0.72, 0.363, -0.98), (0.26, 0.006, 0.06), 0)
    rider(t, 0.68, 0.12, 0.05, 0, 0.34)
    rider(t, -0.66, 0.12, -0.12, 25, 0.62)
    points = roof_gun(t, 0.92, 0.68, 0.45)
    mast(t, -1.05, 0.62, -1.15, 1.5)
    t.paint(SHADE, CAMO).tap((0, 0.08, 1.15), (0.6, 0.7), (0.46, 0.4), 0.58, -0.15, 0.03)
    gunner_sight(t, 0.42, 0.72, 0.72, 0.6)
    barrel(t, (0, 0.38, 1.35), (0, 0.38, 6.4), 0.125, 0.5, sleeve=False, evac=0.0, brake=True)
    for q in (0.3, 0.6):
        z = 1.35 + 5.05 * q
        t.moving(RECOIL, 1, -0.5, 0.0).paint(SHADE, CAMO).tube((0, 0.38, z), (0, 0.38, z + 0.12), 0.15, 14)
    t.still()
    return (0, 1.15, -0.8), {"gun": (0, 0.38, 6.4), **points}


def apc(h, t):
    places = (-2.55, -1.05, 0.85, 2.35)
    wheel_run(h, places, 3.0, 0.55, 0.36, 2)
    axles(h, places, 3.0, 0.55)
    h.paint(DEEP, CAMO).prof([(-3.2, 0.42), (2.7, 0.42), (3.1, 0.75), (-3.3, 0.75)], -0.95, 0.95)
    low = [(-1.1, 2.95), (1.1, 2.95), (1.15, 1.8), (1.15, -3.3), (-1.15, -3.3), (-1.15, 1.8)]
    waist = [(-1.2, 3.48), (1.2, 3.48), (1.42, 1.8), (1.42, -3.38), (-1.42, -3.38), (-1.42, 1.8)]
    roof = [(-0.95, 1.9), (0.95, 1.9), (1.08, 1.0), (1.08, -3.3), (-1.08, -3.3), (-1.08, 1.0)]
    h.paint(BODY, CAMO).plan([(0.68, low), (1.12, waist), (2.0, roof)], 0.025)
    R = 2.0
    pit(h, R, 0.6, 0.45)
    mark(h, (0, 1.99, -2.05), 1.75, 1.9)
    for s in (-1, 1):
        h.paint(BODY, SIDE).blk((s * 0.4, 2.05, -2.05), (0.68, 0.05, 1.5), 0.012)       # troop hatches
        h.paint(STEEL)
        for z in (-2.55, -1.55):
            h.blk((s * 0.77, 2.075, z), (0.1, 0.05, 0.14), 0)
        h.blk((s * 0.12, 2.09, -2.05), (0.04, 0.035, 0.26), 0)
        # Leaning side: armour squares with bolts, firing ports, stowage.
        lean = math.degrees(math.atan2(0.34, 0.88))
        for k in range(5):
            z = 1.1 - 0.95 * k
            h.at(s * 1.255, 1.55, z, roll=s * lean)
            h.paint(LIGHT if k % 2 else BODY, CAMO).blk((0, 0, 0), (0.05, 0.56, 0.84), 0.012)
            h.paint(STEEL_D)
            for a in (-0.2, 0.2):
                for b in (-0.34, 0.34):
                    h.blk((s * 0.03, a, b), (0.02, 0.04, 0.04), 0)
            if k in (2, 3, 4):
                h.paint(SHADE, CAMO).blk((s * 0.035, 0.08, 0), (0.04, 0.17, 0.22), 0.01)
                h.paint(BLACK).blk((s * 0.06, 0.08, 0), (0.01, 0.07, 0.07), 0)
        h.at()
        h.paint(DEEP, CAMO)
        for z in places:                                # arches over the wheels
            h.tap((s * 1.33, 1.07, z), (0.24, 1.2), (0.2, 0.95), 0.07, 0, 0)
        h.paint(CANVAS).blk((s * 1.2, 1.94, -2.7), (0.2, 0.18, 0.9), 0.04)
        h.paint(WEBBING).blk((s * 1.2, 1.94, -2.5), (0.21, 0.19, 0.04), 0).blk((s * 1.2, 1.94, -2.95), (0.21, 0.19, 0.04), 0)
        h.paint(STEEL_D).rod([(s * 1.1, 2.0, 0.6), (s * 1.1, 2.12, 0.55), (s * 1.1, 2.12, -0.75), (s * 1.1, 2.0, -0.8)], 0.018, 5)
        # Lamps in guards, hooks, tail lamps.
        h.paint(SHADE, CAMO).tube((s * 0.82, 1.36, 3.0), (s * 0.82, 1.36, 3.2), 0.12, 12)
        h.paint(rgb("e2dcba")).tube((s * 0.82, 1.36, 3.2), (s * 0.82, 1.36, 3.215), 0.095, 12)
        h.paint(STEEL).blk((s * 0.6, 0.98, 3.36), (0.05, 0.16, 0.16), 0.01)
        h.paint(RED).blk((s * 1.1, 1.3, -3.4), (0.12, 0.09, 0.04), 0)
        mast(h, s * 0.98, 1.98, -3.12, 1.6)
        for x, turn in ((0.24, 8), (0.74, 24)):          # windows with armour lids raised over them
            h.at(s * x, 1.72, 2.26 - (x - 0.24) * 0.1, yaw=s * turn * 0.4, pitch=61)
            h.paint(BLACK).blk((0, 0, 0), (0.42, 0.03, 0.3), 0)
            h.paint(GLASS).blk((0, 0.02, 0), (0.36, 0.02, 0.24), 0)
        h.at()
        h.paint(LIGHT, CAMO).blk((s * 0.5, 1.98, 2.02), (0.8, 0.035, 0.24), 0.008)
    h.paint(RUSTY).tube((1.2, 1.78, 0.5), (1.2, 1.78, 1.55), 0.085, 12)                # exhaust under its guard
    h.paint(STEEL_D)
    for k in range(6):
        h.tube((1.2, 1.78, 0.6 + 0.17 * k), (1.2, 1.78, 0.63 + 0.17 * k), 0.11, 10)
    h.paint(STEEL).tube((-0.6, 1.0, 3.42), (0.6, 1.0, 3.42), 0.05, 8)
    h.at(0, 1.3, 3.18, pitch=33)                         # trim board folded on the nose
    h.paint(LIGHT, CAMO).blk((0, 0.03, 0), (1.2, 0.04, 0.5), 0.012)
    h.paint(DEEP, CAMO).blk((0, 0.053, 0), (0.02, 0.006, 0.48), 0)
    h.at()
    h.paint(SHADE, CAMO).blk((0, 1.3, -3.4), (0.95, 1.05, 0.06), 0.02)                 # back door
    h.paint(STEEL).blk((0.34, 1.3, -3.45), (0.05, 0.22, 0.05), 0)
    shut_hatch(h, -0.52, R, 1.42, 0.27, 3)
    louvre(h, 0.5, R + 0.01, 1.35, 0.72, 0.72, 7)
    tools(h, -1.0, 2.02, -0.35, -1)
    # Remote gun station.
    t.paint(SHADE, CAMO).tube((0, -0.02, 0), (0, 0.14, 0), 0.46, 20, 0.42)
    t.paint(STEEL_D).bolts([(math.cos(math.tau * k / 10) * 0.37, 0.14, math.sin(math.tau * k / 10) * 0.37) for k in range(10)], 0.02, 0.015)
    for s in (-1, 1):
        t.paint(BODY, CAMO).prof([(-0.22, 0.14), (0.26, 0.14), (0.18, 0.5), (-0.1, 0.5)], s * 0.2 - 0.025, s * 0.2 + 0.025, 0.01)
    t.paint(OLIVE).blk((0.36, 0.34, -0.02), (0.24, 0.3, 0.44), 0.015)
    t.paint(YELLOW).blk((0.36, 0.493, -0.02), (0.14, 0.006, 0.06), 0)
    t.paint(STEEL_D).rod([(0.3, 0.46, 0.1), (0.18, 0.5, 0.14), (0.06, 0.42, 0.14)], 0.035, 6)
    t.paint(BODY, CAMO).blk((-0.34, 0.42, 0.06), (0.2, 0.26, 0.3), 0.02)
    t.paint(BLACK).blk((-0.34, 0.42, 0.215), (0.16, 0.2, 0.02), 0)
    t.paint(LENS).blk((-0.34, 0.46, 0.228), (0.1, 0.09, 0.01), 0).blk((-0.34, 0.36, 0.228), (0.06, 0.05, 0.01), 0)
    t.moving(RECOIL, 1, -0.12, 0.0)
    t.paint(GUN).blk((0, 0.36, 0.02), (0.17, 0.2, 0.72), 0.015)
    t.paint(GUN).tube((0, 0.36, 0.36), (0, 0.36, 0.84), 0.07, 10)
    t.paint(STEEL).tube((0, 0.36, 0.84), (0, 0.36, 1.5), 0.042, 10)
    t.paint(STEEL_D).tube((0, 0.36, 1.38), (0, 0.36, 1.52), 0.06, 10)
    t.still()
    return (0, 2.0, 0.6), {"gun": (0, 0.36, 1.52)}


def ifv(h, t):
    L, W, TW, D, G = 6.4, 3.2, 0.5, 1.75, 2.1
    track_run(h, L, W, TW, 6, 0.33)
    hull(h, L, 1.13, D, G)
    pit(h, D, 0.2, 0.92)
    front(h, L, 1.13, D, G, 0.9)
    back(h, L, 1.13, 0.72)
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.1, s * 1.5))
        h.paint(BODY, CAMO).prof([(-3.1, 1.12), (1.9, 1.12), (0.95, 1.62), (-3.1, 1.62)], x0, x1, 0.025)
        for k in range(6):                              # armour over the running gear
            z = 2.1 - 0.88 * k
            h.paint(LIGHT if k % 2 else BODY, CAMO).tap((s * 1.6, 0.52, z), (0.08, 0.84), (0.07, 0.84), 0.6, 0, 0.015)
            if k:
                h.paint(BODY if k % 2 else LIGHT, CAMO).blk((s * 1.53, 1.38, z), (0.07, 0.42, 0.84), 0.015)
            h.paint(STEEL_D)
            for q in (-0.28, 0.28):
                h.blk((s * 1.65, 0.66, z + q), (0.03, 0.05, 0.05), 0).blk((s * 1.65, 0.98, z + q), (0.03, 0.05, 0.05), 0)
        h.at(s * 1.35, 1.1, 2.4, pitch=18)
        h.paint(SHADE, CAMO).blk((0, 0, 0.1), (0.54, 0.045, 0.8), 0.01)
        h.at()
        mark(h, (s * 1.3, 1.62, -2.2), 0.38, 1.4)
        h.paint(CANVAS if s > 0 else CANVAS_L).blk((s * 1.32, 1.72, -0.6), (0.3, 0.2, 1.1), 0.04)
        h.paint(WEBBING).blk((s * 1.32, 1.72, -0.35), (0.31, 0.21, 0.04), 0).blk((s * 1.32, 1.72, -0.85), (0.31, 0.21, 0.04), 0)
        h.paint(SHADE, CAMO).blk((s * 0.44, 1.79, -1.85), (0.76, 0.07, 1.15), 0.015)    # troop hatches
        h.paint(STEEL).blk((s * 0.12, 1.84, -1.85), (0.04, 0.035, 0.26), 0)
        for z in (-2.3, -1.4):
            h.blk((s * 0.83, 1.81, z), (0.1, 0.06, 0.14), 0)
    mark(h, (0, 1.74, -2.75), 1.9, 0.5)
    shut_hatch(h, -0.6, 1.62, 1.35, 0.26, 3)
    louvre(h, 0.5, 1.7, 1.2, 0.85, 0.75, 8)
    tools(h, 1.32, 1.65, 0.45)
    h.paint(SHADE, CAMO).blk((0, 1.15, -3.22), (1.5, 1.1, 0.07), 0.02)                 # ramp
    h.paint(DEEP, CAMO).blk((0, 1.15, -3.26), (0.7, 0.8, 0.02), 0)
    # Turret for two.
    foot = [(-0.55, 1.0), (0.55, 1.0), (0.95, 0.4), (0.95, -0.95), (-0.95, -0.95), (-0.95, 0.4)]
    roof = [(-0.4, 0.5), (0.4, 0.5), (0.7, 0.2), (0.7, -0.85), (-0.7, -0.85), (-0.7, 0.2)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.05, 0), 0.92, 22)
    t.paint(LIGHT, CAMO).plan([(0.03, foot), (0.22, [(x * 1.04, z * 1.04) for x, z in foot]), (0.65, roof)], 0.02)
    mark(t, (0, 0.65, -0.62), 1.35, 0.42)
    cupola(t, 0.35, 0.65, -0.08, 0.72, 6)
    shut_hatch(t, -0.35, 0.65, -0.1, 0.22, 2)
    gunner_sight(t, 0.02, 0.62, 0.34, 0.62)
    for k in range(3):
        t.paint(BODY if k % 2 else SHADE, CAMO).tap((0.95, 0.12, 0.2 - 0.42 * k), (0.12, 0.38), (0.09, 0.38), 0.38, 0, 0.012)
        a = Vector((0.88, 0.42, 0.1 + 0.15 * k))
        d = Vector((1, 0.55, 0.7)).normalized()
        t.paint(STEEL_D).tube(a, a + d * 0.2, 0.05, 8)
        t.paint(BLACK).tube(a + d * 0.2, a + d * 0.205, 0.038, 6)
    # Twin missile box on the left.
    t.paint(OLIVE).blk((-1.2, 0.5, 0.1), (0.46, 0.46, 1.4), 0.025)
    t.paint(STEEL_D)
    for z in (-0.35, 0.5):
        t.blk((-1.2, 0.5, z), (0.48, 0.48, 0.05), 0.01)
    for y in (0.39, 0.61):
        t.paint(SHADE, CAMO).tube((-1.2, y, 0.79), (-1.2, y, 0.83), 0.115, 14)
        t.paint(BLACK).tube((-1.2, y, 0.83), (-1.2, y, 0.835), 0.09, 12)
    t.paint(YELLOW).blk((-1.2, 0.732, 0.1), (0.3, 0.006, 0.05), 0)
    t.paint(STEEL).tube((-0.95, 0.4, 0.1), (-0.8, 0.4, 0.1), 0.08, 10)
    bedroll(t, 0.0, 0.3, -1.06, 1.3, 0.12, CANVAS_L)
    mast(t, 0.6, 0.6, -0.78, 1.5)
    t.paint(SHADE, CAMO).tap((0.12, 0.14, 0.88), (0.46, 0.34), (0.36, 0.24), 0.4, -0.03, 0.02)
    t.moving(RECOIL, 1, -0.16, 0.0)
    a, b = Vector((0.12, 0.35, 0.95)), Vector((0.12, 0.35, 3.3))
    t.paint(SHADE, CAMO).tube(a, a.lerp(b, 0.14), 0.11, 12, 0.09)
    t.paint(STEEL).tube(a, b, 0.052, 12, 0.045)
    t.paint(GUN).tube(a.lerp(b, 0.14), a.lerp(b, 0.4), 0.072, 12, 0.062)
    for k in range(4):
        q = 0.9 + 0.024 * k
        t.paint(STEEL_D).tube(a.lerp(b, q), a.lerp(b, q + 0.013), 0.085, 12)
    t.paint(BLACK).tube(b, b + Vector((0, 0, 0.005)), 0.03, 8)
    t.still()
    return (0, 1.75, 0.2), {"gun": (0.12, 0.35, 3.3)}


def scout_car(h, t):
    places = (-1.5, 1.45)
    wheel_run(h, places, 2.4, 0.55, 0.34)
    axles(h, places, 2.4, 0.55)
    h.paint(DEEP, CAMO).blk((0, 0.62, 0), (1.5, 0.3, 4.3), 0.02)
    h.paint(BODY, CAMO).tap((0, 0.62, 1.5), (1.75, 1.6), (1.55, 1.4), 0.62, 0.0, 0.035)
    mark(h, (0, 1.23, 1.62), 1.35, 1.0)
    louvre(h, 0, 1.29, 1.55, 0.62, 0.5, 5)
    for k in range(7):
        h.paint(STEEL_D).blk((-0.39 + k * 0.13, 0.92, 2.27), (0.05, 0.36, 0.05), 0)
    for z in places:
        for s in (-1, 1):
            h.paint(SHADE, CAMO).tap((s * 1.0, 1.08, z), (0.4, 1.25), (0.36, 0.9), 0.14, 0, 0.02)
            h.paint(RUBBER).blk((s * 1.0, 0.78, z - 0.66), (0.34, 0.4, 0.02), 0)
    base = [(-0.98, 0.85), (0.98, 0.85), (1.05, -1.6), (-1.05, -1.6)]
    h.paint(BODY, CAMO).plan([(0.62, base), (1.2, base), (1.88, [(-0.72, 0.22), (0.72, 0.22), (0.78, -1.5), (-0.78, -1.5)])], 0.025)
    pit(h, 1.88, -0.8, 0.42)
    h.paint(BODY, CAMO).tap((0, 0.62, -1.9), (2.0, 0.9), (1.8, 0.8), 0.68, 0, 0.03)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.05, s * 0.78))
        h.paint(BLACK).solid([[(x0, 1.24, 0.73), (x1, 1.24, 0.73), (x1, 1.24, 0.845), (x0, 1.24, 0.845)], [(x0, 1.82, 0.2), (x1 * 0.93, 1.82, 0.2), (x1 * 0.93, 1.82, 0.31), (x0, 1.82, 0.31)]])
        x0, x1 = sorted((s * 0.09, s * 0.74))
        h.paint(GLASS).solid([[(x0, 1.29, 0.7), (x1, 1.29, 0.7), (x1, 1.29, 0.82), (x0, 1.29, 0.82)], [(x0, 1.77, 0.26), (x1 * 0.93, 1.77, 0.26), (x1 * 0.93, 1.77, 0.37), (x0, 1.77, 0.37)]])
        h.paint(BLACK).tube((s * 0.15, 1.27, 0.87), (s * 0.55, 1.52, 0.63), 0.012, 4)
        for z in (-0.95, -0.15):
            h.paint(BLACK).tap((s * 0.955, 1.25, z), (0.1, 0.6), (0.1, 0.53), 0.47, 0, 0)
            h.paint(GLASS).tap((s * 0.965, 1.29, z), (0.1, 0.5), (0.1, 0.44), 0.38, 0, 0)
            h.paint(DEEP, CAMO).blk((s * 1.035, 0.92, z - 0.36), (0.012, 0.5, 0.02), 0)
            h.paint(STEEL).blk((s * 1.045, 1.1, z - 0.22), (0.03, 0.03, 0.13), 0)
        h.paint(SHADE, CAMO).tube((s * 0.68, 0.98, 2.2), (s * 0.68, 0.98, 2.3), 0.13, 14)
        h.paint(rgb("e2dcba")).tube((s * 0.68, 0.98, 2.3), (s * 0.68, 0.98, 2.315), 0.1, 12)
        h.paint(rgb("d98a2b")).blk((s * 0.68, 1.16, 2.27), (0.12, 0.05, 0.05), 0)
        h.paint(STEEL_D).tube((s * 0.95, 1.3, 0.72), (s * 1.12, 1.42, 0.74), 0.014, 5)
        h.paint(BLACK).blk((s * 1.14, 1.45, 0.74), (0.13, 0.18, 0.04), 0.01)
        h.paint(STEEL_D).blk((s * 1.02, 0.52, -0.5), (0.18, 0.05, 1.3), 0.01)          # running board
        h.paint(RED).blk((s * 0.86, 1.08, -2.36), (0.13, 0.09, 0.04), 0)
        mast(h, s * 0.85, 1.28, -2.12, 1.5)
        jerrycan(h, s * 0.82, 1.3, -1.78, 0, OLIVE)
    # Bull bar with a winch, bumpers.
    h.paint(STEEL).rod([(-0.55, 0.62, 2.34), (-0.55, 1.12, 2.36), (0.55, 1.12, 2.36), (0.55, 0.62, 2.34)], 0.03, 7).tube((-0.8, 0.72, 2.3), (0.8, 0.72, 2.3), 0.045, 8)
    h.paint(STEEL_D).tube((-0.2, 0.62, 2.28), (0.2, 0.62, 2.28), 0.075, 10)
    h.paint(STEEL_D).blk((0, 0.75, -2.41), (1.7, 0.14, 0.08), 0.02)
    h.paint(WHITE).blk((0, 0.75, -2.455), (0.4, 0.1, 0.01), 0)
    h.paint(RUBBER).tube((0.25, 1.34, -2.05), (0.25, 1.5, -2.05), 0.34, 18, bevel=0.03)
    h.paint(SHADE, CAMO).tube((0.25, 1.5, -2.05), (0.25, 1.52, -2.05), 0.19, 12)
    bedroll(h, -0.42, 1.44, -2.12, 0.62, 0.13, CANVAS_L)
    h.paint(OLIVE).blk((-0.45, 1.42, -1.8), (0.42, 0.26, 0.24), 0.02)
    tools(h, 0.5, 1.92, -0.3)
    # Gun ring with the gunner behind his shields.
    t.paint(SHADE, CAMO).ring((0, -0.03, 0), 0.44, 0.1, 22, 0.11)
    t.paint(BLACK).tube((0, -0.02, 0), (0, 0.0, 0), 0.36, 16)
    commander(t, 0, 0.0, -0.05, RIDER)
    for s in (-1, 1):
        t.paint(BODY, CAMO).blk((s * 0.41, 0.26, 0.05), (0.04, 0.36, 0.62), 0.01)
        x0, x1 = sorted((s * 0.08, s * 0.43))
        t.paint(BODY, CAMO).solid([[(x0, 0.06, 0.4), (x1, 0.06, 0.34), (x1, 0.06, 0.38), (x0, 0.06, 0.44)], [(x0, 0.62, 0.3), (x1, 0.62, 0.24), (x1, 0.62, 0.28), (x0, 0.62, 0.34)]], 0.008)
        t.paint(GLASS).blk((s * 0.26, 0.48, 0.345), (0.18, 0.1, 0.03), 0)
        t.paint(STEEL_D).bolts([(s * 0.41, 0.44, z) for z in (-0.18, 0.05, 0.28)], 0.015, 0.012)
    t.paint(STEEL_D).tube((0, 0.06, 0.4), (0, 0.32, 0.4), 0.04, 8)
    t.moving(RECOIL, 1, -0.08, 0.0)
    t.paint(GUN).blk((0, 0.39, 0.42), (0.11, 0.14, 0.5), 0.012)
    t.paint(STEEL).tube((0, 0.4, 0.65), (0, 0.4, 1.6), 0.03, 8)
    t.paint(GUN).tube((0, 0.4, 0.65), (0, 0.4, 1.1), 0.048, 10)
    t.paint(STEEL_D).tube((0, 0.4, 1.5), (0, 0.4, 1.62), 0.042, 8, 0.052)
    t.still()
    t.paint(OLIVE).blk((0.19, 0.34, 0.46), (0.18, 0.2, 0.28), 0.012)
    t.paint(YELLOW).blk((0.1, 0.44, 0.46), (0.09, 0.025, 0.1), 0)
    return (0, 1.9, -0.8), {"gun": (0, 0.4, 1.62)}


def spg(h, t):
    L, W, TW, D, G = 6.8, 3.4, 0.55, 1.35, 1.7
    track_run(h, L, W, TW, 7, 0.33)
    hull(h, L, 1.18, D, G)
    pit(h, D, -1.3, 1.3)
    front(h, L, 1.18, D, G, 0.95)
    guards(h, L, W, TW, 1.0, ((1.75, 1.0), (0.65, 1.0)), 0, 0)
    shut_hatch(h, -0.6, D, 1.4, 0.27, 3)
    louvre(h, 0.45, D + 0.01, 1.15, 1.05, 0.85, 9)
    tools(h, 1.42, 1.28, 1.2)
    cable(h, [(-1.1, D + 0.02, 1.4), (-1.12, D + 0.02, 0.9), (-1.1, D + 0.02, 0.1)])
    h.paint(STEEL).tube((-0.35, 1.0, 2.7), (0, 1.75, 2.3), 0.04, 8).tube((0.35, 1.0, 2.7), (0, 1.75, 2.3), 0.04, 8)   # barrel rest
    h.paint(STEEL_D).rod([(-0.2, 1.92, 2.22), (-0.12, 1.76, 2.28), (0.12, 1.76, 2.28), (0.2, 1.92, 2.22)], 0.04, 7)
    for s in (-1, 1):                                    # spades folded up behind
        h.paint(STEEL).tap((s * 0.62, 0.15, -3.32), (0.7, 0.08), (0.7, 0.08), 0.6, 0.05, 0.012)
        h.paint(STEEL_D)
        for k in range(3):
            h.tap((s * 0.62 - 0.22 + 0.22 * k, 0.05, -3.33), (0.06, 0.06), (0.12, 0.08), 0.14, 0, 0)
        h.tube((s * 0.62, 0.7, -3.3), (s * 0.62, 1.05, -3.3), 0.05, 8)
        h.paint(RED).blk((s * 1.06, 1.1, -3.42), (0.1, 0.07, 0.05), 0)
    foot = [(-1.1, 1.3), (1.1, 1.3), (1.42, 0.75), (1.42, -1.75), (-1.42, -1.75), (-1.42, 0.75)]
    roof = [(-0.95, 0.85), (0.95, 0.85), (1.2, 0.45), (1.2, -1.65), (-1.2, -1.65), (-1.2, 0.45)]
    t.paint(SHADE, CAMO).tube((0, -0.03, 0), (0, 0.06, 0), 1.3, 26)
    t.paint(BODY, CAMO).plan([(0.04, foot), (0.5, [(x * 1.02, z * 1.02) for x, z in foot]), (1.34, roof)], 0.025)
    R = 1.34
    mark(t, (0, R, 0.12), 1.95, 0.6)
    seams(t, R, [(-1.15, -0.25, 1.15, -0.25), (-1.15, -1.25, 1.15, -1.25)])
    t.paint(SHADE, CAMO).bolts([(s * 1.1, R, 0.3 - 0.4 * k) for s in (-1, 1) for k in range(5)], 0.028, 0.02)
    cupola(t, 0.62, R, -0.72, 1.0)
    shut_hatch(t, -0.62, R, -0.72, 0.32)
    points = roof_gun(t, -0.62, R + 0.08, -0.28)
    gunner_sight(t, -0.6, R, 0.6, 0.8)
    lean = math.degrees(math.atan2(0.25, 0.84))
    for s in (-1, 1):
        for k in range(3):
            z = 0.35 - 0.78 * k
            t.at(s * 1.35, 0.9, z, roll=s * lean)
            t.paint(LIGHT if k % 2 else SHADE, CAMO).blk((0, 0, 0), (0.12, 0.56, 0.7), 0.018)
            t.paint(DEEP, CAMO).blk((s * 0.063, 0.12, 0), (0.008, 0.02, 0.64), 0)
            t.paint(STEEL).blk((s * 0.07, 0.17, -0.18), (0.02, 0.09, 0.05), 0).blk((s * 0.07, 0.17, 0.18), (0.02, 0.09, 0.05), 0)
        t.at()
        dischargers(t, s * 1.14, 1.06, 0.38, s)
        t.paint(STEEL).blk((s * 1.08, R + 0.04, 0.4), (0.04, 0.1, 0.12), 0)
    t.paint(SHADE, CAMO).blk((0, 0.72, -1.76), (1.0, 0.95, 0.07), 0.02)                 # ammunition door
    t.paint(STEEL).blk((0.36, 0.72, -1.81), (0.05, 0.24, 0.05), 0)
    for s in (-1, 1):
        t.paint(CANVAS if s > 0 else OLIVE).blk((s * 0.95, 0.62, -1.88), (0.62, 0.5, 0.24), 0.035)
        t.paint(WEBBING).blk((s * 0.95, 0.62, -1.88), (0.05, 0.52, 0.26), 0)
    mast(t, -1.02, R - 0.02, -1.5, 1.6)
    t.paint(SHADE, CAMO).tap((0, 0.35, 1.2), (0.95, 0.7), (0.8, 0.45), 0.85, -0.1, 0.03)
    a, b = Vector((0, 0.82, 1.42)), Vector((0, 2.05, 6.6))
    d = (b - a).normalized()
    up = Vector((0, d.z, -d.y))
    for q in (-1, 1):                                    # recoil cylinders over and under
        t.paint(STEEL_L).tube(a + up * 0.24 * q - d * 0.1, a + up * 0.24 * q + d * 1.0, 0.07, 10)
    t.paint(SHADE, CAMO).tube(a + d * 0.75, a + d * 0.95, 0.24, 14)
    barrel(t, a, b, 0.15, 0.62, sleeve=False, evac=0.4, brake=True)
    return (0, 1.35, -1.3), {"gun": tuple(b), **points}


def mortar(h, t):
    """Open-topped carrier with a short fat tube pointing up and its crew."""
    L, W, TW, D, G = 5.4, 3.0, 0.5, 1.2, 1.5
    track_run(h, L, W, TW, 5, 0.33)
    hull(h, L, 1.03, D, G)
    front(h, L, 1.03, D, G, 0.8)
    back(h, L, 1.03, 0.72)
    guards(h, L, W, TW, 1.0, ((1.35, 0.8),), 0, 0)
    shut_hatch(h, -0.5, D, 1.4, 0.24, 3)
    louvre(h, 0.45, D + 0.01, 1.4, 0.85, 0.6, 7)
    h.paint(DEEP, CAMO).blk((0, 1.22, -0.75), (1.9, 0.06, 3.1), 0)
    h.paint(STEEL_D)
    for k in range(10):
        h.blk((0, 1.255, -2.2 + 0.32 * k), (1.86, 0.012, 0.03), 0)
    for s in (-1, 1):
        h.paint(BODY, CAMO).tap((s * 1.06, 1.15, -0.75), (0.16, 3.35), (0.12, 3.25), 0.66, 0, 0.015)
        mark(h, (s * 1.07, 1.81, -0.75), 0.28, 3.2)
        for k in range(6):                               # ribs outside
            h.paint(SHADE, CAMO).blk((s * 1.15, 1.48, -2.25 + 0.6 * k), (0.06, 0.6, 0.07), 0)
        for k in range(6):                               # bombs along the wall
            a = Vector((s * 0.84, 1.26, -0.15 + k * 0.17))
            h.paint(OLIVE).tube(a + Vector((0, 0.1, 0)), a + Vector((0, 0.28, 0)), 0.045, 10, 0.075).tube(a + Vector((0, 0.28, 0)), a + Vector((0, 0.42, 0)), 0.075, 10, 0.02)
            h.paint(STEEL_D).tube(a, a + Vector((0, 0.1, 0)), 0.055, 8, 0.03)
        h.paint(CANVAS_D).blk((s * 0.84, 1.42, -1.95), (0.24, 0.1, 0.7), 0.03)            # benches
        h.paint(STEEL_D).blk((s * 0.84, 1.3, -1.95), (0.2, 0.14, 0.06), 0)
        h.paint(OLIVE).blk((s * 0.8, 1.34, -1.35), (0.3, 0.18, 0.34), 0.012)
        jerrycan(h, s * 1.28, 1.03, -0.05, 0, OLIVE)
    h.paint(BODY, CAMO).blk((0, 1.48, 0.92), (2.2, 0.64, 0.14), 0.015)
    h.paint(BODY, CAMO).blk((0, 1.42, -2.36), (2.2, 0.5, 0.12), 0.015)
    h.paint(DEEP, CAMO).blk((0, 1.42, -2.425), (0.8, 0.46, 0.01), 0)
    bedroll(h, 0, 1.82, 0.98, 1.5, 0.12, CANVAS_L)
    rider(h, 0.6, 1.25, -2.0, 0, 0.55)
    tools(h, -1.27, 1.04, -1.2, -1)
    mast(h, 0.95, 1.78, 0.75, 1.5)
    # Mortar on its turntable.
    t.paint(SHADE, CAMO).tube((0, 0.0, 0), (0, 0.12, 0), 0.68, 22)
    t.paint(STEEL_L).ring((0, 0.11, 0), 0.6, 0.12, 22, 0.02)
    a, b = Vector((0, 0.2, -0.45)), Vector((0, 1.72, 0.92))
    d = (b - a).normalized()
    for s in (-1, 1):
        t.paint(STEEL).tube((s * 0.45, 0.12, 0.5), a.lerp(b, 0.57) + Vector((s * 0.12, 0, 0)), 0.045, 8)
        t.paint(STEEL_L).tube((s * 0.42, 0.24, 0.52), (s * 0.31, 0.6, 0.46), 0.065, 8)
    t.paint(STEEL).tube((-0.4, 0.4, 0.5), (0.4, 0.4, 0.5), 0.03, 6)
    t.paint(BLACK).ring((0.45, 0.5, 0.3), 0.11, 0.025, 12, 0.02)
    t.moving(RECOIL, 1, -d.z * 0.22, -d.y * 0.22)
    t.paint(STEEL_D).tube(a - d * 0.08, a + d * 0.25, 0.27, 16)
    t.paint(STEEL).tube(a, b, 0.19, 16)
    for q in (0.2, 0.26, 0.32, 0.38):                    # cooling ribs
        t.paint(STEEL_D).tube(a.lerp(b, q), a.lerp(b, q + 0.025), 0.225, 16)
    t.paint(SHADE, CAMO).tube(a.lerp(b, 0.52), a.lerp(b, 0.62), 0.25, 16)
    t.paint(STEEL).tube(a.lerp(b, 0.93), b, 0.235, 16)
    t.paint(BLACK).tube(b, b + d * 0.006, 0.15, 14)
    t.still()
    t.paint(GUN).blk((0.33, 0.95, 0.12), (0.14, 0.18, 0.2), 0.015)
    t.paint(LENS).blk((0.33, 1.0, 0.0), (0.08, 0.08, 0.05), 0)
    rider(t, -0.68, 0.0, -0.15, 65)                      # loader and gunner
    rider(t, 0.68, 0.0, -0.35, -30)
    return (0, 1.25, -0.8), {"gun": tuple(b)}


def mrl(h, t):
    """Truck with a slanted box of rocket tubes."""
    places = (-2.8, -1.65, 1.3, 2.7)
    wheel_run(h, places, 2.9, 0.52, 0.36, 2)
    axles(h, places, 2.9, 0.52)
    for s in (-1, 1):                                    # frame rails and cross members
        h.paint(DEEP, CAMO).blk((s * 0.45, 0.8, -0.1), (0.14, 0.3, 6.9), 0.015)
        h.paint(SHADE, CAMO).tap((s * 1.24, 1.05, -2.22), (0.4, 2.3), (0.38, 2.1), 0.1, 0, 0.015)
        h.paint(STEEL).tube((s * 1.15, 0.75, 0.0), (s * 1.15, 0.75, 0.8), 0.24, 16, bevel=0.03)
        for z in (0.15, 0.65):
            h.paint(STEEL_D).tube((s * 1.15, 0.75, z - 0.02), (s * 1.15, 0.75, z + 0.02), 0.25, 16)
        h.paint(BODY, CAMO).blk((s * 1.05, 1.29, 0.35), (0.5, 0.42, 0.8), 0.02)
        h.paint(DEEP, CAMO).blk((s * 1.303, 1.29, 0.35), (0.008, 0.38, 0.02), 0)
        h.paint(STEEL).blk((s * 1.31, 1.4, 0.2), (0.02, 0.08, 0.05), 0).blk((s * 1.31, 1.4, 0.5), (0.02, 0.08, 0.05), 0)
        h.paint(STEEL).tube((s * 1.1, 0.25, -3.45), (s * 1.1, 1.0, -3.45), 0.065, 10)    # legs
        h.paint(STEEL_L).tube((s * 1.1, 0.25, -3.45), (s * 1.1, 0.6, -3.45), 0.045, 8)
        h.paint(STEEL_D).tube((s * 1.1, 0.2, -3.45), (s * 1.1, 0.25, -3.45), 0.16, 12)
        h.paint(RED).blk((s * 0.8, 0.86, -3.6), (0.16, 0.09, 0.05), 0)
        h.paint(RUBBER).blk((s * 1.24, 0.7, -3.42), (0.36, 0.42, 0.02), 0)
        h.paint(SHADE, CAMO).tap((s * 1.32, 1.07, 2.0), (0.3, 2.5), (0.26, 2.3), 0.07, 0, 0.012)
    for k in range(6):
        h.paint(STEEL_D).blk((0, 0.8, -3.3 + 1.05 * k), (0.8, 0.14, 0.1), 0)
    h.paint(BODY, CAMO).blk((0, 1.02, -1.35), (2.5, 0.14, 4.4), 0.015)
    pit(h, 1.09, -1.2, 0.72)
    seams(h, 1.09, [(-1.2, -2.3, 1.2, -2.3), (-1.2, 0.0, 1.2, 0.0)])
    truck_front(h, 1.75, 3.6, 2.6, 0.62, 2.16, 2.3, 0.9)
    h.paint(RUBBER).tube((0.0, 1.1, 1.3), (0.0, 1.42, 1.3), 0.44, 20, bevel=0.03)
    h.paint(SHADE, CAMO).tube((0.0, 1.42, 1.3), (0.0, 1.44, 1.3), 0.24, 14)
    h.paint(RUSTY).tube((-1.0, 0.9, 1.62), (-1.0, 2.3, 1.62), 0.07, 10)                 # exhaust stack
    tools(h, 0.95, 1.52, 0.35)
    mast(h, 1.0, 2.14, 1.95, 1.5)
    up = Vector((0, 0.45, 1.0)).normalized()
    lift = Vector((0, up.z, -up.y))
    base = Vector((0, 0.62, -1.75))
    t.paint(SHADE, CAMO).tube((0, 0, 0), (0, 0.26, 0), 0.72, 22)
    t.paint(STEEL_D).bolts([(math.cos(math.tau * k / 12) * 0.62, 0.26, math.sin(math.tau * k / 12) * 0.62) for k in range(12)], 0.03, 0.02)
    for s in (-1, 1):
        t.paint(STEEL).tube((s * 0.5, 0.2, 0.3), base + up * 2.2 + Vector((s * 0.5, -0.1, 0)), 0.07, 10)
        t.paint(STEEL_L).tube((s * 0.5, 0.2, 0.3), Vector((s * 0.5, 0.2, 0.3)).lerp(base + up * 2.2 + Vector((s * 0.5, -0.1, 0)), 0.5), 0.1, 10)
        t.paint(BODY, CAMO).prof([(-1.0, 0.2), (0.2, 0.2), (-0.6, 0.75), (-1.1, 0.7)], s * 0.62 - 0.04, s * 0.62 + 0.04, 0.012)
    cols, rows, step = 6, 3, 0.39
    for x in range(cols):
        for y in range(rows):
            a = base + Vector(((x - (cols - 1) / 2) * step, 0, 0)) + lift * (y * step)
            e = a + up * 3.4
            t.paint(LIGHT if (x + y) % 2 else BODY, CAMO).tube(a, e, 0.185, 14 if y == rows - 1 else 10)
            t.paint(STEEL_D).tube(e - up * 0.06, e + up * 0.01, 0.196, 14)
            t.paint(BLACK).tube(e + up * 0.01, e + up * 0.012, 0.155, 12)
            t.paint(BLACK).tube(a, a - up * 0.006, 0.15, 10)
            if (x + 2 * y) % 5:                          # noses of the rockets still in
                t.paint(OLIVE).tube(e - up * 0.02, e + up * 0.02, 0.12, 12, 0.11)
                t.paint(RED if (x + y) % 3 else YELLOW).tube(e + up * 0.02, e + up * 0.12, 0.11, 12, 0.025)
    top = rows - 1 + 0.52
    for k in (0.4, 1.7, 3.0):                            # frames round the tubes
        c = base + up * k + lift * top * step
        t.paint(STEEL_D).tube(c + Vector((-1.19, 0, 0)), c + Vector((1.19, 0, 0)), 0.045, 6)
        for s in (-1, 1):
            t.tube(c + Vector((s * 1.17, 0, 0)), c + Vector((s * 1.17, 0, 0)) - lift * step * 2.95, 0.045, 6)
    c = base + up * 1.05 + lift * (top + 0.02) * step   # the side's panel lies on the tubes
    t.paint(LIGHT, SIDE).solid([[tuple(c + Vector((x, 0, 0)) + up * q + lift * v) for x, q in ((-0.85, -0.42), (0.85, -0.42), (0.85, 0.42), (-0.85, 0.42))] for v in (0.0, 0.05)], 0.012)
    left, right = (tuple(base + up * 3.45 + lift * step * y + Vector((x * step, 0, 0))) for x, y in ((-1.5, 2), (1.5, 1)))
    return (0, 1.1, -1.2), {"gun": left, "gun2": right}


def recovery_vehicle(h, _t):
    """No turret: a cab to one side and a crane lying over the deck."""
    L, W, TW, D, G = 6.8, 3.5, 0.62, 1.35, 1.5
    track_run(h, L, W, TW, 7)
    hull(h, L, 1.15, D, G)
    front(h, L, 1.15, D, G, 0.95, False)
    back(h, L, 1.15, 0.72)
    guards(h, L, W, TW, 1.02, ((0.4, 1.1), (-0.8, 1.1)), 3, 4, 0.26)
    foot = [(-1.3, 2.05), (0.15, 2.05), (0.3, 1.4), (0.3, -0.25), (-1.3, -0.25), (-1.42, 1.4)]
    roof = [(-1.05, 1.6), (0.0, 1.6), (0.1, 1.2), (0.1, -0.1), (-1.1, -0.1), (-1.15, 1.2)]
    h.paint(LIGHT, CAMO).plan([(1.3, foot), (1.55, foot), (2.15, roof)], 0.025)
    mark(h, (-0.52, 2.15, 0.25), 1.05, 0.6)
    shut_hatch(h, -0.5, 2.16, 1.0, 0.3, 4)
    for x in (-0.95, -0.2):
        h.at(x, 1.85, 1.84, pitch=53)
        h.paint(BLACK).blk((0, 0, 0), (0.54, 0.04, 0.38), 0)
        h.paint(GLASS).blk((0, 0.025, 0), (0.46, 0.02, 0.3), 0)
    h.at()
    # Crane: turntable, boom in two parts, ram, cable and hook behind.
    amber, amber_d = YELLOW, rgb("c4941c")
    h.paint(STEEL_D).tube((0.85, 1.35, 1.7), (0.85, 1.55, 1.7), 0.42, 20)
    h.paint(STEEL).bolts([(0.85 + math.cos(math.tau * k / 10) * 0.36, 1.55, 1.7 + math.sin(math.tau * k / 10) * 0.36) for k in range(10)], 0.025, 0.02)
    h.paint(amber).blk((0.85, 1.78, 1.7), (0.55, 0.5, 0.75), 0.035)
    h.paint(amber).blk((0.85, 2.02, -0.1), (0.34, 0.34, 3.4), 0.02)
    h.paint(amber_d).blk((0.85, 2.02, -2.3), (0.24, 0.24, 1.3), 0.015)
    h.paint(BLACK)
    for k in range(5):                                   # warning stripes on the boom's end
        h.blk((0.85, 2.142, -2.2 - 0.14 * k), (0.2, 0.006, 0.06), 0)
    h.paint(amber_d)
    for k in range(6):
        h.blk((0.85, 2.195, 1.2 - 0.5 * k), (0.3, 0.012, 0.05), 0)
    h.paint(STEEL_L).tube((0.85, 1.6, 1.3), (0.85, 1.86, 0.1), 0.05, 10)
    h.paint(STEEL).tube((0.85, 1.6, 1.3), (0.85, 1.75, 0.6), 0.08, 10)
    h.paint(STEEL_D).tube((0.75, 2.05, -2.98), (0.95, 2.05, -2.98), 0.13, 12)            # sheave
    h.tube((0.85, 1.95, -3.08), (0.85, 1.5, -3.08), 0.018, 6).tube((0.85, 2.2, 1.6), (0.85, 2.2, -2.95), 0.014, 5)
    h.paint(RED).blk((0.85, 1.46, -3.08), (0.16, 0.2, 0.12), 0.02)
    h.paint(STEEL).rod([(0.85, 1.36, -3.08), (0.85, 1.26, -3.08), (0.92, 1.2, -3.08), (0.97, 1.27, -3.08)], 0.026, 6)
    # Winch, its cable, spare wheels, blocks and tools on the deck.
    h.paint(STEEL).tube((-0.9, 1.55, -1.0), (0.1, 1.55, -1.0), 0.2, 16)
    h.paint(STEEL_D)
    for k in range(11):
        h.tube((-0.86 + 0.088 * k, 1.55, -1.0), (-0.82 + 0.088 * k, 1.55, -1.0), 0.235, 14)
    for x in (-0.98, 0.18):
        h.paint(SHADE, CAMO).tube((x - 0.03, 1.55, -1.0), (x + 0.03, 1.55, -1.0), 0.32, 18)
    louvre(h, -0.35, D + 0.02, -1.85, 1.2, 0.72, 7)
    for k in range(2):
        x = -0.75 + k * 0.72
        h.paint(RUBBER).tube((x, 1.37, -2.75), (x, 1.56, -2.75), 0.31, 20, bevel=0.03)
        h.paint(SHADE, CAMO).tube((x, 1.55, -2.75), (x, 1.58, -2.75), 0.22, 14)
        h.paint(STEEL).tube((x, 1.58, -2.75), (x, 1.62, -2.75), 0.08, 8)
    tools(h, 1.44, 1.34, -0.2)
    cable(h, [(-1.44, 1.34, 0.9), (-1.42, 1.34, 0.1), (-1.46, 1.34, -0.7), (-1.42, 1.34, -1.25)], 0.035)
    h.paint(rgb("d98a2b")).tube((-1.0, 2.17, -0.02), (-1.0, 2.3, -0.02), 0.07, 12, 0.06)  # beacon
    # Blade in front on two arms.
    h.paint(STEEL).solid([[(x, 0.3, z) for x, z in ((-1.65, 3.32), (1.65, 3.32), (1.65, 3.46), (-1.65, 3.46))],
                          [(x, 0.7, z) for x, z in ((-1.65, 3.28), (1.65, 3.28), (1.65, 3.38), (-1.65, 3.38))],
                          [(x, 1.12, z) for x, z in ((-1.65, 3.36), (1.65, 3.36), (1.65, 3.5), (-1.65, 3.5))]], 0.012)
    h.paint(STEEL_L).blk((0, 0.32, 3.46), (3.3, 0.1, 0.06), 0.01)
    for k in range(5):
        h.paint(STEEL_D).blk((-1.3 + 0.65 * k, 0.7, 3.27), (0.08, 0.72, 0.1), 0)
    for s in (-1, 1):
        h.paint(STEEL_D).tube((s * 0.9, 0.7, 2.9), (s * 0.9, 0.72, 3.32), 0.08, 10)
        h.paint(YELLOW).blk((s * 1.58, 1.13, 3.43), (0.14, 0.02, 0.13), 0)
    mast(h, -1.0, 2.12, 0.18, 1.5)
    return (0, 0, 0), {}


def supply_truck(h, _t):
    places = (-2.35, -1.25, 1.95)
    wheel_run(h, places, 2.6, 0.5, 0.34)
    axles(h, places, 2.6, 0.5)
    for s in (-1, 1):
        h.paint(DEEP, CAMO).blk((s * 0.42, 0.78, -0.1), (0.13, 0.28, 5.7), 0.015)
        h.paint(STEEL).tube((s * 0.98, 0.72, -0.3), (s * 0.98, 0.72, 0.5), 0.22, 16, bevel=0.03)
        for z in (-0.15, 0.35):
            h.paint(STEEL_D).tube((s * 0.98, 0.72, z - 0.02), (s * 0.98, 0.72, z + 0.02), 0.23, 16)
        h.paint(BODY, CAMO).blk((s * 1.15, 1.2, -0.95), (0.08, 0.42, 4.1), 0.012)      # dropsides
        for k in range(8):
            h.paint(SHADE, CAMO).blk((s * 1.2, 1.2, -2.85 + k * 0.54), (0.05, 0.42, 0.06), 0)
        for y in (1.08, 1.22, 1.35):
            h.paint(DEEP, CAMO).blk((s * 1.193, y, -0.95), (0.008, 0.015, 4.05), 0)
        h.paint(RED).blk((s * 1.0, 0.9, -3.02), (0.16, 0.09, 0.05), 0)
        h.paint(RUBBER).blk((s * 1.08, 0.7, -2.95), (0.34, 0.42, 0.02), 0)
        h.paint(SHADE, CAMO).tap((s * 1.19, 1.03, 1.95), (0.28, 1.15), (0.24, 0.95), 0.07, 0, 0.012)
    for k in range(5):
        h.paint(STEEL_D).blk((0, 0.78, -2.8 + 1.05 * k), (0.76, 0.12, 0.1), 0)
    h.paint(SHADE, CAMO).blk((0, 1.0, -0.95), (2.35, 0.12, 4.1), 0.01)
    truck_front(h, 1.2, 3.0, 2.35, 0.6, 2.08, 2.05, 0.8)
    # Canvas over hoops, sagging between them, laced to the sides.
    hoops, z0, z1 = 6, -2.65, 1.02
    arch = [(-1.1, 1.38), (-1.09, 1.72), (-1.02, 1.98), (-0.86, 2.18), (-0.62, 2.29), (0, 2.33), (0.62, 2.29), (0.86, 2.18), (1.02, 1.98), (1.09, 1.72), (1.1, 1.38)]
    rings = []
    for k in range(4 * (hoops - 1) + 1):
        sag = 1.0 - 0.032 * math.sin(math.pi * (k % 4) / 4)
        rings.append([(x * sag, 1.38 + (y - 1.38) * sag, z0 + (z1 - z0) * k / (4 * (hoops - 1))) for x, y in arch])
    h.paint(CANVAS_L).solid(rings)
    for k in range(hoops):
        z = z0 + (z1 - z0) * k / (hoops - 1)
        h.paint(CANVAS_D).rod([(x, y + 0.008, z) for x, y in arch], 0.024, 5)
    for s in (-1, 1):
        for k in range(14):
            z = z0 + 0.12 + 0.265 * k
            h.paint(WEBBING).tube((s * 1.12, 1.52, z), (s * 1.2, 1.38, z), 0.01, 4)
        h.paint(CANVAS_D).tube((s * 1.105, 1.52, z0), (s * 1.105, 1.52, z1), 0.018, 5)
    h.paint(CANVAS_D).solid([[(-0.7, 2.18, -2.66), (0.7, 2.18, -2.66), (0.7, 2.18, -2.72), (-0.7, 2.18, -2.72)],
                             [(-0.8, 2.0, -2.67), (0.8, 2.0, -2.67), (0.8, 2.0, -2.8), (-0.8, 2.0, -2.8)]], 0.02)     # flap rolled up
    h.paint(BLACK).blk((0, 1.72, -2.66), (1.7, 0.5, 0.02), 0)
    mark(h, (0, 2.32, -0.82), 0.9, 0.95)
    for x, w, c in ((-0.62, 0.7, WOOD), (0.2, 0.8, OLIVE)):
        h.paint(c).blk((x, 1.33, -2.78), (w, 0.46, 0.3), 0.015)
        h.paint(STEEL_D).blk((x, 1.33, -2.78), (0.04, 0.47, 0.31), 0)
        h.paint(WHITE if c == OLIVE else BLACK).blk((x - w * 0.27, 1.4, -2.935), (0.16, 0.1, 0.006), 0)
    jerrycan(h, 0.85, 1.08, -2.8, 0, OLIVE)
    h.paint(BODY, CAMO).blk((0, 0.98, -3.02), (2.3, 0.16, 0.08), 0.01)
    h.paint(WHITE).blk((-0.55, 0.98, -3.065), (0.4, 0.1, 0.008), 0)
    h.paint(RUSTY).tube((-0.92, 0.85, 1.1), (-0.92, 2.25, 1.1), 0.06, 10)
    mast(h, 0.9, 2.05, 1.4, 1.5)
    return (0, 0, 0), {}


CARS = {f.__name__: f for f in (light_tank, tank, heavy_tank, breakthrough_tank, tank_destroyer, apc, ifv, scout_car, spg, mortar, mrl,
                                recovery_vehicle, supply_truck)}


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
