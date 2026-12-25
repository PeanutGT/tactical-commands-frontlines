"""Turns a strip of real country (fetch.py's file) into the grids of a map:
terrain, height levels and ramps. What the makers build on."""
from pathlib import Path
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from make_wide import BRIDGE, BUILDING, FOREST, LEVEL, PLAIN, RAMP, ROAD, WATER, Canvas  # noqa: E402

HERE = Path(__file__).resolve().parent
FINE = 8  # picture pixels per cell while shapes are drawn

# Cells a road is wide, by OpenStreetMap highway class.
ROAD_WIDTH = {"motorway": 2, "trunk": 2, "primary": 2, "secondary": 2, "tertiary": 1, "unclassified": 1}


class Country:
    def __init__(self, name: str) -> None:
        d = json.loads((HERE / f"{name}.json").read_text(encoding="utf-8"))
        self.w, self.h = d["strip"]["w"], d["strip"]["h"]
        self.shapes = d["shapes"]
        g = d["heights"]
        grid = np.array(g["z"], float).reshape(g["rows"], g["cols"])
        yy, xx = np.mgrid[0:self.h, 0:self.w] + 0.5
        self.z = ndimage.map_coordinates(grid, [yy / g["step"], xx / g["step"]], order=3, mode="nearest")

    def cover(self, layer: str) -> np.ndarray:
        """Share (0..1) of each cell covered by the layer's areas."""
        im = Image.new("L", (self.w * FINE, self.h * FINE), 0)
        d = ImageDraw.Draw(im)
        for s in self.shapes[layer]:
            for ring in rings(s["outer"]):
                d.polygon([(x * FINE, y * FINE) for x, y in ring], fill=1)
            for ring in rings(s["inner"]):
                d.polygon([(x * FINE, y * FINE) for x, y in ring], fill=0)
        a = np.asarray(im, float)
        return a.reshape(self.h, FINE, self.w, FINE).mean((1, 3))


def rings(parts: list) -> list:
    """Closed rings from ways that may each be a piece of one."""
    out, open_ = [], [list(p) for p in parts]
    while open_:
        r = open_.pop()
        while r[0] != r[-1]:
            k = next((i for i, p in enumerate(open_) if r[-1] in (p[0], p[-1])), None)
            if k is None:
                break
            p = open_.pop(k)
            r += (p if p[0] == r[-1] else p[::-1])[1:]
        if len(r) >= 3:
            out.append(r)
    return out


def trace(line: list, width: int):
    """Cells of a polyline without diagonal steps, so it never leaves a gap."""
    last = None
    for (x0, y0), (x1, y1) in zip(line, line[1:]):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 4) + 1
        for k in range(n + 1):
            c = (math.floor(x0 + (x1 - x0) * k / n), math.floor(y0 + (y1 - y0) * k / n))
            if c == last:
                continue
            if last is not None and c[0] != last[0] and c[1] != last[1]:
                yield from square((c[0], last[1]), width)
            yield from square(c, width)
            last = c


def square(c, width: int):
    for dy in range(width):
        for dx in range(width):
            yield c[0] + dx, c[1] + dy


def levels(z: np.ndarray, steps, water: np.ndarray, roads: np.ndarray, cliff_slope: float, cell_m: float) -> np.ndarray:
    """Height picture: `z` cut at `steps` (metres) into levels 0-3. A step is
    a cliff where the hillside is steeper than `cliff_slope`, else, and
    wherever a road climbs it, two rows of ramp."""
    z = ndimage.gaussian_filter(z, 2.0)
    gy, gx = np.gradient(z, cell_m)
    slope = ndimage.gaussian_filter(np.hypot(gx, gy), 3.0)
    lv = np.digitize(z, steps)
    # Banks lie low, and small bumps and hollows go.
    lv[ndimage.binary_dilation(water, iterations=3)] = 0
    for k in (1, 2, 3):
        up = drop_small(lv >= k, 120)
        lv = np.where(up, np.maximum(lv, k), np.minimum(lv, k - 1))
    # Never two levels in one step.
    for _ in range(4):
        low = ndimage.minimum_filter(lv, 7)
        lv = np.minimum(lv, low + 1)
    grey = np.array(LEVEL, np.uint8)[lv]
    near_road = ndimage.binary_dilation(roads, iterations=2)
    for k in (1, 2, 3):
        up = lv >= k
        rim = up & ~ndimage.binary_erosion(up, np.ones((3, 3)), iterations=2, border_value=1) & (lv == k)
        gentle = drop_small(rim & (slope < cliff_slope), 14)
        steep = drop_small(rim & ~gentle, 14)
        grey[(rim & ~steep) | (rim & near_road)] = RAMP[k]
    return grey


def drop_small(m: np.ndarray, cells: int) -> np.ndarray:
    lab, n = ndimage.label(m, np.ones((3, 3)))
    size = np.bincount(lab.ravel())
    keep = size >= cells
    keep[0] = False
    return keep[lab]


def canvas(country: Country, steps, cliff_slope: float, cell_m: float, house_share: float = 0.42) -> Canvas:
    c = Canvas()
    woods = np.maximum(country.cover("wood"), country.cover("forest")) > 0.5
    water = drop_small(country.cover("water") > 0.45, 12)
    for s in country.shapes["river"]:
        for line in s["outer"]:
            for x, y in trace(line, 2):
                if c.inside(x, y):
                    water[y, x] = True
    houses = country.cover("building") > house_share
    c.t[drop_small(woods, 6)] = FOREST
    for s in country.shapes["trees"]:
        for line in s["outer"]:
            for x, y in trace(line, 1):
                if c.inside(x, y):
                    c.t[y, x] = FOREST
    c.t[houses] = BUILDING
    c.t[water] = WATER
    road = np.zeros_like(water)
    deck = np.zeros_like(water)
    for s in sorted((s for s in country.shapes["road"] if s["tag"] in ROAD_WIDTH), key=lambda s: ROAD_WIDTH[s["tag"]]):
        for line in s["outer"]:
            for x, y in trace(line, ROAD_WIDTH[s["tag"]]):
                if c.inside(x, y):
                    road[y, x] = True
                    deck[y, x] |= s["bridge"]
    # A road beside the river may share its cells; only real bridges cross.
    deck = ndimage.binary_dilation(deck, iterations=1) & road & water
    c.t[road] = ROAD
    c.t[deck] = BRIDGE
    c.h = levels(country.z, steps, water, road, cliff_slope, cell_m)
    return c


def preview(c: Canvas, scale: int = 4) -> Image.Image:
    a = c.t.astype(float) * (0.55 + c.h[:, :, None] / 255.0 * 0.45)
    a = np.where((c.t == PLAIN).all(2)[:, :, None], np.dstack([90 + c.h * 0.5] * 2 + [70 + c.h * 0.3]), a)
    ramp = np.isin(c.h, RAMP[1:])
    a[ramp] = a[ramp] * 0.7 + np.array([255, 200, 120]) * 0.3
    return Image.fromarray(a.clip(0, 255).astype(np.uint8)).resize((c.t.shape[1] * scale, c.t.shape[0] * scale), Image.NEAREST)
