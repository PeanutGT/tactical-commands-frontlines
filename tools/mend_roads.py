"""Mends the roads of the maps by hand: joins ends that stop short of the next
road, a point or an HQ, and takes away stubs that lead nowhere.

    python tools/mend_roads.py [hegu hewan]

Also fills holes in mud, sand and marsh and takes off their thin spikes.
Changes maps/<name>/terrain.png only. Run it once, after shape_ways.py and
before place_houses.py. Bridges, fords, points, HQs, spawns and water never
change.
"""
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "real_map"))
import paint_ground as ground  # noqa: E402
from raster import trace  # noqa: E402

# Roads added: cells wide, then the line in cells.
ADD = {
    "hegu": [
        # The side roads run on to the HQs, past the assembly grounds.
        (2, [(16, 37), (16, 43), (21, 48), (21, 60)]),
        (2, [(367, 92), (367, 84), (361, 79), (361, 66)]),
        (1, [(163, 48), (163, 46)]),
        (1, [(200, 49), (192, 52)]),
        (1, [(280, 24), (284, 10), (285, 0)]),
    ],
    "hewan": [
        (1, [(12, 46), (18, 46), (21, 49), (21, 60)]),
        (1, [(26, 104), (29, 103), (30, 102)]),
        (2, [(227, 96), (231, 97)]),
        (1, [(61, 105), (50, 107), (45, 109)]),
        (1, [(44, 122), (45, 116), (46, 110)]),
        (1, [(99, 31), (99, 27)]),
        (1, [(103, 90), (103, 95)]),
        (1, [(140, 49), (140, 47)]),
        (1, [(152, 73), (156, 74)]),
        (1, [(181, 49), (178, 54)]),
        (1, [(303, 104), (310, 108), (311, 117), (313, 127)]),
    ],
}
# Stubs taken away: x0, y0, x1, y1 in cells, the last ones included.
CUT = {
    "hegu": [(164, 48, 164, 48), (60, 96, 60, 96), (200, 50, 200, 50)],
    "hewan": [(12, 26, 12, 29), (12, 47, 12, 47), (12, 80, 12, 90), (12, 108, 12, 108), (73, 119, 74, 122), (182, 40, 186, 46)],
}
KEEP = (ground.WATER, ground.BRIDGE, ground.FORD, ground.POINT, ground.HQ) + tuple(ground.SPAWNS)


def main(name: str) -> None:
    path = ground.MAPS / name / "terrain.png"
    t = np.array(Image.open(path).convert("RGB"))
    before = t.copy()
    for x0, y0, x1, y1 in CUT[name]:
        part = t[y0:y1 + 1, x0:x1 + 1]
        part[np.all(part == ground.ROAD, axis=-1)] = ground.PLAIN
    for width, line in ADD[name]:
        for x, y in trace([(x + 0.5, y + 0.5) for x, y in line], width):
            if 0 <= x < t.shape[1] and 0 <= y < t.shape[0] and tuple(int(v) for v in t[y, x]) not in KEEP:
                t[y, x] = ground.ROAD
    plain = np.all(t == ground.PLAIN, axis=-1)
    for soil in (ground.MUD, ground.SAND, ground.MARSH):
        on = np.all(t == soil, axis=-1)
        core = nd.binary_dilation(nd.binary_opening(on, np.ones((3, 3))), np.ones((3, 3))) & on
        if soil != ground.MARSH:
            t[on & ~core] = ground.PLAIN
            on = core
        t[nd.binary_fill_holes(on) & plain] = soil
    Image.fromarray(t).save(path)
    print(name, (t != before).any(-1).sum(), "cells changed")


if __name__ == "__main__":
    for m in sys.argv[1:] or ["hegu", "hewan"]:
        main(m)
