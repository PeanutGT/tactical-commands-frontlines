"""Builds the parts of the 3D view's bridges in Blender and writes
art/models/bridge.glb; Bridges3D puts a bridge of any length and width
together from them.

    blender -b --factory-startup -P tools/blender/make_bridge.py

Units: cells (20 m). x runs along the bridge and a part is 1 long there (it is
stretched to its place), y = 0 is the top of the deck, z runs across.

  deck, deck_end     slab 1 wide, stretched to the bridge's width; _end breaks
                     off ragged at x = 1
  edge, edge_end     footway, parapet and girder along one side: z = 0 is the
                     bridge's outer face, the bridge lies towards -z
  dash               centre line of a wide deck
  post               pillar at a corner of the bridge, z as edge
  pier, nose         pier 1 wide, and its cutwater upstream and downstream
  chunk              piece of the fallen span, 1 wide

Colour per face corner: paint times baked ambient occlusion.
"""
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
from mathutils import Vector
from make_scenery import ROOT, rgb
from make_units import Unit

OUT = ROOT / "art" / "models" / "bridge.glb"
ASPHALT, ASPHALT_D = rgb("a3a19e"), rgb("94928f")
CONC, CONC_L, CONC_D = rgb("a9a69b"), rgb("c0bcb0"), rgb("86837a")
IRON, IRON_L, REBAR = rgb("55666a"), rgb("7c8d90"), rgb("7a4a34")
LINE, STAIN = rgb("cfccbf"), rgb("6c6a62")
# Slab, girders under it, footway, parapet (cells).
THICK, GIRDER = 0.07, 0.17
WALK, KERB = 0.17, 0.022
RAIL_H = 0.15


class Part(Unit):
    def __init__(self, name):
        super().__init__(name, reach=0.25)

    def occlusion(self):
        """In the air: no ground close below."""
        up = Vector((0, 0, 5))
        self.v = [p + up for p in self.v]
        out = super().occlusion()
        self.v = [p - up for p in self.v]
        return out


def ragged(m, x0, x1, z0, z1, y0, y1, n, rng, depth=0.22):
    """Slab from x0 to x1 whose far end is broken off."""
    ends = [x1 - rng.uniform(0, depth) for _ in range(n + 1)]
    for k in range(n):
        a, b = z0 + (z1 - z0) * k / n, z0 + (z1 - z0) * (k + 1) / n
        m.solid([[(x0, y, a), (ends[k], y, a), (ends[k + 1], y, b), (x0, y, b)] for y in (y0, y1)])
    return ends


def deck():
    m = Part("deck")
    for k in range(4):
        c = ASPHALT if k % 2 else ASPHALT_D
        m.paint(tuple((a * 3 + b) / 4 for a, b in zip(ASPHALT, c))).blk((0.125 + k * 0.25, -0.015, 0), (0.25, 0.03, 1), 0)
    m.paint(CONC_D).blk((0.5, -THICK / 2 - 0.015, 0), (1, THICK - 0.03, 1), 0)
    m.paint(IRON).blk((0.985, -0.002, 0), (0.026, 0.006, 1), 0)              # expansion joint
    m.paint(CONC_D).blk((0.962, -0.001, 0), (0.02, 0.004, 1), 0)
    for z in (-0.3, 0.0, 0.3):
        m.paint(IRON).blk((0.5, -THICK - 0.04, z), (1, 0.08, 0.04), 0)
    return m


def deck_end():
    m, rng = Part("deck_end"), random.Random(4)
    m.paint(ASPHALT)
    ragged(m, 0, 0.93, -0.5, 0.5, -0.03, 0, 9, rng)
    m.paint(CONC_D)
    ends = ragged(m, 0, 1.0, -0.5, 0.5, -THICK, -0.03, 9, rng, 0.16)
    for k in range(1, 9):
        z = -0.5 + k / 9
        m.paint(REBAR).tube((ends[k] - 0.05, -0.05, z), (ends[k] + rng.uniform(0.06, 0.16), -0.05 - rng.uniform(0.0, 0.07), z + rng.uniform(-0.02, 0.02)), 0.007, 4)
    for _ in range(7):  # scorch and loose pieces
        s = rng.uniform(0.02, 0.05)
        m.paint(rng.choice([CONC, CONC_D, ASPHALT_D])).blk((rng.uniform(0.35, 0.75), s * 0.3, rng.uniform(-0.42, 0.42)), (s * 1.4, s * 0.6, s), 0)
    for z in (-0.3, 0.0, 0.3):
        m.paint(IRON).blk((0.42, -THICK - 0.04, z), (0.84, 0.08, 0.04), 0)
    return m


