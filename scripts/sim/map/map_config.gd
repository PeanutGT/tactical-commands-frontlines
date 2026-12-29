class_name MapConfig
extends RefCounted
## Contents of a map's map.json (design doc section 4.3).
## Version 1 has no "version" key; version 2 adds an optional works.png
## (files.works, default "works.png"; a missing file means no works) and makes
## "size" optional: the terrain PNG decides the size.
## Version 3 (docs/core_redesign.md section 13) names the tile size "tileM"
## (metres per terrain-PNG pixel, was "metersPerCell"), adds the 5 m tactical
## grid ("tacticalM") and the 20-40 m coarse grid ("coarseM"), a playable-area
## mask PNG (files.mask, default "mask.png") and a cover-object layer
## (files.cover, default "cover.json"); a missing mask means the whole map is
## in play, a missing cover file means no cover objects.
## Optional "points" (task 9, docs/hegu_rework.md): one entry per point of
## interest, {"x", "y" (cells, the point's centre), "value", "name",
## "home": "player" | "enemy" | "none"}; the value is the location value of
## the point's cells for control-zone scoring, spread over
## "pointValueRadiusM" metres round its centre (0 = the point's own cells).
## Optional "districts" (any version): what a part of the map is built up with,
## {"x", "y", "r" (cells), "kind": one of DISTRICT_KEYS}. Only for looks
## (BuildingKinds); the first one that covers a building counts.
## Optional "buildings": {"x", "y", "model"}, the model of the building whose top
## left cell that is. Only for looks too; the cells are in the terrain file.
## "turn" (optional) is where its front looks: 0 south, 1 east, 2 north, 3 west;
## without it the house turns to its road.
## Optional "props": {"x", "y" (cells), "model", "rot" (degrees clockwise),
## "length" (cells, may be left out), "land": true}: scenery in the water, or on
## land, that blocks nothing (a blown bridge, a flower bed).
## Optional "roads": {"kind": one of WAY_KEYS, "line": [[x, y], ...] (cells)}:
## how the roads are drawn, over the road cells of the terrain file. Without it
## their lines and kinds are worked out from those cells (RoadLines).

const LATEST_VERSION: int = 3
## Tactical grid used by maps that do not say (metres).
const DEFAULT_TACTICAL_M: float = 5.0
## Coarse grid limits (metres); the default is two tiles, kept in range.
const COARSE_MIN_M: float = 20.0
const COARSE_MAX_M: float = 60.0
## PointSpec.home when the point belongs to neither side's half.
const NO_HOME: int = -1
const HOME_KEYS: Dictionary[String, int] = {"player": 0, "enemy": 1, "none": NO_HOME}


## Kinds of districts, in the order of BuildingKinds.Kind.
## Kinds of road, and how map.json names them.
enum WayKind { MAIN, STREET, TRACK }
const WAY_KEYS: Array[String] = ["main", "street", "track"]
const DISTRICT_KEYS: Array[String] = ["rural", "low", "mid", "high", "industry", "commerce", "civic"]


class District:
	var at: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	## Index in DISTRICT_KEYS.
	var kind: int = 0


class Prop:
	var at: Vector2 = Vector2.ZERO
	var model: String = ""
	var rot_deg: float = 0.0
	## Cells from end to end, 0 = as large as it was drawn.
	var length: float = 0.0
	## Lies on the ground instead of the water.
	var on_land: bool = false


## A road as it is drawn, in cells. The simulation goes by terrain cells.
class Way:
	## Index in WAY_KEYS.
	var kind: int = 0
	var line: PackedVector2Array = PackedVector2Array()


## What map.json says about one point of interest.
class PointSpec:
	## Centre in terrain cells (the same numbers as CellGroup.center).
	var at: Vector2 = Vector2.ZERO
	var value: float = 0.0
	var name: String = ""
	## GameMap.Side whose half the point lies in, or NO_HOME.
	var home: int = NO_HOME

