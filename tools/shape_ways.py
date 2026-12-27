"""Gives the roads and rivers of a map their final widths.

    python tools/shape_ways.py [hegu hewan]

Changes maps/<name>/terrain.png only. Main roads become two cells wide
wherever two carriageways or thick lines made them wider; lanes stay one cell.
Rivers grow broader by a varying amount on open banks, but keep their width at
bridges and fords, beside roads and houses and between two waters, so every
crossing stays what it was. Bridge, ford, point, HQ, spawn and house cells never
change. Run it once, after paint_ground.py and before anything is placed along
roads or banks. Needs numpy, scipy and Pillow.
"""
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

import paint_ground as ground

MAPS = ground.MAPS
# Most cells a river gains on each bank.
GROW = {"hegu": 1.9, "hewan": 1.9, "heyi": 1.2, "hegu288": 0.8}
# Ponds smaller than this many cells stay as they are.
POND = 60
# Maps whose generator already draws the roads at their width.
DRAWN = ("heyi", "hegu288")


def thin(m) -> np.ndarray:
    """Middle line, one cell wide, of `m` (Zhang and Suen)."""
    m = np.pad(m, 1, mode="edge")
    while True:
        gone = 0
        for turn in (0, 1):
            # The eight neighbours, clockwise from the one above.
            n = [np.roll(m, s, (0, 1)) for s in ((1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1))]
            count = sum(a.astype(int) for a in n)
            steps = sum((~n[k] & n[(k + 1) % 8]).astype(int) for k in range(8))
            up, right, down, left = n[0], n[2], n[4], n[6]
            sides = ~(up & right & down) & ~(right & down & left) if turn == 0 else ~(up & right & left) & ~(up & down & left)
            off = m & (count >= 2) & (count <= 6) & (steps == 1) & sides
            off[[0, -1]] = False
            off[:, [0, -1]] = False
            m = m & ~off
            gone += off.sum()
        if gone == 0:
            return m[1:-1, 1:-1]


def roads(t) -> np.ndarray:
    """Road cells left once every wide road is two cells wide."""
    road = np.all(t == ground.ROAD, axis=-1)
    deck = np.all(t == ground.BRIDGE, axis=-1)
    fixed = nd.distance_transform_edt(~(deck | np.all(t == ground.POINT, axis=-1) | np.all(t == ground.HQ, axis=-1))) <= 2.3
    block = np.ones((3, 3), bool)
    wide = nd.binary_dilation(nd.binary_opening(road | deck, block), block) & road
    # Middle line of what is wide, smoothed so the road does not wobble.
    solid = nd.gaussian_filter((road | deck).astype(float), 0.8) > 0.5
    line = thin(solid | (road & ~wide))
    two = nd.binary_dilation(line, np.ones((2, 2), bool), origin=(-1, -1))
    left = road & (~wide | two | fixed)
    # Mend junctions the thinning pulled apart, with cells that were road.
    net = deck | np.any([np.all(t == c, axis=-1) for c in (ground.POINT, ground.HQ)], axis=0)
    was = nd.label(road | net, block)[0]
    for reach in (1, 2, 3):
        now, n = nd.label(left | net, block)
        if n == was.max():
            break
        for y, x in zip(*np.nonzero(road & ~left)):
            y0, x0 = max(0, y - reach), max(0, x - reach)
            part = now[y0:y + reach + 1, x0:x + reach + 1]
            if len({v for v, o in zip(part.flat, was[y0:y + reach + 1, x0:x + reach + 1].flat) if v and o == was[y, x]}) > 1:
                left[y, x] = True
    return left


def rivers(t, grey, name: str) -> np.ndarray:
    """Cells the rivers take from their banks."""
    def away(*colours):
        m = np.any([np.all(t == c, axis=-1) for c in colours], axis=0)
        return nd.distance_transform_edt(~m) if m.any() else np.full(m.shape, 1e9)

    label, n = nd.label(np.all(t == ground.WATER, axis=-1) | (away(ground.BRIDGE, ground.FORD) < 1))
    size = nd.sum(label > 0, label, range(1, n + 1))
    d = np.array([nd.distance_transform_edt(label != k + 1) for k in range(n)])
    near = d.argmin(0)
    order = np.sort(d, axis=0)
    lone = (order[1] if n > 1 else 1e9) > 5
    works = np.array(Image.open(MAPS / name / "works.png").convert("RGBA"))
    free = (np.any([np.all(t == c, axis=-1) for c in (ground.PLAIN, ground.WOOD, ground.MARSH, ground.MUD, ground.SAND)], axis=0)
            & (grey == 0) & (nd.maximum_filter(grey, 3) == 0) & ~((works[..., 3] >= 128) & (works[..., :3].max(-1) > 40))
            & (away(ground.ROAD) > 1.5) & (away(ground.HOUSE) > 1.5) & (away(ground.POINT, ground.HQ) > 3) & lone & (size[near] >= POND))
    grow = GROW[name] * np.clip(0.75 + 0.35 * ground.smooth_noise(grey.shape, 5.0, 12), 0.25, 1.35)
    grow *= np.clip((away(ground.BRIDGE, ground.FORD) - 3) / 5, 0, 1)
    new = free & (order[0] <= grow) & (order[0] > 0)
    # Even banks: no teeth, no crumbs of land.
    old = label > 0
    all_ = nd.median_filter((old | new).astype(np.uint8), 3).astype(bool)
    return all_ & free & ~old


def main(name: str) -> None:
    path = MAPS / name / "terrain.png"
    t = np.array(Image.open(path).convert("RGB"))
    grey = np.array(Image.open(MAPS / name / "height.png").convert("L")).astype(int)
    before = t.copy()
    road = np.all(t == ground.ROAD, axis=-1)
    if name not in DRAWN:
        t[road & ~roads(t)] = ground.PLAIN
    t[rivers(t, grey, name)] = ground.WATER
    Image.fromarray(t).save(path)
    for what, c in (("road", ground.ROAD), ("water", ground.WATER)):
        print(name, what, np.all(before == c, -1).sum(), "->", np.all(t == c, -1).sum(), "cells")
    ways = np.any([np.all(t == c, -1) for c in (ground.ROAD, ground.BRIDGE, ground.POINT, ground.HQ)], 0)
    was = np.any([np.all(before == c, -1) for c in (ground.ROAD, ground.BRIDGE, ground.POINT, ground.HQ)], 0)
    print(name, "road nets", nd.label(was, np.ones((3, 3)))[1], "->", nd.label(ways, np.ones((3, 3)))[1])


if __name__ == "__main__":
    for m in sys.argv[1:] or ["hegu", "hewan"]:
        main(m)
