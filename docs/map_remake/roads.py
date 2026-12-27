"""Works out the road network of one sketch: the real through roads with twin
lanes merged and dead ends cut, plus the links below, each routed over the
ground (round houses, water and steep slopes). Writes roads_<map>.json in the
form of tools/real_map/heyi_roads.json.

    python roads.py hecheng|gaotai|hegu|hewan
"""
import heapq, json, math, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from base import rings
from plan import M, N

S = 3  # pixels per cell
L = N * S
T, A = "track", "street"
LINKS = {
 "hecheng": [("main", [(22, 172), (33, 165)]),
  ("street!", [(143, 146), (148, 130), (152, 112), (160, 96), (166, 88)]), (T, [(143, 146), (138, 166), (128, 182)]),
  ("track!", [(84, 180), (99, 180), (112, 184), (128, 182), (143, 182), (154, 182), (172, 182)]),
  (T, [(80, 204), (97, 202), (112, 198), (128, 182)]),
  ("track!", [(157, 62), (167, 62), (177, 60), (187, 70), (196, 84), (210, 86)]),
  ("street!", [(43, 140), (56, 142), (74, 140), (86, 139), (106, 141)]), ("street!", [(37, 156), (54, 160), (68, 160), (78, 158), (97, 160)]), ("street!", [(68, 182), (80, 178), (89, 178)]),
  ("street!", [(62, 98), (74, 100), (90, 104), (112, 111), (128, 114)]),
  ("street!", [(266, 138), (262, 118)]), ("street!", [(266, 138), (240, 141), (216, 142), (204, 140)]),
  ("street!", [(196, 206), (206, 196), (228, 176), (240, 156), (246, 141)]), ("track!", [(243, 122), (248, 98), (252, 80), (244, 60)])],
 "gaotai": [("main", [(34, 240), (50, 229)]), (A, [(278, 64), (269, 64)]),
  (T, [(96, 160), (104, 188), (110, 204), (118, 222)]), ("track!", [(66, 180), (80, 174), (93, 160)]),
  ("track!", [(104, 188), (118, 184), (132, 178), (156, 168)]), (A, [(188, 132), (214, 130), (226, 118)]), ("street!", [(188, 134), (214, 130)]), ("street!", [(224, 60), (234, 52), (254, 54)]), ("street!", [(226, 86), (246, 82), (269, 80)]),
  (A, [(162, 58), (182, 62), (200, 66)]), (A, [(150, 60), (152, 80), (186, 82)]), (T, [(86, 112), (104, 92), (130, 86), (152, 78)]),
  (T, [(118, 238), (136, 242), (152, 250), (172, 246)]), (T, [(194, 172), (190, 200), (184, 228), (170, 241)]), (T, [(66, 180), (36, 188)])],
 "hegu": [(A, [(168, 44), (170, 34)]), ("street!", [(168, 44), (152, 84), (146, 110)]), ("track!", [(168, 44), (238, 104), (272, 128)]),
  ("street!", [(118, 74), (97, 72), (62, 82), (36, 92)]), (A, [(36, 92), (32, 102), (18, 126), (14, 146), (9, 160)]),
  (T, [(18, 126), (36, 138), (46, 136), (54, 134)]), ("track!", [(152, 112), (158, 140), (160, 172)]), (T, [(206, 146), (238, 104)]), ("street!", [(189, 148), (206, 146), (218, 164)]),
  ("main", [(232, 274), (247, 264)]), ("track!", [(222, 266), (176, 240), (190, 206)]), (A, [(237, 167), (238, 176), (236, 200), (246, 226)]),
  (T, [(158, 175), (160, 182), (158, 204)]), ("track!", [(222, 162), (222, 167), (226, 174), (228, 184)]), (T, [(262, 176), (256, 192), (252, 224)])],
 "hewan": [(A, [(36, 54), (52, 60)]), (A, [(52, 60), (70, 62), (106, 78)]), ("track!", [(70, 62), (84, 34)]), (A, [(70, 62), (80, 100), (84, 128), (106, 150)]), (A, [(80, 100), (114, 106)]),
  (A, [(126, 104), (138, 104), (140, 92), (138, 78)]), (T, [(114, 118), (121, 116), (130, 110), (138, 104)]), (T, [(138, 104), (150, 106), (150, 115), (152, 125)]),
  (A, [(130, 58), (160, 66), (172, 86), (168, 104)]), (T, [(172, 90), (181, 92), (192, 94)]), (T, [(107, 172), (118, 172), (136, 178), (155, 178)]),
  ("street!", [(268, 142), (228, 152)]), ("track!", [(214, 66), (228, 86), (240, 106), (268, 142)]), (A, [(268, 142), (258, 186), (244, 209)]), ("street!", [(188, 140), (204, 142), (226, 148)]),
  (A, [(156, 186), (176, 190), (200, 182), (216, 186)])]}
