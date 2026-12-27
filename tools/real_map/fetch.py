"""Fetches a strip of real country and saves it in map cells, for the
make_*.py scripts next to this one. Needs the network; the makers only need
the file this writes.

    python tools/real_map/fetch.py [sedan poznan]

Shapes: OpenStreetMap contributors, Open Database License (ODbL) 1.0, through
the Overpass API. Heights: EU-DEM 25 m (Copernicus), through Open Topo Data.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json
import math
import sys
import time
import urllib.parse
import urllib.request

HERE = Path(__file__).resolve().parent
AGENT = {"User-Agent": "rts-map-tool/1.0"}
OVERPASS = "https://overpass-api.de/api/interpreter"
HEIGHTS = "https://api.opentopodata.org/v1/eudem25m"
M_PER_DEG = 111320.0
CREDIT = ("Shapes (c) OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright); "
          "heights: EU-DEM, Copernicus Land Monitoring Service")

# name: centre of the strip, direction of the map's +x (degrees clockwise
# from north), cells and metres per cell.
STRIPS = {"sedan": {"lat": 49.7007, "lon": 4.9351, "bearing": 208.3, "w": 384, "h": 128, "cell_m": 20.0},
          "poznan": {"lat": 52.4180, "lon": 16.9390, "bearing": 90, "w": 288, "h": 288, "cell_m": 20.0},
          "magdeburg": {"lat": 52.127, "lon": 11.65, "bearing": 90, "w": 288, "h": 288, "cell_m": 20.0},
          "laon": {"lat": 49.564, "lon": 3.624, "bearing": 90, "w": 288, "h": 288, "cell_m": 20.0},
          "edertal": {"lat": 51.175, "lon": 9.092, "bearing": 90, "w": 288, "h": 288, "cell_m": 20.0},
          "sedan_wide": {"lat": 49.703, "lon": 4.93, "bearing": 208.3, "w": 288, "h": 288, "cell_m": 20.0}}
MARGIN = 6   # cells fetched beyond the edges
DEM_STEP = 6  # cells between height samples

LAYERS = {
    "road": '["highway"~"^(motorway|trunk|primary|secondary|tertiary|unclassified)$"]',
    "river": '["waterway"~"^(river|canal)$"]',
    "water": '["natural"="water"]',
    "wood": '["natural"="wood"]',
    "forest": '["landuse"="forest"]',
    "building": '["building"]',
    "hedge": '["barrier"~"^(hedge|wall)$"]',
    "trees": '["natural"="tree_row"]',
}


class Strip:
    def __init__(self, s: dict) -> None:
        self.s = s
        b = math.radians(s["bearing"])
        self.ax = (math.sin(b), math.cos(b))          # +x as (east, north)
        self.ay = (math.cos(b), -math.sin(b))         # +y: a quarter turn clockwise
        self.k = math.cos(math.radians(s["lat"])) * M_PER_DEG

    def to_cells(self, lat: float, lon: float):
        e, n = (lon - self.s["lon"]) * self.k, (lat - self.s["lat"]) * M_PER_DEG
        c = self.s["cell_m"]
        return ((e * self.ax[0] + n * self.ax[1]) / c + self.s["w"] / 2,
                (e * self.ay[0] + n * self.ay[1]) / c + self.s["h"] / 2)

    def to_latlon(self, x: float, y: float):
        c = self.s["cell_m"]
        u, v = (x - self.s["w"] / 2) * c, (y - self.s["h"] / 2) * c
        e = u * self.ax[0] + v * self.ay[0]
        n = u * self.ax[1] + v * self.ay[1]
        return self.s["lat"] + n / M_PER_DEG, self.s["lon"] + e / self.k


def shapes(strip: Strip) -> dict:
    s = strip.s
    corners = [(-MARGIN, -MARGIN), (s["w"] + MARGIN, -MARGIN), (s["w"] + MARGIN, s["h"] + MARGIN), (-MARGIN, s["h"] + MARGIN)]
    poly = " ".join("%.5f %.5f" % strip.to_latlon(x, y) for x, y in corners)
    q = "[out:json][timeout:55];(" + "".join(
        f'way{f}(poly:"{poly}");' + (f'relation{f}(poly:"{poly}");' if k in ("water", "wood", "forest", "building") else "")
        for k, f in LAYERS.items()) + ");out geom;"
    req = urllib.request.Request(OVERPASS, data=urllib.parse.urlencode({"data": q}).encode(), headers=AGENT)
    found = json.load(urllib.request.urlopen(req, timeout=60))["elements"]
    out = {k: [] for k in LAYERS}

    def line(geometry) -> list:
        return [[round(v, 2) for v in strip.to_cells(p["lat"], p["lon"])] for p in geometry]

    for x in found:
        t = x.get("tags", {})
        kind = ("road" if "highway" in t else "river" if t.get("waterway") in ("river", "canal")
                else "building" if "building" in t else "water" if t.get("natural") == "water"
                else "wood" if t.get("natural") == "wood" else "forest" if t.get("landuse") == "forest"
                else "trees" if t.get("natural") == "tree_row" else "hedge" if "barrier" in t else None)
        if kind is None:
            continue
        tag = t.get("highway") or t.get("waterway") or t.get("barrier") or ""
        parts = ([("outer", x["geometry"])] if x["type"] == "way" else
                 [(m.get("role") or "outer", m["geometry"]) for m in x.get("members", []) if m.get("geometry")])
        out[kind].append({"tag": tag, "bridge": bool(t.get("bridge")),
                          "outer": [line(g) for r, g in parts if r != "inner"],
                          "inner": [line(g) for r, g in parts if r == "inner"]})
    return out


def heights(strip: Strip) -> dict:
    s = strip.s
    xs = list(range(0, s["w"] + 1, DEM_STEP))
    ys = list(range(0, s["h"] + DEM_STEP, DEM_STEP))
    pts = [strip.to_latlon(x, y) for y in ys for x in xs]
    z = []
    for k in range(0, len(pts), 100):
        body = json.dumps({"locations": "|".join("%.5f,%.5f" % p for p in pts[k:k + 100])}).encode()
        req = urllib.request.Request(HEIGHTS, data=body, headers={**AGENT, "Content-Type": "application/json"})
        z += [round(r["elevation"], 1) for r in json.load(urllib.request.urlopen(req, timeout=20))["results"]]
        time.sleep(1.1)  # the service allows one call a second
    return {"step": DEM_STEP, "cols": len(xs), "rows": len(ys), "z": z}


def main() -> None:
    for name in sys.argv[1:] or STRIPS:
        s = STRIPS[name]
        strip = Strip(s)
        with ThreadPoolExecutor(2) as ex:
            a, b = ex.submit(shapes, strip), ex.submit(heights, strip)
            data = {"credit": CREDIT, "strip": s, "shapes": a.result(), "heights": b.result()}
        path = HERE / f"{name}.json"
        path.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
        print("wrote", path, path.stat().st_size // 1024, "KB", {k: len(v) for k, v in data["shapes"].items()},
              "heights", min(data["heights"]["z"]), "-", max(data["heights"]["z"]))


if __name__ == "__main__":
    main()
