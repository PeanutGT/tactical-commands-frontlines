"""Makes maps/hegu288_crossing, the map of campaign level 1 (CrossingLevel),
out of maps/hegu288: the bridge at the foot of the dam becomes one cell wide,
only the corner round the dam and its village is in play, and map.json says
"campaign", which keeps it out of the lists of match maps (MapCatalog).
Run again after maps/hegu288 changes: python tools/make_crossing.py"""
import json
import shutil
from pathlib import Path

from PIL import Image

MAPS = Path(__file__).resolve().parent.parent / "maps"
SRC = MAPS / "hegu288"
OUT = MAPS / "hegu288_crossing"
WATER = (0, 0, 255)
PLAIN = (0, 200, 0)
ROAD = (128, 128, 128)
# The point at the dam is part of the bridge below it on the match map; here
# it is plain island, so the bridge is one lane wide to look at too.
DAM_POINT = (30, 100, 34, 104)
# Points, spawn zones and HQs: gone outside what is in play.
PLACES = [(255, 255, 0), (255, 0, 0), (0, 200, 255), (255, 0, 255)]
# The lane of the village bridge (x 31..32, y 104..105) that is gone.
GONE = [(32, 104), (32, 105)]
# What is in play, cells: left, top, right, bottom (outside).
PLAY = (0, 56, 66, 156)


def inside(x: float, y: float) -> bool:
    return PLAY[0] <= x < PLAY[2] and PLAY[1] <= y < PLAY[3]


def main() -> None:
    OUT.mkdir(exist_ok=True)
    for f in SRC.iterdir():
        if f.suffix != ".import":
            shutil.copyfile(f, OUT / f.name)
            continue
        # The same importer, but Godot gives the copy an id of its own.
        lines = [x for x in f.read_text(encoding="utf-8").replace("hegu288/", "hegu288_crossing/").splitlines() if not x.startswith("uid=")]
        if not (OUT / f.name).exists():
            (OUT / f.name).write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    terrain = Image.open(OUT / "terrain.png").convert("RGB")
    for c in GONE:
        assert terrain.getpixel(c) == (160, 82, 45), c
        terrain.putpixel(c, WATER)
    for y in range(DAM_POINT[1], DAM_POINT[3]):
        for x in range(DAM_POINT[0], DAM_POINT[2]):
            terrain.putpixel((x, y), ROAD if x in (31, 32) else PLAIN)
    for y in range(terrain.height):
        for x in range(terrain.width):
            if not inside(x, y) and terrain.getpixel((x, y)) in PLACES:
                terrain.putpixel((x, y), PLAIN)
    terrain.save(OUT / "terrain.png")

    # Cover objects lie in metres as drawn.
    cover = json.loads((OUT / "cover.json").read_text(encoding="utf-8"))
    cover["objects"] = [o for o in cover["objects"] if inside(o["x"] / 20, o["y"] / 20)]
    (OUT / "cover.json").write_text(json.dumps(cover, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")

    mask = Image.open(OUT / "mask.png").convert("RGB")
    k = mask.width // terrain.width
    corner = Image.new("RGB", mask.size)
    box = tuple(v * k for v in PLAY)
    corner.paste(mask.crop(box), box[:2])
    corner.save(OUT / "mask.png")

    d = json.loads((OUT / "map.json").read_text(encoding="utf-8"))
    d["id"] = OUT.name
    d["name"] = "渡河"
    d["campaign"] = True
    d["startPoints"] = 0
    d["points"] = [p for p in d["points"] if inside(p["x"], p["y"])
                   and not (DAM_POINT[0] <= p["x"] < DAM_POINT[2] and DAM_POINT[1] <= p["y"] < DAM_POINT[3])]
    (OUT / "map.json").write_text(json.dumps(d, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