LINKS["hegu"][3:3] = []


def fill(d, layer):
    im = Image.new("L", (L, L), 0); dr = ImageDraw.Draw(im)
    for q in d["shapes"][layer]:
        for r in rings(q["outer"]): dr.polygon([(x * S, y * S) for x, y in r], fill=1)
        for r in rings(q["inner"]): dr.polygon([(x * S, y * S) for x, y in r], fill=0)
    return im


def thin(m):
    m = m.copy()
    def ring(): 
        p = np.pad(m, 1)
        return [p[:-2, 1:-1], p[:-2, 2:], p[1:-1, 2:], p[2:, 2:], p[2:, 1:-1], p[2:, :-2], p[1:-1, :-2], p[:-2, :-2]]
    while True:
        n0 = m.sum()
        for k in (0, 1):
            r = ring(); b = sum(x.astype(int) for x in r); a = sum((~r[i] & r[(i + 1) % 8]).astype(int) for i in range(8))
            c = (~(r[0] & r[2] & r[4]) & ~(r[2] & r[4] & r[6])) if k == 0 else (~(r[0] & r[2] & r[6]) & ~(r[0] & r[4] & r[6]))
            m &= ~(m & (b >= 2) & (b <= 6) & (a == 1) & c)
        if m.sum() == n0: return m


NB = [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)]


def grid(cost):
    """Walking graph over the pixels."""
    ids = np.arange(L * L).reshape(L, L); R, C, V = [], [], []
    for dy, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
        a = np.s_[:L - dy, max(0, -dx):L - max(0, dx)]; b = np.s_[dy:, max(0, dx):L + min(0, dx)]
        w = (cost[a] + cost[b]) / 2 * math.hypot(dx, dy)
        ok = np.isfinite(w); R += [ids[a][ok], ids[b][ok]]; C += [ids[b][ok], ids[a][ok]]; V += [w[ok], w[ok]]
    return csr_matrix((np.concatenate(V), (np.concatenate(R), np.concatenate(C))), shape=(L * L, L * L))


def px(p): return min(L - 1, int(p[0] * S)), min(L - 1, int(p[1] * S))


def trace(sk):
    """Edges between junctions and ends of a skeleton: (node, node, pixels)."""
    pts = set(zip(*np.nonzero(sk)[::-1]))
    nb = {p: [(p[0] + dx, p[1] + dy) for dy, dx in NB if (p[0] + dx, p[1] + dy) in pts] for p in pts}
    # A diagonal step beside a straight one is no way of its own.
    for p in pts:
        nb[p] = [q for q in nb[p] if q[0] == p[0] or q[1] == p[1] or not ((p[0], q[1]) in pts or (q[0], p[1]) in pts)]
    knots = {p for p in pts if len(nb[p]) != 2}
    node, mid = {}, []
    for p in knots:
        if p in node: continue
        k = len(mid); st = [p]; node[p] = k; g = [p]
        while st:
            a = st.pop()
            for q in nb[a]:
                if q in knots and q not in node and len(nb[q]) > 2 and len(nb[p]) > 2: node[q] = k; st.append(q); g.append(q)
        mid.append(tuple(np.mean(g, 0)))
    edges, seen = [], set()
    for p in knots:
        for q in nb[p]:
            if (p, q) in seen: continue
            run = [p, q]
            while run[-1] not in knots:
                nx = [r for r in nb[run[-1]] if r != run[-2]]
                if not nx: break
                run.append(nx[0])
            seen.add((p, q)); seen.add((run[-1], run[-2]))
            a, b = node[p], node.get(run[-1])
            if b is None or (a == b and len(run) < 5): continue
            edges.append((a, b, run))
    return mid, edges


