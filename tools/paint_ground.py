"""Paints marsh, tall crops, mud and sand onto the plain ground of a map.

    python tools/paint_ground.py [hegu hewan]

Changes maps/<name>/terrain.png only, and only cells that are plain ground
(or were painted by this tool before), so it can be run again at will. Run it
after make_hegu_rework.py or make_hewan.py, which write terrain.png anew, and
before hedges are laid: they follow the crops, not the other way round.
Marsh lies in the low ground by the rivers, sand along their banks, more
mud and sand in patches elsewhere, crops as whole fields on level ground. All of it keeps clear of roads, houses,
points, spawn zones, bridges and fords, so the main ways stay as fast as they
were; cells with solid objects on them stay plain where the ground is soft.
Needs numpy, scipy and Pillow.
"""
import json
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

MAPS = pathlib.Path(__file__).resolve().parent.parent / "maps"
PLAIN = (0, 200, 0)
ROAD, WATER, BRIDGE, FORD = (128, 128, 128), (0, 0, 255), (160, 82, 45), (120, 170, 200)
WOOD, HOUSE, POINT, HQ = (0, 100, 0), (0, 0, 0), (255, 255, 0), (255, 0, 255)
SPAWNS = ((255, 0, 0), (0, 200, 255))
MARSH, CROPS, MUD, SAND = (0, 130, 110), (200, 220, 80), (100, 50, 0), (240, 190, 160)
CELL_M = 20
# As GroundMasks: fields in one square of cells share a heading.
FIELD_PATCH = 32
FIELD_TURNS = (0, 12, -10, 20, -18, 6)
# Objects that would look wrong standing in mud or water.
DRY_KINDS = {"car", "fuel", "crates", "hay", "ruin", "sandbag"}
# Share of each half of the map (its plain ground) that becomes crops.
CROP_SHARE = 0.09
# How much of the ground by the rivers is marsh: lower is more.
MARSH_LEVEL = {"hegu": -0.35, "hewan": 0.2, "heyi": 0.2, "hegu288": 0.2}
# Soft patches away from the rivers, on each half of the map.
HOLLOWS = 9


def mix(x: int, y: int, salt: int) -> int:
    """Scenery.mix."""
    h = (x * 374761393 + y * 668265263 + salt * 1274126177) & 0x7FFFFFFF
    h = ((h ^ (h >> 13)) * 1103515245) & 0x7FFFFFFF
    return h ^ (h >> 16)


def smooth_noise(shape, size: float, seed: int):
    n = nd.gaussian_filter(np.random.default_rng(seed).standard_normal(shape), size, mode="wrap")
    return n / n.std()


