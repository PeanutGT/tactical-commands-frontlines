"""What stands round each landmark of 河谷 (maps/hegu288); read as SITES in
heyi_sites.py. Models: tools/blender/make_valley.py and make_sites.py."""
BRICK, CONCRETE = (200, 60, 50), (170, 170, 170)
# The railway viaduct over the valley of the north village: its row and its
# piers. The span over the road is gone.
VIADUCT = (95, (106, 109, 112, 117, 120, 123, 126))
GAP = (112, 117)


def viaduct() -> list:
    y, piers = VIADUCT
    return [("viaductend_t" if x in GAP else "viaduct_t", x, y, 2 if x == GAP[1] else 0) for x in piers]


SITES = {
    "power house": {
        "ground": (CONCRETE, 40.5, 114, 4.0), "clear": (33, 107, 46, 121),
        "houses": [("substation_a", 40, 117, 0), ("substation_a", 37, 117, 0), ("goods_b", 35, 109, 0), ("statue_t", 37, 114, 0)],
        "land": [("lamps_p", 38, 116, 0), ("flags_p", 41, 110, 0)],
        "stores": [("crates", 36.5, 112, 0), ("fuel", 42.6, 116.5, 0), ("car", 36, 115.5, 0)],
    },
    "dam": {
        "clear": (26, 97, 38, 109),
        "houses": [("tollhouse_a", 35, 101, 1), ("gun_t", 29, 100, 3)],
        "land": [("lamps_p", 32, 99, 0)],
        "water": [("jetty_p", 14, 100, 10)],
        "stores": [("sandbag", 29.5, 104.5, 0), ("sandbag", 34.5, 99.4, 0), ("crates", 30.5, 98.5, 0)],
    },
    "barrage": {
        "clear": (106, 190, 116, 197),
        "houses": [("lockhouse_a", 110, 192, 0), ("crane_a", 114, 191, 0)],
        "land": [("lamps_p", 112, 194, 0)],
        "water": [("jetty_p", 100, 196, 0), ("wreck_p", 88, 206, 30)],
        "stores": [("log", 109, 194.4, 0), ("crates", 113, 193.6, 0)],
    },
    "gravel works": {
        "ground": (CONCRETE, 224, 191, 4.5), "clear": (216, 182, 232, 199),
        "houses": [("conveyor_b", 219, 190, 0), ("heap_a", 226, 190, 0), ("heap_a", 221, 194, 0), ("heap_a", 226, 194, 0)],
        "land": [("lamps_p", 223, 193, 0)],
        "water": [("dredger_p", 236, 190, 20), ("jetty_p", 211, 184, 70)],
        "stores": [("car", 224.5, 196, 0), ("fuel", 219, 193.4, 0), ("crates", 229, 192, 0)],
    },
    "church": {
        "ground": (BRICK, 184.5, 209.5, 4.0), "clear": (178, 204, 191, 215),
        "houses": [("statue_t", 184, 212, 0), ("corner2_a", 188, 206, 1)],
        "land": [("garden_p", 188.5, 211.5, 0), ("lamps_p", 184.5, 213, 0)],
        "stores": [("low_wall", 181, 208, 90), ("low_wall", 181, 210, 90), ("car", 187, 210, 0)],
    },
    "mill": {
        "clear": (245, 238, 260, 251),
        "houses": [("silos_a", 246, 244, 0), ("statue_t", 252, 239, 0)],
        "land": [("garden_p", 256, 250, 0)],
        "water": [("archbridge_p", 254.5, 246.5, 90)],
        "stores": [("log", 252, 244, 0), ("crates", 250, 244.5, 0), ("hay", 247, 242.5, 0)],
    },
    "viaduct": {
        "strip": True, "clear": (105, 93, 128, 98), "houses": viaduct(), "land": [],
        "stores": [("sandbag", 113, 97.5, 0), ("sandbag", 118, 97.5, 0)],
    },
}
