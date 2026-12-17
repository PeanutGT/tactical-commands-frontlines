import sys, json, os
from PIL import Image
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
t = Image.new("RGBA", (8, 4), (0, 200, 0, 255))
t.putpixel((3, 1), (128, 128, 128, 255))  # a road cell
t.save(os.path.join(out, "terrain.png"))
m = Image.new("RGBA", (32, 16), (255, 255, 255, 255))
for y in range(16):
    for x in range(32):
        if (x >= 24 and y < 8) or x < 2 or y >= 14:
            m.putpixel((x, y), (0, 0, 0, 255))
m.save(os.path.join(out, "mask.png"))
json.dump({"objects": [
    {"kind": "low_wall", "x": 50, "y": 32.5, "length": 10, "rot": 0},
    {"kind": "sandbag", "x": 100, "y": 50},
    {"kind": "ruin", "x": 30, "y": 60, "length": 8, "depth": 8},
]}, open(os.path.join(out, "cover.json"), "w"), indent=2)
json.dump({"version": 3, "id": "v3_mask", "name": "v3 test", "tileM": 20, "tacticalM": 5, "coarseM": 40,
           "files": {"terrain": "terrain.png", "mask": "mask.png", "cover": "cover.json"}, "startPoints": 0},
          open(os.path.join(out, "map.json"), "w"), indent=2)
