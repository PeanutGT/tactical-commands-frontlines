"""Shapes the relief of a map made of explicit ramps, in two steps.

    python tools/shape_relief.py <map> --tidy    (once, on a height.png fresh from its maker)
    python tools/shape_relief.py <map>           (after every change of height.png, terrain.png or map.json)
    (Godot import)

--tidy rounds the outlines of the height levels in height.png and bends the
ruler-straight edges round the bases. The rules read that file, so it keeps
off everything that counts: cliffs, mountains, water, buildings, points and
bases stay as they are, and no new cliff appears.

Both write relief.png: how high the 3D view shows each cell. A level is
flat ground with a short steep ramp at its edge; here it becomes a hill that
climbs over some 15 cells, level under each building, point and base, sharp
only at cliffs. Only looks: the step from one level to the next stays where
it is, half way up the slope. Red and green hold the height, 0-65535 for
level 0 to 3.
"""
from pathlib import Path
import json
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

from make_wide import BRIDGE, BUILDING, FORD, HQ, LEVEL, WATER

MAPS = Path(__file__).resolve().parent.parent / "maps"
RAMPS = (42, 127, 212)
ROCK = 85
POINT = (255, 255, 0)
BOX = np.ones((3, 3), bool)
# How far outlines are rounded (cells); how far and how near a base they bend.
ROUND, BEND, BEND_NEAR = 3.0, 0.49, 30
CRUMB = 60
# Rounds of evening out: each spreads a slope a little further.
ROUNDS, SHARE = 100, 0.2
# How hard ground is held to its own level each round: wide ground, and
# hollows and knolls narrower than NARROW cells, which would else be lost.
PULL, PULL_NARROW, NARROW = 0.006, 0.06, 13


class Ground:
    def __init__(self, name: str) -> None:
        self.dir = MAPS / name
        self.t = np.array(Image.open(self.dir / "terrain.png").convert("RGB"))
        self.grey = np.array(Image.open(self.dir / "height.png").convert("L"))
        self.h, self.w = self.grey.shape
        mask = Image.open(self.dir / "mask.png").convert("L").resize((self.w, self.h), Image.NEAREST)
        self.rock = np.array(mask) == ROCK
        self.config = json.loads((self.dir / "map.json").read_text(encoding="utf-8"))
        self.wet = self.of(WATER, BRIDGE, FORD)
        self.house, self.point = self.of(BUILDING), self.of(POINT)
        # A base: its bunker and the ground round it that the maker levelled.
        self.base = np.zeros_like(self.wet)
        for k in self.slices(self.of(HQ)):
            y, x = k[0].start, k[1].start
            self.base[max(0, y - 9):y + 15, max(0, x - 8):x + 13] = True

    def of(self, *colours) -> np.ndarray:
        return np.any([(self.t == c).all(2) for c in colours], axis=0)

    @staticmethod
    def slices(m: np.ndarray) -> list:
        return nd.find_objects(nd.label(m, BOX)[0])

    def plots(self) -> list:
        """Cells that lie level, each as an index: houses and points."""
        lot = np.zeros(self.wet.shape, int)
        lots = self.config.get("lots", [])
        for k, (x, y, w, h, *_rest) in enumerate(lots):
            lot[y:y + h, x:x + w] = k + 1
        rest, n = nd.label(self.house & (lot == 0))
        lot[rest > 0] = rest[rest > 0] + len(lots)
        n += len(lots)
        point, _m = nd.label(nd.binary_dilation(self.point, BOX) & ~self.wet)
        lot[point > 0] = point[point > 0] + n
        return [np.nonzero(lot == k) for k in np.unique(lot) if k > 0]


