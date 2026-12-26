"""Makes the ground materials of the 3D view and the ripple map of its water.

    python tools/make_ground_textures.py [art/ground]

Every picture is SIZE px, tiles without seams (all noise is periodic) and
covers TILE_CELLS cells of 20 m in the game. RGB is the colour with a little
light baked in from the bottom left, where the sun of Battle3D stands, alpha the height of the material (stones and
tufts stand out, so borders between two materials follow them). water.png holds
two ripple normals: RG broad waves, BA fine ones. Same seed, same pictures.
Needs numpy, scipy and Pillow.
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

SIZE = 512
TILE_CELLS = 5
rng = np.random.default_rng(20261224)
yy, xx = np.mgrid[0:SIZE, 0:SIZE] / SIZE


def norm(a):
    lo, hi = np.percentile(a, [0.5, 99.5])
    return np.clip((a - lo) / (hi - lo), 0, 1)


def noise(lo: float, hi: float, slope: float = 1.0):
    """Periodic noise holding waves of lo..hi periods across the picture."""
    f = np.fft.fftfreq(SIZE) * SIZE
    r = np.hypot(*np.meshgrid(f, f))
    amp = np.where((r >= lo) & (r <= hi), 1.0 / np.maximum(r, 1) ** slope, 0)
    spec = np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * amp
    return norm(np.real(np.fft.ifft2(spec)))


def blur(a, s):
    return nd.gaussian_filter(a, s, mode="wrap")


def light(h, strength):
    """Shading of height `h` lit from the bottom left, around 1."""
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
    gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    return np.clip(1 + (gx * 0.8 - gy * 1.15) * strength, 0.45, 1.6)


def cells(n, warp=None):
    """Periodic Voronoi: distance to the nearest point, to the border, and a
    random number per cell. `warp` bends the borders."""
    from scipy.spatial import cKDTree
    p = rng.random((n, 2))
    ids = np.arange(n)
    pts = np.concatenate([p + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    d, k = cKDTree(pts).query(np.stack([xx, yy], -1) + (0 if warp is None else warp), k=2)
    scale = np.sqrt(n)
    return d[..., 0] * scale, (d[..., 1] - d[..., 0]) * scale, rng.random(n)[np.tile(ids, 9)[k[..., 0]]]


def ramp(t, *colours):
    c = np.array(colours, float)
    x = np.clip(t, 0, 1) * (len(c) - 1)
    i = np.minimum(x.astype(int), len(c) - 2)
    return c[i] + (c[i + 1] - c[i]) * (x - i)[..., None]


def blades(count, length, width, spread=np.pi, lean=0.0):
    """Height map of short strokes, brighter towards their tip."""
    h = np.zeros((SIZE, SIZE))
    x, y = rng.random((2, count)) * SIZE
    a = lean + (rng.random(count) - 0.5) * 2 * spread
    lum = 0.45 + 0.55 * rng.random(count)
    for s in np.linspace(0, 1, int(length * 1.5)):
        bend = a + s * 0.5
        px = (x + np.cos(bend) * s * length).astype(int)
        py = (y + np.sin(bend) * s * length).astype(int)
        for w in range(width):
            i, j = py % SIZE, (px + w) % SIZE
            np.maximum.at(h, (i, j), lum * (0.35 + 0.65 * s))
    return h


def save(out, name, rgb, height):
    a = np.concatenate([np.clip(rgb, 0, 255), np.clip(height, 0, 1)[..., None] * 255], -1)
    Image.fromarray(a.astype(np.uint8), "RGBA").save(f"{out}/{name}.png", optimize=True)
    print(name, np.round(rgb.reshape(-1, 3).mean(0)).astype(int))


def grass(dark, mid, pale, earth, thin):
    h = np.maximum(blades(26000, 9, 1), blades(9000, 13, 1) * 1.05)
    h = np.clip(blur(h, 0.5) * 1.15, 0, 1)
    tone = 0.55 * noise(2, 14) + 0.45 * noise(10, 60, 0.6)
    rgb = ramp(0.55 * tone + 0.45 * h, dark, mid, pale)
    bare = np.clip((noise(4, 40, 0.8) - (1 - thin)) * 5, 0, 1)[..., None] * (1 - 0.6 * h[..., None])
    rgb = rgb * (1 - bare) + np.array(earth) * (0.85 + 0.3 * noise(20, 120, 0.4))[..., None] * bare
    return rgb * light(blur(h, 0.8), 0.55)[..., None], 0.35 + 0.65 * h


def stones(count, rgb, height, lo, hi, tint, size):
    d, edge, own = cells(count)
    on = (own > 1 - size)
    body = np.clip(edge * 1.6 - 0.15, 0, 1) * np.clip(1.25 - d * 1.3, 0, 1) * on
    m = np.clip(body * 6, 0, 1)[..., None]
    dome = np.sqrt(np.clip(body, 0, 1))
    col = np.array(tint) * (lo + (hi - lo) * ((own * 7.3) % 1))[..., None] * light(blur(dome, 0.7), 1.3)[..., None]
    shade = 1 - 0.35 * np.clip(np.roll(m[..., 0], (2, 2), (0, 1)) - m[..., 0], 0, 1)[..., None]
    return rgb * shade * (1 - m) + col * m, np.maximum(height, m[..., 0] * (0.55 + 0.45 * dome))


def earth(a, b, c, rough=1.0):
    h = 0.5 * noise(3, 30) + 0.5 * noise(20, 160, 0.5)
    return ramp(0.6 * noise(2, 20) + 0.4 * noise(20, 200, 0.4), a, b, c) * light(blur(h, 1.0), 2.2 * rough)[..., None], h * 0.6


def main(out: str) -> None:
    save(out, "grass", *grass((74, 90, 46), (104, 121, 64), (139, 149, 86), (118, 104, 74), 0.16))
    save(out, "dry_grass", *grass((112, 108, 62), (144, 137, 84), (173, 163, 110), (134, 117, 86), 0.34))

    rgb, h = earth((104, 86, 62), (128, 108, 80), (150, 130, 99))
    save(out, "dirt", *stones(900, rgb, h, 0.8, 1.15, (148, 138, 120), 0.18))

    rgb, h = earth((140, 128, 104), (164, 151, 124), (184, 171, 143), 0.6)
    rgb, h = stones(5200, rgb, h, 0.7, 1.15, (150, 145, 134), 0.45)
    save(out, "gravel", *stones(500, rgb, h, 0.75, 1.1, (146, 142, 134), 0.12))

    # Rock: tilted beds broken by cracks, lichen on top.
    bend = np.stack([noise(3, 40, 1.1), noise(3, 40, 1.1)], -1) * 0.16 - 0.08
    d, edge, own = cells(60, bend)
    d2, edge2, own2 = cells(420, bend * 0.6)
    h = np.clip(0.45 * own + 0.25 * own2 + 0.3 * noise(6, 160, 0.9), 0, 1) * (0.55 + 0.45 * np.clip(edge * 6, 0, 1)) * (0.8 + 0.2 * np.clip(edge2 * 4, 0, 1))
    rgb = ramp(0.5 * h + 0.5 * noise(3, 60, 0.8), (98, 91, 78), (131, 123, 107), (163, 154, 136))
    lichen = np.clip((noise(6, 60, 0.7) - 0.66) * 5, 0, 1)[..., None] * 0.5
    rgb = rgb * (1 - lichen) + np.array((122, 126, 84)) * lichen
    save(out, "rock", rgb * light(blur(h, 1.2), 2.2)[..., None], h)

    # Paved road: patched, cracked, dusty.
    d, edge, own = cells(26)
    patch = (own > 0.72)[..., None]
    grit = noise(80, 256, 0.0)
    rgb = ramp(0.6 * noise(2, 16) + 0.4 * grit, (104, 103, 100), (122, 120, 115), (140, 137, 130))
    rgb = np.where(patch, rgb * 0.96, rgb)
    d2, edge2, _ = cells(70)
    line = np.clip(1 - edge2 * 22, 0, 1) * (noise(3, 12) > 0.58)
    save(out, "paved", rgb * (1 - 0.22 * line)[..., None] * light(blur(grit, 0.7), 0.35)[..., None], 0.55 + 0.2 * grit - 0.3 * line)

    # Fields: rows run along x. 18 rows to the tile (one every 5.5 m).
    wob = (noise(2, 8) - 0.5) * 0.012
    def rows(n):
        return 0.5 + 0.5 * np.cos((yy + wob) * n * 2 * np.pi)
    r = rows(20)
    h = np.clip(0.6 * r + 0.4 * noise(20, 160, 0.5), 0, 1)
    rgb = ramp(0.5 * h + 0.5 * noise(3, 40), (92, 72, 52), (116, 93, 68), (138, 114, 86))
    save(out, "plough", rgb * light(blur(h, 1.0), 1.1)[..., None], h)

    b = blur(blades(30000, 7, 1, 0.5, -np.pi / 2), 0.4)
    r = rows(40) ** 0.7
    h = np.clip(b * (0.5 + 0.5 * r), 0, 1)
    rgb = ramp(0.65 * h + 0.35 * noise(2, 20), (138, 118, 74), (166, 145, 94), (190, 170, 118))
    save(out, "wheat", rgb * light(blur(h, 0.7), 0.5)[..., None], h)

    r = rows(20) ** 1.6
    leaf = np.clip(blur(blades(20000, 6, 2), 0.6) * 1.2, 0, 1) * np.clip(r * 1.7 - 0.25, 0, 1)
    soil, _ = earth((104, 86, 62), (120, 100, 74), (136, 116, 88))
    m = np.clip(leaf * 2.2, 0, 1)[..., None]
    rgb = soil * 0.9 * (1 - m) + ramp(leaf, (66, 84, 42), (92, 112, 56), (124, 142, 78)) * m
    save(out, "crop", rgb * light(blur(leaf, 0.9), 0.8)[..., None], leaf)

    # Forest floor: leaves over dark earth.
    soil, h = earth((62, 54, 38), (80, 70, 48), (98, 86, 60))
    d, edge, own = cells(6500)
    lf = (own > 0.45) & (d < 0.62)
    leaf = ramp((own * 9.1) % 1, (92, 78, 44), (116, 94, 54), (88, 94, 50), (134, 112, 68))
    m = blur(lf.astype(float), 0.5)[..., None] * 0.8
    save(out, "litter", (soil * (1 - m) + leaf * m) * light(blur(h + m[..., 0] * 0.4, 0.8), 0.8)[..., None], np.clip(h + 0.4 * m[..., 0], 0, 1))

    # Mud of banks and wet hollows: smooth, with puddle rims and tufts.
    h = 0.7 * noise(3, 18) + 0.3 * noise(30, 140, 0.6)
    rgb = ramp(h, (70, 62, 46), (92, 81, 59), (118, 105, 78)) * light(blur(h, 1.5), 3.0)[..., None]
    tuft = np.clip(blur(blades(5000, 9, 1), 0.5) * 1.3, 0, 1) * (noise(6, 40, 0.5) > 0.5)
    m = np.clip(tuft * 2, 0, 1)[..., None]
    save(out, "mud", rgb * (1 - m) + ramp(tuft, (74, 84, 44), (112, 120, 66), (146, 148, 92)) * m, np.clip(h * 0.6 + tuft * 0.5, 0, 1))

    # Bridge deck: slabs across the road (x along the bridge).
    joint = np.abs(((xx * 10) % 1) - 0.5) * 2
    kerf = np.clip((joint - 0.93) * 14, 0, 1)
    rgb = ramp(0.5 * noise(3, 30) + 0.3 * noise(40, 256, 0.2) + 0.2 * ((np.floor(xx * 10) * 0.37) % 1)[...], (118, 114, 105), (140, 135, 124), (158, 152, 139))
    save(out, "deck", rgb * (1 - 0.45 * kerf)[..., None], 0.7 - 0.5 * kerf)

    def ripple(lo, hi, slope, k):
        a = noise(lo, hi, slope)
        a = 1 - np.abs(a * 2 - 1) ** 1.3
        a = blur(a, 1.0)
        gx = (np.roll(a, -1, 1) - np.roll(a, 1, 1)) * k
        gy = (np.roll(a, -1, 0) - np.roll(a, 1, 0)) * k
        return gx, gy
    n = [*ripple(3, 16, 1.2, 9.0), *ripple(14, 60, 1.0, 5.0)]
    a = np.clip(np.stack(n, -1) * 0.5 + 0.5, 0, 1) * 255
    Image.fromarray(a.astype(np.uint8), "RGBA").save(f"{out}/water.png", optimize=True)

    # Sand: wind ripples across the picture, a few shells of gravel. Made last,
    # so the pictures above keep their random numbers.
    wave = (noise(2, 9) - 0.5) * 0.05
    r = 0.5 + 0.5 * np.cos((yy + wave) * 26 * 2 * np.pi)
    h = np.clip(0.45 * r * noise(2, 10) + 0.55 * noise(8, 120, 0.7), 0, 1)
    rgb = ramp(0.45 * h + 0.55 * noise(2, 24), (170, 148, 106), (194, 173, 130), (214, 196, 156))
    save(out, "sand", *stones(700, rgb * light(blur(h, 1.0), 0.9)[..., None], h * 0.6, 0.8, 1.1, (160, 148, 126), 0.12))

    # Old town: clay setts in running bond, worn paler and darker by patches,
    # moss and dirt in the joints.
    def tiles(rows, cols, joint, shift):
        v = yy * rows
        r = np.floor(v).astype(int)
        u = xx * cols + (r % 2) * shift
        c = np.floor(u).astype(int) % cols
        fu, fv = np.minimum(u % 1, 1 - u % 1) / cols, np.minimum(v % 1, 1 - v % 1) / rows
        edge = np.clip(np.minimum(fu, fv) * SIZE / joint, 0, 1)
        return edge, rng.random((rows, cols))[r % rows, c]

    edge, own = tiles(50, 26, 1.4, 0.5)
    wear = 0.6 * noise(2, 10) + 0.4 * noise(10, 50, 0.6)
    rgb = ramp(0.55 * own + 0.45 * wear, (118, 82, 68), (146, 104, 84), (168, 132, 108))
    rgb = rgb * edge[..., None] + np.array((86, 80, 66)) * (1 - edge[..., None])
    h = 0.45 + 0.25 * edge + 0.1 * own
    save(out, "brick", rgb * light(blur(h, 0.6), 1.2)[..., None], h)

    # Concrete slabs: joints, a few newer and a few cracked ones, stains.
    edge, own = tiles(16, 16, 1.6, 0.0)
    wear = 0.5 * noise(2, 14) + 0.5 * noise(12, 90, 0.6)
    rgb = ramp(0.35 * own + 0.65 * wear, (126, 124, 117), (147, 144, 136), (166, 163, 153))
    _, cracks, _ = cells(60)
    line = np.clip(1 - cracks * 26, 0, 1) * (own > 0.75)
    dark = (1 - 0.32 * (1 - edge)) * (1 - 0.25 * line)
    h = 0.5 + 0.2 * edge - 0.15 * line
    save(out, "slabs", rgb * dark[..., None] * light(blur(h, 0.7), 0.8)[..., None], h)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "art/ground")
