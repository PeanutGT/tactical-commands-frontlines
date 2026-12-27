"""Draws the small stage the unit clips are played on (lab/clips): open ground
with a road, a wood, two houses and a few low walls. Not a match map, so it
lies outside maps/ and never shows in the map menu.

    python tools/make_clip_map.py

Where the units go is in scripts/ui/clips/unit_clip.gd; keep the two in step.
"""
import json
import pathlib

from PIL import Image

OUT = pathlib.Path(__file__).resolve().parent.parent / "lab" / "clips"
W, H, CELL_M = 112, 40, 20.0
PLAIN, FOREST, ROAD, HOUSE, POINT = (0, 200, 0), (0, 100, 0), (128, 128, 128), (0, 0, 0), (255, 255, 0)
ENEMY_SPAWN, PLAYER_SPAWN, HQ = (255, 0, 0), (0, 200, 255), (255, 0, 255)

img = Image.new("RGB", (W, H), PLAIN)
objects = []


def fill(x, y, w, h, colour):
    for j in range(y, y + h):
        for i in range(x, x + w):
            img.putpixel((i, j), colour)


def cover(kind, x, y, rot=90, **more):
    objects.append({"kind": kind, "x": x * CELL_M, "y": y * CELL_M, "rot": rot, **more})


fill(1, 17, 3, 6, PLAYER_SPAWN)
fill(W - 4, 17, 3, 6, ENEMY_SPAWN)
fill(5, 19, 2, 2, HQ)
fill(W - 7, 19, 2, 2, HQ)
fill(56, 35, 2, 2, POINT)
fill(8, 25, W - 16, 1, ROAD)
fill(49, 11, 7, 2, FOREST)
fill(63, 12, 5, 2, FOREST)
fill(45, 28, 6, 2, FOREST)
fill(53, 27, 2, 2, HOUSE)
fill(60, 28, 2, 2, HOUSE)
for x, y in ((50.5, 17.5), (50.5, 22.0), (61.5, 17.0), (61.5, 21.5)):
    cover("low_wall", x, y, length=14)
for x, y in ((49.5, 19.8), (62.5, 19.2)):
    cover("sandbag", x, y)

OUT.mkdir(parents=True, exist_ok=True)
img.save(OUT / "terrain.png")
(OUT / "cover.json").write_text(json.dumps({"objects": objects}, indent=1) + "\n", encoding="utf-8")
(OUT / "map.json").write_text(json.dumps({
    "version": 3, "id": "clips", "name": "兵種片段", "files": {"terrain": "terrain.png", "cover": "cover.json"},
    "tileM": CELL_M, "tacticalM": 5, "coarseM": 40, "weightCap": 500, "deckSize": 8, "handSize": 4,
    "startSupply": 5, "supplyCap": 15, "timeLimitSec": 3600, "startPoints": 0}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print("wrote", OUT)
