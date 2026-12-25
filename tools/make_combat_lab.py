"""Draws the combat research map (lab/combat_lab): six small grounds side by
side, each for one question about how squads and vehicles fight. It is not a
match map, so it lies outside maps/ and never shows in the map menu.

    python tools/make_combat_lab.py

Where the units go is in scripts/lab/combat_lab.gd; keep the two in step.
"""
import json
import pathlib

from PIL import Image

OUT = pathlib.Path(__file__).resolve().parent.parent / "lab" / "combat_lab"
# The grounds take 120 columns from X0 on, so far from both HQs that these do
# not see them (800 m).
X0, W, H, CELL_M = 45, 210, 72, 20.0
PLAIN, FOREST, HOUSE, POINT = (0, 200, 0), (0, 100, 0), (0, 0, 0), (255, 255, 0)
ENEMY_SPAWN, PLAYER_SPAWN, HQ = (255, 0, 0), (0, 200, 255), (255, 0, 255)

img = Image.new("RGB", (W, H), PLAIN)
objects = []


def fill(x, y, w, h, colour):
    for j in range(y, y + h):
        for i in range(x, x + w):
            img.putpixel((X0 + i, j), colour)


def cover(kind, x, y, rot=90, **more):
    """One cover object centred on (x, y), in cells from X0."""
    objects.append({"kind": kind, "x": (X0 + x) * CELL_M, "y": y * CELL_M, "rot": rot, **more})


# Both sides' rear, far from every ground.
fill(1 - X0, 33, 3, 6, PLAYER_SPAWN)
fill(W - X0 - 4, 33, 3, 6, ENEMY_SPAWN)
fill(5 - X0, 35, 2, 2, HQ)
fill(W - X0 - 7, 35, 2, 2, HQ)
fill(59, 35, 2, 2, POINT)

# 1 cover (30, 18): low walls and sandbags near where the west side halts.
for x, y in ((24.4, 15.5), (24.4, 18.5), (25.2, 21.0)):
    cover("low_wall", x, y, length=16)
for x, y in ((23.6, 17.0), (23.6, 20.0)):
    cover("sandbag", x, y)

# 2 tank_hunt (60, 18): a rifle squad in the open, two houses close by.
fill(51, 15, 2, 2, HOUSE)
fill(51, 20, 2, 2, HOUSE)

# 3 anti_tank (90, 18): missiles at the wood's edge, houses to back behind.
fill(98, 12, 3, 13, FOREST)
fill(83, 14, 2, 2, HOUSE)
fill(83, 20, 2, 2, HOUSE)

# 4 assault (30, 54): a dug-in line, walls on the way to it, a wood on the flank.
for y in (49.5, 51.5, 53.5, 55.5, 57.5):
    cover("sandbag", 36.0, y, length=12)
for x, y in ((20, 50), (20, 54), (20, 58), (25, 52), (25, 56), (30, 50), (30, 54), (30, 58)):
    cover("low_wall", x, y, length=14)
fill(26, 43, 10, 3, FOREST)

# 5 village (60, 54) and 6 field (90, 54): the same ground for both sides.
for dx, y in ((2, 47), (2, 53), (2, 59), (6, 50), (6, 56)):
    fill(60 + dx, y, 2, 2, HOUSE)
    fill(60 - dx - 2, y, 2, 2, HOUSE)
for dx, y in ((10, 48), (10, 54), (10, 60)):
    cover("low_wall", 60 + dx, y, length=14)
    cover("low_wall", 60 - dx, y, length=14)
for dx, y in ((4, 48), (4, 54), (4, 60), (9, 51), (9, 57)):
    cover("low_wall", 90 + dx, y, length=14)
    cover("low_wall", 90 - dx, y, length=14)

OUT.mkdir(parents=True, exist_ok=True)
img.save(OUT / "terrain.png")
(OUT / "cover.json").write_text(json.dumps({"objects": objects}, indent=1) + "\n", encoding="utf-8")
(OUT / "map.json").write_text(json.dumps({
    "version": 3, "id": "combat_lab", "name": "戰鬥試驗場", "files": {"terrain": "terrain.png", "cover": "cover.json"},
    "tileM": CELL_M, "tacticalM": 5, "coarseM": 40, "weightCap": 500, "deckSize": 8, "handSize": 4,
    "startSupply": 5, "supplyCap": 15, "timeLimitSec": 3600, "startPoints": 0}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print("wrote", OUT)
