"""How far roads lean sideways in the 3D view: the height of the left edge
against the right one, every half cell along each road in play.

    godot --headless --path . --script res://tools/dump_heights.gd -- <folder> <map>
    python tools/measure_camber.py <folder>/<map>.f32 <map>

Water and bridges are left out: a deck is level by itself.
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

from make_wide import BRIDGE, FORD, WATER
from shape_relief import MAPS, ROAD_HALF, Ground, beside, cliffs, road_points

FINE = 4  # HeightField.FINE


def main() -> None:
    g = Ground(sys.argv[2])
    z = np.fromfile(sys.argv[1], np.float32).reshape(g.h * FINE, g.w * FINE)
    play = np.array(Image.open(MAPS / sys.argv[2] / "mask.png").convert("L").resize((g.w, g.h), Image.BOX)) > 200
    wet = nd.binary_dilation(g.of(WATER, BRIDGE, FORD), np.ones((3, 3)), iterations=1)
    rough = nd.binary_dilation(beside(cliffs(g.grey)), np.ones((3, 3)), iterations=1)
    rows = []
    for r in g.config["roads"]:
        p, along = road_points(r["line"])
        side = np.stack([-along[:, 1], along[:, 0]], 1) * ROAD_HALF[r["kind"]]
        cell = np.clip(p.astype(int), 0, [g.w - 1, g.h - 1])
        keep = play[cell[:, 1], cell[:, 0]] & ~wet[cell[:, 1], cell[:, 0]]

        def height(q: np.ndarray) -> np.ndarray:
            return nd.map_coordinates(z, [q[:, 1] * FINE - 0.5, q[:, 0] * FINE - 0.5], order=1, mode="nearest")

        d = abs(height(p + side) - height(p - side))
        rows += [(d[i], p[i, 0], p[i, 1], r["kind"], bool(rough[cell[i, 1], cell[i, 0]])) for i in np.nonzero(keep)[0]]
    rows.sort(key=lambda r: -r[0])
    d = np.array([r[0] for r in rows])
    print(sys.argv[2], len(d), "places; edges apart by more than 0.05/0.1/0.2/0.4 cells:", [int((d > t).sum()) for t in (0.05, 0.1, 0.2, 0.4)], "worst %.2f" % d[0])
    for r in rows[:120:8]:
        print("   %.2f at (%.0f, %.0f) %s%s" % (r[0], r[1], r[2], r[3], " by a cliff" if r[4] else ""))


if __name__ == "__main__":
    main()