def paint(name: str) -> None:
    path = MAPS / name / "terrain.png"
    t = np.array(Image.open(path).convert("RGB"))

    def at(*colours):
        return np.any([np.all(t == c, axis=-1) for c in colours], axis=0)

    t[at(MARSH, CROPS, MUD, SAND)] = PLAIN
    height = np.array(Image.open(MAPS / name / "height.png").convert("L")).astype(int)
    works = np.array(Image.open(MAPS / name / "works.png").convert("RGBA"))
    worked = (works[..., 3] >= 128) & (works[..., :3].max(-1) > 40)
    h, w = height.shape

    def away(mask):
        return nd.distance_transform_edt(~mask) if mask.any() else np.full(mask.shape, 1e9)

    slope = nd.maximum_filter(height, 3) != nd.minimum_filter(height, 3)
    river = at(WATER)
    # Ponds and canals have no wet meadows: only broad water counts.
    label, n = nd.label(river)
    sizes = nd.sum(river, label, range(1, n + 1))
    river = np.isin(label, 1 + np.nonzero(sizes >= 60)[0])
    d_river = away(river)
    clear = (at(PLAIN) & ~worked & (away(at(*SPAWNS)) > 3) & (away(at(POINT, HQ)) > 4)
             & (away(at(BRIDGE, FORD)) > 5) & (away(at(HOUSE)) > 1.5) & (away(at(ROAD)) > 1.5))
    solid = np.zeros((h, w), bool)
    for o in json.loads((MAPS / name / "cover.json").read_text(encoding="utf8"))["objects"]:
        x, y = int(o["x"] // CELL_M), int(o["y"] // CELL_M)
        if 0 <= x < w and 0 <= y < h:
            solid[y, x] |= o["kind"] in DRY_KINDS
    # Only ground in play counts: what lies outside is out of reach.
    mask = MAPS / name / "mask.png"
    if mask.exists():
        play = np.array(Image.open(mask).convert("L").resize((w, h), Image.BOX)) > 127
        clear &= nd.binary_erosion(play, iterations=2, border_value=1)
    else:
        play = np.ones((h, w), bool)
    soft = clear & ~solid & ~slope
    out = t.copy()

    def lay(mask, colour, least: int) -> None:
        """Paints `mask` without specks smaller than `least` cells."""
        lab, k = nd.label(mask)
        big = 1 + np.nonzero(nd.sum(mask, lab, range(1, k + 1)) >= least)[0]
        out[np.isin(lab, big)] = colour

    a, b = smooth_noise((h, w), 4.0, 5), smooth_noise((h, w), 3.0, 6)
    lay(soft & (d_river > 1.5) & (d_river < 13) & (b + d_river * 0.08 > 1.35) & (a < 0.6), MUD, 6)
    lay(soft & (d_river > 1.0) & (d_river < 3.6) & (a < -0.35), SAND, 4)
    lay(soft & (d_river > 1.0) & (d_river < 11) & (a - d_river * 0.06 > MARSH_LEVEL[name]), MARSH, 8)

    # Fields: turned rectangles, one try after the other, as much on each half.
    flat = clear & ~slope & np.all(out == PLAIN, axis=-1) & (away(at(WOOD)) > 1.0)
    rng = np.random.default_rng(9)
    ys, xs = np.mgrid[0:h, 0:w] + 0.5
    for half in (0, 1):
        x0 = half * w // 2
        goal = CROP_SHARE * (at(PLAIN) & play)[:, x0:x0 + w // 2].sum()
        bogs = 0
        for _ in range(4000):
            if bogs == HOLLOWS:
                break
            cx, cy = x0 + rng.random() * w / 2, rng.random() * h
            r = np.hypot((xs - cx) / rng.uniform(4, 6.5), (ys - cy) / rng.uniform(2.5, 4)) + 0.18 * b
            bog = (r < 1) & (np.hypot(xs - cx, ys - cy) < 8) & (xs >= x0) & (xs < x0 + w // 2)
            if bog.sum() < 20 or (flat & ~solid)[bog].mean() < 0.95 or d_river[int(cy), int(cx)] < 16:
                continue
            bog &= flat & ~solid
            # Every third one is a sandy heath instead.
            out[bog] = SAND if bogs % 3 == 1 else MUD
            flat &= away(bog) > 1.5
            bogs += 1
        done = 0
        for _ in range(4000):
            if done >= goal:
                break
            cx, cy = x0 + rng.random() * w / 2, rng.random() * h
            turn = np.radians(FIELD_TURNS[mix(int(cx) // FIELD_PATCH, int(cy) // FIELD_PATCH, 2) % len(FIELD_TURNS)])
            lx, ly = rng.uniform(7, 13), rng.uniform(4, 7)
            dx, dy = xs - cx, ys - cy
            u, v = dx * np.cos(turn) + dy * np.sin(turn), dy * np.cos(turn) - dx * np.sin(turn)
            field = (np.abs(u) <= lx / 2) & (np.abs(v) <= ly / 2) & (xs >= x0) & (xs < x0 + w // 2)
            if field.sum() < 24 or flat[field].mean() < 0.97:
                continue
            field &= flat
            out[field] = CROPS
            flat &= away(field) > 1.5
            done += field.sum()

    Image.fromarray(out).save(path)
    for label_, colour in (("marsh", MARSH), ("crops", CROPS), ("mud", MUD), ("sand", SAND)):
        on = np.all(out == colour, axis=-1)
        print(f"{name}: {label_:6} west {on[:, :w // 2].sum():5} east {on[:, w // 2:].sum():5}")


if __name__ == "__main__":
    for m in sys.argv[1:] or ["hegu", "hewan"]:
        paint(m)
