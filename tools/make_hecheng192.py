"""Builds maps/hecheng192 (192x192) from maps/hecheng (128x128).

Nearest-neighbour x1.5: every source cell becomes a 1x1, 1x2, 2x1 or 2x2
block in source order, so 4-connected roads, rivers, bridges, fords and
cliffs keep their neighbours. Then adds four neutral points, placed as two
point-symmetric pairs (map centre 95.5, 95.5), for 11 points in all.

    python tools/make_hecheng192.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "maps" / "hecheng"
DST = ROOT / "maps" / "hecheng192"
SIZE = 192
POI = (255, 255, 0)
# Top-left corners of the new 4x4 points.
NEW_POINTS = [
    (125, 35),   # NE road junction
    (63, 153),   # SW road junction (mirror of NE)
    (68, 61),    # west bank of the north ford
    (120, 127),  # east bank of the south ford (mirror)
]
BLOCKED = [(0, 0, 255), (0, 0, 0), (255, 0, 255)]  # water, building, HQ


def upscale(path: Path) -> Image.Image:
    return Image.open(path).convert("RGB").resize((SIZE, SIZE), Image.NEAREST)


def main() -> None:
    DST.mkdir(exist_ok=True)
    terrain = np.array(upscale(SRC / "terrain.png"))
    height = np.array(upscale(SRC / "height.png"))
    for x0, y0 in NEW_POINTS:
        block_h = height[y0:y0 + 4, x0:x0 + 4, 0]
        assert block_h.max() - block_h.min() <= 85, f"cliff inside point at {x0},{y0}"
        for y in range(y0, y0 + 4):
            for x in range(x0, x0 + 4):
                assert tuple(terrain[y, x]) != (0, 0, 255), f"water under point at {x},{y}"
                terrain[y, x] = POI
    Image.fromarray(terrain).save(DST / "terrain.png")
    Image.fromarray(height).save(DST / "height.png")
    print("wrote", DST)


if __name__ == "__main__":
    main()