var version: int = 1
var id: String = ""
var name: String = ""
var terrain_file: String = "terrain.png"
## Empty when the map has no height PNG (everything is height 0).
var height_file: String = ""
## Works PNG (version 2); empty for version 1 maps.
var works_file: String = ""
## Size from map.json; ZERO when it does not say (the terrain PNG decides).
var size: Vector2i = Vector2i.ZERO
var meters_per_cell: float = 20.0
## Metres per terrain-PNG pixel: the same number as meters_per_cell (the
## name version 3 uses).
var tile_m: float:
	get:
		return meters_per_cell
	set(v):
		meters_per_cell = v
## Fine grid for cover objects and the playable mask (metres).
var tactical_m: float = DEFAULT_TACTICAL_M
## Grid supply, influence and control share (metres).
var coarse_m: float = 40.0
## map.json "sizeScale": the ground and what stands on it are this many times
## larger than drawn, units are not. Tiles and what depends on them grow here,
## cover objects when the map is loaded (CoverObject.grow), heights where they
## are read. Everything in map.json, cover.json and tools/ stays as drawn.
var size_scale: float = 1.0
## Playable-area mask PNG (version 3); empty = the whole map is in play.
var mask_file: String = ""
## Cover objects JSON (version 3); empty = none.
var cover_file: String = ""
## What the ground of towns is paved with, PNG (version 3); empty = nothing.
var paving_file: String = ""
## How high the 3D view shows each cell, PNG (version 3); empty = its level.
var relief_file: String = ""
var weight_cap: int = 0
var deck_size: int = 0
var hand_size: int = 0
var start_supply: int = 0
var supply_cap: int = 0
var time_limit_sec: int = 0
## Points each side holds from the start: the ones nearest its spawn zone.
var start_points: int = 0
## "ramps": any height step is a cliff unless one of the two cells is a ramp
## (marked by the half-way greys of the height PNG). Missing: only a step of
## two levels or more is a cliff (河城).
var explicit_ramps: bool = false
## Point values (version 3, optional).
var points: Array[PointSpec] = []
var point_value_radius_m: float = 0.0
var districts: Array[District] = []
## Top left cell of a building -> the model map.json wants there.
var building_models: Dictionary[Vector2i, String] = {}
## Top left cell -> quarter turn, for the ones that say.
var building_turns: Dictionary[Vector2i, float] = {}
## Ground of buildings that stand wall to wall, where the cells alone do not
## say which belong together.
var lots: Array[Rect2i] = []
var props: Array[Prop] = []
## The map's roads, each of a kind. Empty: worked out from the road cells.
var ways: Array[Way] = []
## Problems found while reading "points", "districts", "buildings", "props" and "roads" (reported by errors()).
var _point_errors: PackedStringArray = PackedStringArray()