def smooth(line, sig):
    p = np.array(line, float)
    if len(p) < 4: return p
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; n = max(4, int(s[-1] / 2) + 1)
    u = np.linspace(0, s[-1], n); q = np.stack([np.interp(u, s, p[:, i]) for i in (0, 1)], 1)
    sig = min(sig, n / 5); r = int(4 * sig) + 1
    r = min(r, n - 1)
    # Mirrored through its ends, so that they stay where they are.
    e = np.r_[2 * q[0] - q[r:0:-1], q, 2 * q[-1] - q[-2:-r - 2:-1]]
    return nd.gaussian_filter1d(e, sig, axis=0)[r:r + n]


def build(k):
    m = M[k]; d = json.load(open(f"../../tools/real_map/{m['src']}.json", encoding="utf8"))
    zi = Image.new("L", (L, L), 0); ImageDraw.Draw(zi).polygon([(x * S, y * S) for x, y in m["zone"]], fill=1); zone = np.asarray(zi) > 0
    wi = fill(d, "water"); dr = ImageDraw.Draw(wi)
    for q in d["shapes"]["river"]:
        for l in q["outer"]: dr.line([(x * S, y * S) for x, y in l], fill=1, width=5)
    water = np.asarray(wi) > 0
    house = np.asarray(fill(d, "building")) > 0; wood = (np.asarray(fill(d, "wood")) + np.asarray(fill(d, "forest"))) > 0
    g = d["heights"]; z = np.array(g["z"], float).reshape(g["rows"], g["cols"])
    yy, xx = (np.mgrid[:L, :L] + .5) / S / g["step"]; z = nd.gaussian_filter(nd.map_coordinates(z, [yy, xx], order=3, mode="nearest"), 3)
    gy, gx = np.gradient(z, 20 / S); slope = np.hypot(gx, gy)
    cls = {c: Image.new("L", (L, L), 0) for c in ("main", A, T, "real")}
    for q in d["shapes"]["road"]:
        kd = {"motorway": "main", "trunk": "main", "primary": "main", "secondary": "main", "tertiary": A}.get(q["tag"], "real")
        for l in q["outer"]: ImageDraw.Draw(cls[kd]).line([(x * S, y * S) for x, y in l], fill=1, width=3)
    arr = {c: np.asarray(v).astype(bool) for c, v in cls.items()}
    yy, xx = np.mgrid[:L, :L]
    cost = 1 + 9 * np.maximum(0, slope - .04) + .3 * wood + 7 * house
    cost[arr["real"]] = np.minimum(cost[arr["real"]], .55)
    wet = nd.binary_dilation(water, iterations=2); cost[wet] = 60
    for x, y in m["fords"] + m["bridges"] + m.get("small", []):
        near = np.hypot(xx - x * S, yy - y * S) < 9 * S; cost[near & wet] = 3
    cost[~nd.binary_dilation(zone, iterations=6)] = 40
    links = list(LINKS[k])
    def net(): return arr["main"] | arr[A] | arr[T]
    firm = [tuple(h) for h in m["hq"]] + [tuple(p[0]) for p in m["pts"]]
    def snap(p):
        """An end that is no point of its own goes to the nearest road."""
        if tuple(p) in firm: return p
        on = net(); gap, (iy, ix) = nd.distance_transform_edt(~on, return_indices=True); a, b = px(p)
        return ((ix[b, a] + .5) / S, (iy[b, a] + .5) / S) if gap[b, a] < 12 * S else p
    def lay(kd, way):
        # "!": a road of its own, not a detour over those there are.
        own = kd.endswith("!"); kd = kd.rstrip("!"); way = [snap(p) if i in (0, len(way) - 1) else p for i, p in enumerate(way)]
        c = cost.copy(); on = nd.binary_dilation(net(), iterations=1); c[on] = 1.6 if own else np.minimum(c[on], .6)
        G = grid(c)
        for a, b in zip(way, way[1:]):
            (ax, ay), (bx, by) = px(a), px(b)
            _, pre = dijkstra(G, indices=ay * L + ax, return_predecessors=True)
            p = [by * L + bx]
            while p[-1] != ay * L + ax: p.append(pre[p[-1]])
            line = [(i % L, i // L) for i in p]
            new = Image.new("L", (L, L), 0); ImageDraw.Draw(new).line([tuple(v) for v in smooth(line, 4)], fill=1, width=3)
            arr[kd] = arr[kd] | (np.asarray(new) > 0)
    for kd, way in links: lay(kd, way)
    far = nd.distance_transform_edt(~net())
    for (x, y), name, _ in m["pts"]:
        a, b = px((x, y))
        if far[b, a] > 2.5 * S:
            iy, ix = nd.distance_transform_edt(~net(), return_distances=False, return_indices=True)
            lay(A, [(x, y), ((ix[b, a] + .5) / S, (iy[b, a] + .5) / S)]); print("  joined", name)
    mask = net() & nd.binary_dilation(zone, iterations=9)
    R = {"hecheng": 8, "gaotai": 4}.get(k, 5); ball = np.hypot(*np.mgrid[-R:R + 1, -R:R + 1]) <= R + .3
    mask = nd.binary_closing(np.pad(mask, 9), ball)[9:-9, 9:-9]
    holes, n = nd.label(~mask); size = np.bincount(holes.ravel()); small = size < 16 * S * S; small[0] = False; mask |= small[holes]
    keep = [px(p) for p in m["hq"]] + [px(p[0]) for p in m["pts"]]
    sk = thin(mask); inner = nd.binary_erosion(zone, iterations=3 * S, border_value=0)
    for _ in range(6):
        mid, edges = trace(sk); deg = np.bincount([e for a, b, _ in edges for e in (a, b)], minlength=len(mid)); cut = 0
        for a, b, run in edges:
            for e, end in ((a, run[0]), (b, run[-1])):
                if deg[e] == 1 and inner[end[1], end[0]] and len(run) < 34 * S and min(math.dist(end, q) for q in keep) > 7 * S:
                    for p in run[(0 if e == a else 1):(-1 if e == a else None)]: sk[p[1], p[0]] = False
                    cut += 1; break
        sk = thin(sk)
        if not cut: break
    mid, edges = trace(sk)
    fat = {c: nd.binary_dilation(arr[c], iterations=9) for c in ("main", A, T)}
    out = []
    for a, b, run in edges:
        ys, xs = [p[1] for p in run], [p[0] for p in run]
        kd = "main" if fat["main"][ys, xs].mean() > .6 else A if (fat["main"] | fat[A])[ys, xs].mean() > .55 else T
        line = smooth([mid[a]] + run[1:-1] + [mid[b]], 3.0) + .5
        out.append({"kind": kd, "line": [[round(float(x) / S, 2), round(float(y) / S, 2)] for x, y in line]})
    # Checks: all joined up, and where the roads cross water.
    im = Image.new("L", (L, L), 0)
    for r in out: ImageDraw.Draw(im).line([(x * S, y * S) for x, y in r["line"]], fill=1, width=2)
    on = np.asarray(im) > 0; lab, n = nd.label(on & nd.binary_dilation(zone, iterations=3), np.ones((3, 3))); iy, ix = nd.distance_transform_edt(~on, return_distances=False, return_indices=True)
    where = {}
    c = np.where(on, 1.0, np.inf); G = grid(c); dist = []
    for h in m["hq"]:
        x, y = px(h); dist.append(dijkstra(G, indices=iy[y, x] * L + ix[y, x]).reshape(L, L) / S)
    for p, name in [(h, "HQ") for h in m["hq"]] + [(q[0], q[1]) for q in m["pts"]]:
        x, y = px(p); q = (iy[y, x], ix[y, x]); off = math.dist((x, y), q[::-1]) / S
        bad = off > 3.5 or not np.isfinite(dist[0][q]); print("!!" if bad else "  ", f"{name} off {off:.1f} part {lab[q]} way {dist[0][q]:.0f}/{dist[1][q]:.0f}")
    over = nd.label(nd.binary_dilation(on & water & zone, iterations=2), np.ones((3, 3))); cross = []
    for i in range(1, over[1] + 1):
        w = (over[0] == i) & on & water
        if w.sum() < 5: continue
        y, x = np.nonzero(w); p = (float(x.mean()) / S, float(y.mean()) / S)
        if any(math.dist(p, q[:2]) < 7 for q in cross): continue
        cross.append([round(p[0], 1), round(p[1], 1), "ford" if any(math.dist(p, f) < 7 for f in m["fords"]) else "bridge"])
    print(k, len(out), "roads", "parts", n, "crossings", cross)
    json.dump({"roads": out, "crossings": cross}, open(f"roads_{k}.json", "w"), separators=(",", ":"))


if __name__ == "__main__":
    build(sys.argv[1])