def level_of(grey: np.ndarray) -> np.ndarray:
    return -(-grey.astype(int) // 85)


def cliffs(grey: np.ndarray) -> tuple:
    """(right, below): whether a cliff parts a cell from its neighbour there
    (GameMap.cliff_between); the last column and row are never."""
    level, ramp = level_of(grey), np.isin(grey, RAMPS)
    out = []
    for axis in (1, 0):
        d = abs(np.diff(level, axis=axis))
        a, b = (ramp[:, :-1], ramp[:, 1:]) if axis == 1 else (ramp[:-1], ramp[1:])
        cut = (d > 1) | ((d == 1) & ~a & ~b)
        out.append(np.pad(cut, ((0, 0), (0, 1)) if axis == 1 else ((0, 1), (0, 0))))
    return tuple(out)


def beside(cut: tuple) -> np.ndarray:
    right, below = cut
    out = right | below
    out[:, 1:] |= right[:, :-1]
    out[1:] |= below[:-1]
    return out


def big(m: np.ndarray) -> np.ndarray:
    """The parts of `m` that are more than a crumb."""
    part = nd.label(m)[0]
    return m & (np.bincount(part.ravel()) >= CRUMB)[part]


def tidy(g: Ground) -> None:
    old, was = g.grey.copy(), level_of(g.grey)
    cut = cliffs(old)
    held = nd.binary_dilation(beside(cut), BOX, iterations=3) | nd.binary_dilation(g.rock, BOX, iterations=3)
    held |= nd.binary_dilation(g.wet, BOX, iterations=3) | nd.binary_dilation(g.house, BOX, iterations=2)
    held |= nd.binary_dilation(g.point, BOX, iterations=2) | nd.binary_dilation(g.base, BOX, iterations=2)
    noise = nd.gaussian_filter(np.random.default_rng(7).standard_normal(was.shape), 5.0)
    # Bases lie on a levelled rectangle: its ground runs on in uneven lobes.
    away, (by, bx) = nd.distance_transform_edt(~g.base, return_indices=True)
    bend = np.clip(0.5 + noise / noise.std() * 0.5, 0, 1) * BEND * np.clip(1.5 - away / BEND_NEAR, 0, 1)
    home = was[by, bx]
    level = np.zeros_like(was)
    for k in (1, 2, 3):
        level += nd.gaussian_filter((was >= k).astype(float), ROUND, mode="nearest") + np.where(home >= k, bend, -bend) > 0.5
    level = np.where(held, was, level)
    # Never two levels in one step but where they were.
    for _ in range(4):
        level = np.where(held, level, np.minimum(level, nd.minimum_filter(level, 3) + 1))
    grey = np.array(LEVEL, np.uint8)[level]
    ramp = (level > 0) & (nd.minimum_filter(level, 5) < level)
    grey[ramp] = np.array((0, *RAMPS), np.uint8)[level[ramp]]
    grey = np.where(held, old, grey)
    # No outline may be pinched off into a crumb: there the old one stays.
    for _ in range(4):
        for k in range(4):
            for m, before in ((level_of(grey) >= k, was >= k), (level_of(grey) < k, was < k)):
                crumb = m & ~big(m) & big(before)
                back = nd.binary_dilation(crumb, BOX, iterations=8)
                grey[back] = old[back]
    # Where the new outline meets ground that is held, it may lack its ramp.
    for _ in range(6):
        extra = [a & ~b for a, b in zip(cliffs(grey), cut)]
        if not any(e.any() for e in extra):
            break
        bad = nd.binary_dilation(beside(tuple(extra)), BOX)
        grey[bad] = old[bad]
        bad = beside(tuple(a & ~b for a, b in zip(cliffs(grey), cut)))
        up = bad & (level_of(grey) > nd.minimum_filter(level_of(grey), footprint=nd.generate_binary_structure(2, 1)))
        grey[up] = np.array((0, *RAMPS), np.uint8)[level_of(grey)[up]]
    now = cliffs(grey)
    print("  cells of another level:", (level_of(grey) != was).sum(), " cliffs new/gone:",
          sum(int((a & ~b).sum()) for a, b in zip(now, cut)), sum(int((b & ~a).sum()) for a, b in zip(now, cut)))
    g.grey = grey
    Image.fromarray(np.dstack([grey] * 3)).save(g.dir / "height.png")


def relief(g: Ground) -> np.ndarray:
    """Height of each cell (levels)."""
    level = level_of(g.grey)
    right, below = cliffs(g.grey)
    held = nd.binary_dilation(beside((right, below)), BOX, iterations=2) | nd.binary_dilation(g.wet, BOX) | g.base
    plots = g.plots()
    cells = np.concatenate([np.ravel_multi_index(p, level.shape) for p in plots])
    which = np.repeat(np.arange(len(plots)), [len(p[0]) for p in plots])
    size = np.bincount(which)
    z = level.astype(float)
    yy, xx = np.mgrid[:NARROW, :NARROW] - NARROW // 2
    disc = np.hypot(yy, xx) <= NARROW / 2
    pull = np.full(z.shape, PULL)
    for k in range(4):
        part = np.pad(level == k, NARROW, mode="edge")
        wide = nd.binary_opening(part, disc)[NARROW:-NARROW, NARROW:-NARROW]
        pull[(level == k) & ~wide] = PULL_NARROW
    pull = nd.gaussian_filter(pull, 1.5)
    for _ in range(ROUNDS):
        step = np.zeros_like(z)
        d = np.where(right[:, :-1], 0, np.diff(z, axis=1)) * SHARE
        step[:, :-1] += d
        step[:, 1:] -= d
        d = np.where(below[:-1], 0, np.diff(z, axis=0)) * SHARE
        step[:-1] += d
        step[1:] -= d
        # The step between two levels stays half way up the slope.
        z = np.clip(z + step + (level - z) * pull, level - 0.5, level + 0.5)
        z[held] = level[held]
        flat = z.ravel()
        flat[cells] = (np.bincount(which, flat[cells]) / size)[which]
    return z


def main() -> None:
    g = Ground(sys.argv[1])
    if "--tidy" in sys.argv:
        tidy(g)
    z = relief(g)
    v = np.round(z / 3 * 65535).astype(np.uint16)
    Image.fromarray(np.dstack([v >> 8, v & 255, np.zeros_like(v)]).astype(np.uint8)).save(g.dir / "relief.png")
    d = np.hypot(*np.gradient(z))
    print(" ", sys.argv[1], "steepest off the cliffs: %.2f levels a cell" % d[~nd.binary_dilation(beside(cliffs(g.grey)), BOX, iterations=3)].max())


if __name__ == "__main__":
    main()