static func from_dict(d: Dictionary) -> MapConfig:
	var c: MapConfig = MapConfig.new()
	var files: Dictionary = d.get("files", {})
	var sz: Dictionary = d.get("size", {})
	c.version = int(d.get("version", 1))
	c.id = str(d.get("id", ""))
	c.name = str(d.get("name", c.id))
	c.terrain_file = str(files.get("terrain", "terrain.png"))
	var h: Variant = files.get("height")
	c.height_file = "" if h == null else str(h)
	if c.version >= 2:
		c.works_file = str(files.get("works", "works.png"))
	c.size = Vector2i(int(sz.get("w", 0)), int(sz.get("h", 0)))
	c.meters_per_cell = float(d.get("tileM", d.get("metersPerCell", 20.0))) if c.version >= 3 else float(d.get("metersPerCell", 20.0))
	c.size_scale = float(d.get("sizeScale", 1.0))
	c.tactical_m = float(d.get("tacticalM", DEFAULT_TACTICAL_M)) if c.version >= 3 else DEFAULT_TACTICAL_M
	c.coarse_m = float(d.get("coarseM", default_coarse_m(c.meters_per_cell))) if c.version >= 3 else default_coarse_m(c.meters_per_cell)
	# A bad scale is left for errors() to report.
	if c.size_scale > 0.0:
		c.meters_per_cell *= c.size_scale
		c.coarse_m = c.coarse_m * c.size_scale if c.version >= 3 and d.has("coarseM") else default_coarse_m(c.meters_per_cell)
	if c.version >= 3:
		c.mask_file = str(files.get("mask", "mask.png"))
		c.cover_file = str(files.get("cover", "cover.json"))
		c.paving_file = str(files.get("paving", ""))
		c.relief_file = str(files.get("relief", ""))
	c.weight_cap = int(d.get("weightCap", 0))
	c.deck_size = int(d.get("deckSize", 0))
	c.hand_size = int(d.get("handSize", 0))
	c.start_supply = int(d.get("startSupply", 0))
	c.supply_cap = int(d.get("supplyCap", 0))
	c.time_limit_sec = int(d.get("timeLimitSec", 0))
	c.start_points = int(d.get("startPoints", 0))
	c.explicit_ramps = str(d.get("cliffs", "")) == "ramps"
	if c.version >= 3:
		c.point_value_radius_m = float(d.get("pointValueRadiusM", 0.0)) * c.size_scale
		c._read_points(d.get("points", []))
	c._read_districts(d.get("districts", []))
	c._read_buildings(d.get("buildings", []))
	c._read_lots(d.get("lots", []))
	c._read_props(d.get("props", []))
	c._read_ways(d.get("roads", []))
	return c


func _read_districts(items: Variant) -> void:
	if not items is Array:
		_point_errors.append("districts must be a list")
		return
	for k: int in (items as Array).size():
		var e: Variant = (items as Array)[k]
		if not e is Dictionary or not (e as Dictionary).has_all(["x", "y", "r", "kind"]):
			_point_errors.append("district %d needs x, y, r (cells) and kind" % k)
			continue
		var d: Dictionary = e
		var o: District = District.new()
		o.at = Vector2(float(d["x"]), float(d["y"]))
		o.radius = float(d["r"])
		o.kind = DISTRICT_KEYS.find(str(d["kind"]))
		if o.kind < 0:
			_point_errors.append("district %d kind \"%s\" is not one of %s" % [k, d["kind"], ", ".join(DISTRICT_KEYS)])
			continue
		districts.append(o)


func _read_buildings(items: Variant) -> void:
	if not items is Array:
		_point_errors.append("buildings must be a list")
		return
	for k: int in (items as Array).size():
		var e: Variant = (items as Array)[k]
		if not e is Dictionary or not (e as Dictionary).has_all(["x", "y", "model"]):
			_point_errors.append("building %d needs x, y (cells) and model" % k)
			continue
		var d: Dictionary = e
		var at: Vector2i = Vector2i(int(d["x"]), int(d["y"]))
		building_models[at] = str(d["model"])
		if d.has("turn"):
			building_turns[at] = fposmod(float(d["turn"]), 4.0)


## Each lot is [x, y, w, h, quarter turns, model]; the last two may be left out.
func _read_lots(items: Variant) -> void:
	if not items is Array:
		_point_errors.append("lots must be a list")
		return
	for k: int in (items as Array).size():
		var e: Variant = (items as Array)[k]
		if not e is Array or (e as Array).size() < 4 or int(e[2]) < 1 or int(e[3]) < 1:
			_point_errors.append("lot %d needs x, y, w and h (cells)" % k)
			continue
		var r: Rect2i = Rect2i(int(e[0]), int(e[1]), int(e[2]), int(e[3]))
		lots.append(r)
		if (e as Array).size() > 4:
			building_turns[r.position] = fposmod(float(e[4]), 4.0)
		if (e as Array).size() > 5:
			building_models[r.position] = str(e[5])