def side(m, end):
    """What edge and edge_end share, up to x = end."""
    m.paint(CONC_L).blk((end / 2, KERB / 2 - 0.01, -WALK / 2 - 0.01), (end, KERB + 0.02, WALK), 0)
    m.paint(CONC).blk((end / 2, KERB / 2 - 0.01, -WALK - 0.018), (end, KERB + 0.026, 0.02), 0)   # kerb stone
    m.paint(CONC_D).blk((end / 2, -THICK / 2 - 0.01, -0.035), (end, THICK + 0.02, 0.07), 0)
    m.paint(IRON).blk((end / 2, -GIRDER / 2 - 0.03, -0.05), (end, GIRDER - 0.06, 0.035), 0)      # girder
    m.paint(IRON_L).blk((end / 2, -GIRDER - 0.002, -0.05), (end, 0.014, 0.07), 0)
    m.paint(CONC).blk((end / 2, KERB + 0.02, -0.03), (end, 0.04, 0.05), 0.006)                    # parapet foot


def edge():
    m = Part("edge")
    side(m, 1.0)
    for k in range(3):
        x = (k + 0.5) / 3
        m.paint(CONC_L).tap((x, KERB, -0.03), (0.055, 0.065), (0.045, 0.05), RAIL_H, 0, 0.008)
        m.paint(IRON_L).blk((x, -GIRDER / 2 - 0.03, -0.028), (0.014, GIRDER - 0.06, 0.03), 0)    # stiffeners
    for y, r in ((0.085, 0.008), (0.115, 0.008), (0.15, 0.013)):
        m.paint(IRON_L if r > 0.01 else IRON).tube((0, KERB + y - 0.02, -0.03), (1, KERB + y - 0.02, -0.03), r, 6)
    for x in (0.25, 0.75):
        m.paint(STAIN).blk((x, KERB + 0.001, -WALK + 0.012), (0.05, 0.004, 0.02), 0)              # drains
    return m


def edge_end():
    m, rng = Part("edge_end"), random.Random(9)
    side(m, 0.8)
    m.paint(CONC_D)
    ragged(m, 0.8, 1.0, -WALK, 0, -THICK, KERB - 0.004, 3, rng, 0.14)
    for x, h in ((1 / 6, RAIL_H), (0.5, RAIL_H * 0.8)):
        m.paint(CONC_L).tap((x, KERB, -0.03), (0.055, 0.065), (0.045, 0.05), h, 0, 0.008)
    for y in (0.095, 0.13):  # rails bent over the gap
        m.paint(IRON_L).tube((0, KERB + y, -0.03), (0.55, KERB + y, -0.03), 0.009, 5)
        m.tube((0.55, KERB + y, -0.03), (0.85, y * 0.5, 0.02), 0.009, 5)
        m.tube((0.85, y * 0.5, 0.02), (1.08, -0.09, 0.04), 0.009, 5)
    return m


def dash():
    m = Part("dash")
    m.paint(LINE).blk((0.5, 0.002, 0), (0.42, 0.004, 0.035), 0)
    return m


def post():
    m = Part("post")
    m.paint(CONC).blk((0, 0.0, -0.05), (0.15, 0.3, 0.15), 0.012)
    m.paint(CONC_L).tap((0, 0.15, -0.05), (0.125, 0.125), (0.115, 0.115), 0.06, 0, 0.01)
    m.paint(CONC_L).tap((0, 0.21, -0.05), (0.165, 0.165), (0.05, 0.05), 0.045, 0, 0.006)
    return m


def pier():
    m = Part("pier")
    m.paint(CONC).blk((0, -0.205, 0), (0.3, 0.07, 1), 0.012)      # crosshead under the girders
    m.paint(CONC_D).tap((0, -0.95, 0), (0.24, 1), (0.2, 1), 0.72, 0, 0)
    for y in (-0.45, -0.62):
        m.paint(STAIN).blk((0, y, 0), (0.238, 0.012, 1), 0)
    return m


def nose():
    m = Part("nose")
    ring = [(-0.115, 0), (-0.06, 0.1), (0, 0.15), (0.06, 0.1), (0.115, 0)]
    m.paint(CONC_D).plan([(-0.95, [(x * 1.05, z) for x, z in ring]), (-0.3, [(x * 0.92, z) for x, z in ring])], 0)
    m.paint(CONC_L).plan([(-0.3, [(x, z) for x, z in ring]), (-0.25, [(x * 0.7, z * 0.6) for x, z in ring])], 0)
    return m


def chunk():
    m, rng = Part("chunk"), random.Random(12)
    m.paint(ASPHALT)
    ragged(m, 0.12, 0.92, -0.42, 0.46, -0.03, 0, 6, rng, 0.2)
    m.paint(CONC_D)
    ends = ragged(m, 0.05, 1.0, -0.47, 0.48, -THICK, -0.03, 6, rng, 0.25)
    for k in range(1, 6):
        z = -0.47 + 0.95 * k / 6
        m.paint(REBAR).tube((ends[k] - 0.05, -0.05, z), (ends[k] + 0.12, -0.02 + rng.uniform(-0.05, 0.05), z), 0.008, 4)
        m.tube((0.1, -0.05, z), (-0.05, -0.05 + rng.uniform(-0.05, 0.05), z), 0.008, 4)
    return m


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    obs = [part().make() for part in (deck, deck_end, edge, edge_end, dash, post, pier, nose, chunk)]
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=False,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_normals=True, export_apply=False)
    for o in obs:
        print("MODEL %-10s %5d tris" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)))


if __name__ == "__main__":
    main()
