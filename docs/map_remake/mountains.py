"""Where a sketch's ground cannot be walked, by the game's own rules
(GameMap.cliff_between): a step between height levels is a cliff unless a
ramp climbs it, and roads always get ramps. Steep mountain blocks no road
goes through are closed as a whole (holes in the map's mask). Writes
closed_<map>.json: the blocks as a cell bitmap and the cliff sides, and
checks that all roads, points and headquarters can be reached.

    python mountains.py hecheng|gaotai|hegu|hewan
"""
import json, math, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from plan import M, N
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools" / "real_map"))
import raster
from raster import LEVEL, RAMP

STEPS = {"hecheng": [50, 62, 76], "gaotai": [82, 112, 150], "hegu": [222, 262, 320], "hewan": [172, 205, 250]}
CLIFF, STEEP = 0.12, 0.17  # rise over run: a cliff's side; a mountain nobody crosses
ROOM, AROUND = 3, 8  # cells kept open beside a road and round a point


def disc(r): return np.hypot(*np.mgrid[-r:r + 1, -r:r + 1]) <= r + .3


def work(k):
    m = M[k]; c = raster.Country(m["src"]); net = json.load(open(f"roads_{k}.json"))
    def draw(f, scale=4):
        im = Image.new("L", (N * scale, N * scale), 0); f(ImageDraw.Draw(im), scale)
        return np.asarray(im, float).reshape(N, scale, N, scale).mean((1, 3))
    zone = draw(lambda d, s: d.polygon([(x * s, y * s) for x, y in m["zone"]], fill=1)) > .5
    road = np.zeros((N, N), bool)
    for r in net["roads"]:
        for x, y in raster.trace(r["line"], 1):
            if 0 <= x < N and 0 <= y < N: road[y, x] = True
    water = raster.drop_small(c.cover("water") > .45, 12)
    for q in c.shapes["river"]:
        for l in q["outer"]:
            for x, y in raster.trace(l, 2):
                if 0 <= x < N and 0 <= y < N: water[y, x] = True
    keep = np.zeros((N, N), bool)
    for x, y in [p[0] for p in m["pts"]]: keep[int(y), int(x)] = True
    keep = nd.binary_dilation(keep, disc(AROUND))
    for x, y in m["hq"]: keep[int(max(0, y - 13)):int(y + 14), int(max(0, x - 13)):int(x + 14)] = True
    open_ = keep | nd.binary_dilation(road, disc(ROOM))
    gy, gx = np.gradient(nd.gaussian_filter(c.z, 1.5), 20); slope = nd.gaussian_filter(np.hypot(gx, gy), 2.0)
    shut = nd.binary_closing(np.pad((slope > STEEP) & ~water, 6), disc(4))[6:-6, 6:-6] & ~open_ & ~water
    shut = nd.binary_opening(shut, disc(2))
    # Pockets inside the mountains nothing leads to are mountain too.
    lab, _ = nd.label(~shut | water); used = np.unique(lab[(road | keep) & zone]); shut |= ~np.isin(lab, used) & ~water
    shut = raster.drop_small(shut & zone, 90)
    h = raster.levels(c.z, STEPS[k], water, road, CLIFF, 20.0)
    for x, y in [p[0] for p in m["pts"]] + list(m["hq"]):  # as the maker levels the ground there
        r = 13 if (x, y) in m["hq"] else 3; a = np.s_[max(0, y - r):y + r + 1, max(0, x - r):x + r + 1]
        v = int(h[y, x]); h[a] = v if v in LEVEL else LEVEL[RAMP.index(v)]
        ring = np.zeros((N, N), bool); ring[a] = True; ring = nd.binary_dilation(ring, iterations=2) & ~ring & (nd.binary_dilation(road, disc(2)) if r < 13 else True)
        base = LEVEL.index(int(h[y, x]))
        for yy, xx in zip(*np.nonzero(ring)):
            w = int(h[yy, xx]); l = LEVEL.index(w) if w in LEVEL else RAMP.index(w)
            if l != base: h[yy, xx] = RAMP[max(1, max(l, base))]
    ramp = np.isin(h, RAMP[1:]); lv = np.zeros((N, N), int)
    for i in range(4): lv[(h == LEVEL[i]) | (i > 0 and h == RAMP[i])] = i
    cross = np.zeros((N, N), bool)
    for x, y, _ in net["crossings"]: cross[int(y), int(x)] = True
    wet = water & ~nd.binary_dilation(road, disc(1))
    go = zone & ~wet & ~shut
    def cliff(a, b, ra, rb): d = abs(a - b); return (d >= 2) | ((d == 1) & ~ra & ~rb)
    right = cliff(lv[:, :-1], lv[:, 1:], ramp[:, :-1], ramp[:, 1:]); down = cliff(lv[:-1], lv[1:], ramp[:-1], ramp[1:])
    seen = np.zeros((N, N), bool); x, y = map(int, m["hq"][0]); seen[y, x] = True
    while True:
        s = seen.copy()
        s[:, 1:] |= seen[:, :-1] & ~right; s[:, :-1] |= seen[:, 1:] & ~right; s[1:] |= seen[:-1] & ~down; s[:-1] |= seen[1:] & ~down
        s &= go
        if (s == seen).all(): break
        seen = s
    # Ground that cliffs cut off all round is closed with the mountain.
    lab, _ = nd.label(go & ~seen); size = np.bincount(lab.ravel()); size[0] = 0
    shut |= (size > 60)[lab]; go &= ~shut
    bad = [n for (x, y), n in [(h_, "HQ") for h_ in m["hq"]] + [(p[0], p[1]) for p in m["pts"]] if not seen[int(y), int(x)]]
    lost = go & ~seen; l2, n = nd.label(lost); big = [(int(x), int(y), int((l2 == i + 1).sum())) for i, (y, x) in enumerate(nd.center_of_mass(lost, l2, range(1, n + 1))) if (l2 == i + 1).sum() > 60]
    print("  landmarks on closed ground:", [n.split("：")[0] for (x, y), n in m["lm"] if shut[int(y), int(x)]])
    print(k, "closed %.1f%% of the zone" % (100 * shut.sum() / zone.sum()), "blocks", nd.label(shut)[1], "| roads in closed", int((road & shut & zone).sum()),
          "| road cells unreached", int((road & zone & ~seen).sum()), "| unreached", bad, "| pockets", big, "| level shares", np.bincount(lv[zone], minlength=4) * 100 // zone.sum())
    sides = []
    for yy, xx in zip(*np.nonzero(right & zone[:, 1:] & ~shut[:, :-1] & ~shut[:, 1:])): sides.append([int(xx) + 1, int(yy), int(xx) + 1, int(yy) + 1])
    for yy, xx in zip(*np.nonzero(down & zone[1:] & ~shut[:-1] & ~shut[1:])): sides.append([int(xx), int(yy) + 1, int(xx) + 1, int(yy) + 1])
    json.dump({"closed": ["".join("#" if v else "." for v in r) for r in shut], "cliffs": sides}, open(f"closed_{k}.json", "w"), separators=(",", ":"))


if __name__ == "__main__":
    work(sys.argv[1])
