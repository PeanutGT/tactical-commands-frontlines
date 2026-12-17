"""Builds maps/hegu_v3_demo: the 河谷 map in format v3 with an hourglass
playable-area mask and a few cover objects, for trying task 1 by hand.

Run from the repo root: python3 tools/make_v3_demo.py
"""
import json
import math
import os
import shutil

from PIL import Image

SRC = "maps/hegu"
OUT = "maps/hegu_v3_demo"
TILE_M = 20
TACTICAL_M = 5
SUB = TILE_M // TACTICAL_M  # mask pixels per terrain cell
KEEP = [(255, 255, 0), (255, 0, 0), (0, 200, 255)]  # objectives and HQs stay in play
KEEP_RADIUS = 4  # half-width of the spur that keeps them joined to the rest

os.makedirs(OUT, exist_ok=True)
for f in ("terrain.png", "height.png", "works.png"):
    shutil.copyfile(os.path.join(SRC, f), os.path.join(OUT, f))

terrain = Image.open(os.path.join(SRC, "terrain.png")).convert("RGB")
w, h = terrain.size
keep = [(x, y) for y in range(h) for x in range(w) if terrain.getpixel((x, y)) in KEEP]

mask = Image.new("L", (w * SUB, h * SUB), 0)
px = mask.load()
for my in range(h * SUB):
    cy = (my + 0.5) / SUB
    for mx in range(w * SUB):
        cx = (mx + 0.5) / SUB
        half = h / 2 - 10 - 22 * math.sin(math.pi * cx / w)  # narrowest in the middle
        if abs(cy - h / 2) <= half:
            px[mx, my] = 255
# A spur from the middle row out to every kept cell, so none is cut off.
for kx, ky in keep:
    y0 = min(ky + 0.5, h / 2) - KEEP_RADIUS
    y1 = max(ky + 0.5, h / 2) + KEEP_RADIUS
    for my in range(max(0, int(y0 * SUB)), min(h * SUB, int(math.ceil(y1 * SUB)))):
        for mx in range(max(0, int((kx + 0.5 - KEEP_RADIUS) * SUB)), min(w * SUB, int(math.ceil((kx + 0.5 + KEEP_RADIUS) * SUB)))):
            px[mx, my] = 255
mask.save(os.path.join(OUT, "mask.png"))

OPEN = {(0, 200, 0), (0, 100, 0), (128, 128, 128)}  # plain, forest, road
LINES = [  # (cell x, kind, rot): cover lines on both banks where the sides meet
    (179, "trench", 90), (182, "low_wall", 90), (185, "sandbag", 90), (176, "hedge", 90),
    (199, "sandbag", 90), (202, "low_wall", 90), (205, "trench", 90), (208, "ruin", 0),
]
objects = []
for cx, kind, rot in LINES:
    for cy in range(48, 82, 3):
        if terrain.getpixel((cx, cy)) not in OPEN:
            continue
        o = {"kind": kind, "x": (cx + 0.5) * TILE_M, "y": (cy + 0.5) * TILE_M, "rot": rot}
        if kind in ("low_wall", "trench", "hedge"):
            o["length"] = 16
        objects.append(o)
with open(os.path.join(OUT, "cover.json"), "w") as f:
    json.dump({"objects": objects}, f, indent=2)

with open(os.path.join(SRC, "map.json")) as f:
    cfg = json.load(f)
cfg.pop("metersPerCell", None)
cfg.update({
    "version": 3,
    "id": "hegu_v3_demo",
    "name": "河谷（v3示範）",
    "tileM": TILE_M,
    "tacticalM": TACTICAL_M,
    "coarseM": 40,
})
cfg["files"] = dict(cfg["files"], mask="mask.png", cover="cover.json")
with open(os.path.join(OUT, "map.json"), "w") as f:
    json.dump(cfg, f, ensure_ascii=False, indent=2)
    f.write("\n")
