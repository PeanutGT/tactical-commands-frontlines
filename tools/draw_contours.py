"""Contour map of the ground as the 3D view shows it.

    godot --headless --path . --script res://tools/dump_heights.gd -- <folder> <map>
    python tools/draw_contours.py <folder>/<map>.f32 <map> <picture.png> [--maps=<maps folder>] [--at=x0,y0,x1,y1]

Three lines to each height level, the one half way up bold: lines close
together are a steep slope, red ones a cliff nobody can climb. Colours give
the level (0-3), brown the mountains; land out of play is pale.
"""
from pathlib import Path
import json
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from matplotlib.colors import LinearSegmentedColormap  # noqa: E402
from matplotlib.lines import Line2D  # noqa: E402
from matplotlib.patches import Patch  # noqa: E402
from PIL import Image  # noqa: E402

FINE = 4  # HeightField.FINE
RAMPS = (42, 127, 212)
ROCK = 85
TINTS = LinearSegmentedColormap.from_list("ground", [(0.0, "#a9c58f"), (0.16, "#d3d994"), (0.33, "#edd58c"), (0.5, "#d9a566"), (0.7, "#a87850"), (1.0, "#7d5c48")])
SIDES = {"player": "#1f57b5", "enemy": "#b3261e", "none": "#333333"}


def cliffs(grey: np.ndarray) -> list:
    """Cell borders nobody can climb (GameMap.cliff_between), as segments."""
    level, ramp = -(-grey // 85), np.isin(grey, RAMPS)
    out = []
    for dy, dx in ((0, 1), (1, 0)):
        h, w = grey.shape
        a, b = np.s_[:h - dy, :w - dx], np.s_[dy:, dx:]
        d = abs(level[a] - level[b])
        for y, x in np.argwhere((d > 1) | ((d == 1) & ~ramp[a] & ~ramp[b])):
            out.append([(x + dx, y + dy), (x + 1, y + 1)])
    return out


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    folder = Path(opts.get("maps", Path(__file__).resolve().parent.parent / "maps")) / args[1]
    d = json.loads((folder / "map.json").read_text(encoding="utf-8"))
    grey = np.array(Image.open(folder / "height.png").convert("L")).astype(int)
    h, w = grey.shape
    z = np.fromfile(args[0], np.float32).reshape(h * FINE, w * FINE)
    t = np.array(Image.open(folder / "terrain.png").convert("RGB"))
    mask = np.array(Image.open(folder / "mask.png").convert("L").resize((w, h), Image.NEAREST))
    x0, y0, x1, y1 = (float(v) for v in opts.get("at", f"0,0,{w},{h}").split(","))
    span = max(x1 - x0, y1 - y0)
    big = 288 / span

    plt.rcParams["font.family"] = ["Microsoft JhengHei", "sans-serif"]
    fig, ax = plt.subplots(figsize=(14, 14 * (y1 - y0) / (x1 - x0) + 0.9), layout="constrained")
    ax.imshow(z, cmap=TINTS, vmin=0, vmax=6, extent=(0, w, h, 0), interpolation="bilinear")
    wet = np.zeros((h, w, 4))
    from make_wide import BRIDGE, FORD, WATER
    wet[(t == WATER).all(2) | (t == BRIDGE).all(2)] = (0.42, 0.62, 0.83, 1)
    wet[(t == FORD).all(2)] = (0.62, 0.79, 0.90, 1)
    ax.imshow(wet, extent=(0, w, h, 0), interpolation="nearest")
    for r in d.get("roads", []):
        line = np.array(r["line"])
        ax.plot(line[:, 0], line[:, 1], color="white", lw=(2.6 if r["kind"] == "main" else 1.3) * min(big, 3), alpha=0.85, solid_capstyle="round", zorder=2)
    gx, gy = (np.arange(w * FINE) + 0.5) / FINE, (np.arange(h * FINE) + 0.5) / FINE
    rows, cols = np.nonzero(np.repeat(np.repeat((wet[..., 3] > 0), FINE, 0), FINE, 1))
    land = z.copy()
    land[rows, cols] = np.nan
    ax.contour(gx, gy, land, [k + s for k in range(3) for s in (1 / 6, 5 / 6)], colors="#6b4a2b", linewidths=0.55, zorder=3)
    ax.contour(gx, gy, land, [0.5, 1.5, 2.5], colors="#4a2f17", linewidths=1.5, zorder=3)
    ax.contour(gx, gy, land, [3.5, 4.5, 5.5, 6.5, 7.5], colors="#5b4333", linewidths=0.6, zorder=3)
    from matplotlib.collections import LineCollection
    ax.add_collection(LineCollection(cliffs(grey), colors="#d01c1c", linewidths=1.6 * min(big, 2), zorder=4))
    out = np.zeros((h, w, 4))
    out[(mask < 128) & (mask != ROCK)] = (1, 1, 1, 0.5)
    ax.imshow(out, extent=(0, w, h, 0), interpolation="nearest", zorder=5)
    for p in d["points"]:
        if x0 < p["x"] < x1 and y0 < p["y"] < y1:
            ax.plot(p["x"], p["y"], "o", ms=8, color=SIDES[p["home"]], mec="white", zorder=6)
            ax.annotate(p["name"], (p["x"], p["y"]), xytext=(7, 5), textcoords="offset points", fontsize=11, weight="bold", color=SIDES[p["home"]], zorder=7,
                        path_effects=[__import__("matplotlib.patheffects", fromlist=["x"]).withStroke(linewidth=3, foreground="white")])
    ax.set(xlim=(x0, x1), ylim=(y1, y0), title=f"{d['name']}　等高線圖{opts.get('note', '')}")
    ax.title.set_fontsize(17)
    ax.tick_params(labelsize=8)
    keys = [Patch(color=TINTS(k / 6), label=f"高度 {k}") for k in range(4)] + [Patch(color=TINTS(0.9), label="山（不能走）")]
    keys += [Line2D([], [], color="#4a2f17", lw=1.5, label="坡的正中"), Line2D([], [], color="#6b4a2b", lw=0.6, label="坡腳、坡頂"), Line2D([], [], color="#d01c1c", lw=2, label="懸崖（爬不上）")]
    fig.legend(handles=keys, loc="outside lower center", ncols=8, fontsize=11, frameon=False)
    fig.savefig(args[2], dpi=130)


if __name__ == "__main__":
    main()