func _read_props(items: Variant) -> void:
	if not items is Array:
		_point_errors.append("props must be a list")
		return
	for k: int in (items as Array).size():
		var e: Variant = (items as Array)[k]
		if not e is Dictionary or not (e as Dictionary).has_all(["x", "y", "model"]) or float((e as Dictionary).get("length", 1.0)) <= 0.0:
			_point_errors.append("prop %d needs x, y (cells) and model, and a length above 0 if any" % k)
			continue
		var d: Dictionary = e
		var o: Prop = Prop.new()
		o.at = Vector2(float(d["x"]), float(d["y"]))
		o.model = str(d["model"])
		o.rot_deg = float(d.get("rot", 0.0))
		o.length = float(d.get("length", 0.0))
		o.on_land = bool(d.get("land", false))
		props.append(o)


func _read_ways(items: Variant) -> void:
	if not items is Array:
		_point_errors.append("roads must be a list")
		return
	for k: int in (items as Array).size():
		var e: Variant = (items as Array)[k]
		if not e is Dictionary or not (e as Dictionary).get("line") is Array or ((e as Dictionary)["line"] as Array).size() < 2:
			_point_errors.append("road %d needs a kind and a line of two points or more" % k)
			continue
		var d: Dictionary = e
		var o: Way = Way.new()
		o.kind = WAY_KEYS.find(str(d.get("kind", "")))
		if o.kind < 0:
			_point_errors.append("road %d kind \"%s\" is not one of %s" % [k, d.get("kind", ""), ", ".join(WAY_KEYS)])
			continue
		for p: Array in d["line"]:
			o.line.append(Vector2(float(p[0]), float(p[1])))
		ways.append(o)


func _read_points(items: Variant) -> void:
	if not items is Array:
		_point_errors.append("points must be a list")
		return
	for k: int in (items as Array).size():
		var e: Variant = (items as Array)[k]
		if not e is Dictionary or not ((e as Dictionary).has("x") and (e as Dictionary).has("y")):
			_point_errors.append("point %d needs x and y (cells)" % k)
			continue
		var d: Dictionary = e
		var p: PointSpec = PointSpec.new()
		p.at = Vector2(float(d["x"]), float(d["y"]))
		p.value = float(d.get("value", 0.0))
		p.name = str(d.get("name", ""))
		var home: String = str(d.get("home", "none"))
		if p.value <= 0.0:
			_point_errors.append("point %d value must be above 0" % k)
			continue
		if not HOME_KEYS.has(home):
			_point_errors.append("point %d home \"%s\" is not player, enemy or none" % [k, home])
			continue
		p.home = HOME_KEYS[home]
		points.append(p)


## Two tiles, kept inside the coarse range (40 m on a 20 m map, 60 m on one
## grown to 30 m).
static func default_coarse_m(p_tile_m: float) -> float:
	return clampf(p_tile_m * 2.0, COARSE_MIN_M, COARSE_MAX_M)


## Problems that stop the map from loading; empty when it is fine.
func errors() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if version < 1 or version > LATEST_VERSION:
		out.append("map version %d is not supported (1..%d)" % [version, LATEST_VERSION])
	if size_scale <= 0.0:
		out.append("sizeScale must be above 0")
	if meters_per_cell <= 0.0:
		out.append("tile size must be above 0 m")
		return out
	if tactical_m <= 0.0 or not _divides(tactical_m, meters_per_cell):
		out.append("tactical grid %.1f m must divide the tile size %.1f m" % [tactical_m, meters_per_cell])
	if coarse_m < COARSE_MIN_M or coarse_m > COARSE_MAX_M or not _divides(meters_per_cell, coarse_m):
		out.append("coarse grid %.1f m must be %d-%d m and a whole number of tiles (%.1f m)" % [coarse_m, COARSE_MIN_M, COARSE_MAX_M, meters_per_cell])
	out.append_array(_point_errors)
	if point_value_radius_m < 0.0:
		out.append("pointValueRadiusM must not be below 0")
	return out


static func _divides(part: float, whole: float) -> bool:
	var n: float = whole / part
	return n >= 1.0 and is_equal_approx(n, roundf(n))
