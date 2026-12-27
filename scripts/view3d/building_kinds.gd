class_name BuildingKinds
extends RefCounted
## Which model each building of a map is drawn with: by the kind of quarter it
## stands in and the ground it covers. Only looks: every building of a size is
## as strong, blocks and shelters the same (Scenery).
##
## A quarter's kind comes from map.json's "districts" where one covers it, and
## else from how much of the ground around is built on. Shops and public
## buildings are mixed in. The same model does not stand twice within a few
## houses, landmarks not twice in a town. map.json's "buildings" name the model
## of single ones.
##
## Models: tools/blender/make_buildings.py, the b11, b21 and b22 ones of
## make_scenery.py, and the unique ones of make_landmarks.py.

enum Kind { RURAL, LOW, MID, HIGH, INDUSTRY, COMMERCE, CIVIC }
## Ground covered in cells: 1 x 1, 2 x 1, 2 x 2, 3 x 2 and 3 x 3.
enum Plot { TINY, NARROW, HOUSE, LONG, BLOCK }

## Models by Kind and Plot, the kinds as MapConfig.DISTRICT_KEYS names them.
const MODELS: Array[Array] = [
	[["b11_d", "b11_c"], ["b21_b", "b21_a"], ["b11_d", "stable_a", "b11_c", "silos_a", "b11_a", "windmill_a"],
		["longfarm_b", "b21_b", "cowshed_b", "greenhouse_b"], ["b22_a", "dairy_c"]],
	[["b11_a", "b11_b", "b11_c", "b11_d"], ["b21_a", "b21_c"], ["b11_a", "villa_a", "b11_b", "bungalow_a", "b11_c"],
		["semis_b", "garage_house_b", "b21_a"], ["gardens_c", "manor_c"]],
	[["b11_b", "b11_a", "b11_c"], ["b21_c", "b21_a", "b21_e"], ["corner_a", "narrow_a", "walkup_a", "b11_b"],
		["town_row_b", "mansard_b", "b21_c"], ["b22_e", "court_c", "flats_c"]],
	[["b11_b", "b11_e", "b11_a"], ["b21_c", "b21_e"], ["tower_a", "point_a", "walkup_a"],
		["slab_b", "mansard_b", "stepped_b"], ["b22_c", "big_block_c", "twins_c", "court_c"]],
	[["b11_e"], ["b21_d"], ["tanks_a", "boiler_a", "b11_e", "cement_a", "substation_a"],
		["saw_hall_b", "depot_b", "chem_b", "b21_d"], ["steel_c", "b22_b", "refinery_c", "power_c"]],
	[["b11_e"], ["b21_e"], ["shop_a", "petrol_a", "office_a"], ["market_b", "hotel_b"], ["hall_c", "offices_c"]],
	[["b11_d"], ["b21_e"], ["chapel_a", "fire_a", "water_tower_a"], ["town_hall_b", "station_b", "b21_e"], ["school_c", "hospital_c", "b22_d"]],
]
## Models that stand only where a map names them: the Kind they count as and
## their Plot.
const UNIQUE: Dictionary[String, Vector2i] = {
	"keep_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"bastion_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"rampart_b": Vector2i(Kind.CIVIC, Plot.LONG),
	"gate_b": Vector2i(Kind.CIVIC, Plot.LONG),
	"lock_a": Vector2i(Kind.INDUSTRY, Plot.HOUSE),
	"belfry_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"council_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"gearhall_c": Vector2i(Kind.INDUSTRY, Plot.BLOCK),
	"gearpower_c": Vector2i(Kind.INDUSTRY, Plot.BLOCK),
	"terminus_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"observatory_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"terrace1_a": Vector2i(Kind.MID, Plot.HOUSE),
	"terrace2_a": Vector2i(Kind.MID, Plot.HOUSE),
	"terrace3_a": Vector2i(Kind.MID, Plot.HOUSE),
	"terrace1_b": Vector2i(Kind.MID, Plot.LONG),
	"terrace2_b": Vector2i(Kind.MID, Plot.LONG),
	"terrace3_b": Vector2i(Kind.MID, Plot.LONG),
	"corner1_a": Vector2i(Kind.MID, Plot.HOUSE),
	"corner2_a": Vector2i(Kind.MID, Plot.HOUSE),
	"fountain_a": Vector2i(Kind.CIVIC, Plot.HOUSE),
	"barracks_b": Vector2i(Kind.CIVIC, Plot.LONG),
	"magazine_a": Vector2i(Kind.CIVIC, Plot.HOUSE),
	"gun_t": Vector2i(Kind.CIVIC, Plot.TINY),
	"lockhouse_a": Vector2i(Kind.CIVIC, Plot.HOUSE),
	"crane_a": Vector2i(Kind.INDUSTRY, Plot.HOUSE),
	"tollhouse_a": Vector2i(Kind.CIVIC, Plot.HOUSE),
	"nave_b": Vector2i(Kind.CIVIC, Plot.LONG),
	"wing_b": Vector2i(Kind.CIVIC, Plot.LONG),
	"statue_t": Vector2i(Kind.CIVIC, Plot.TINY),
	"trainshed_c": Vector2i(Kind.INDUSTRY, Plot.BLOCK),
	"wagon_n": Vector2i(Kind.INDUSTRY, Plot.NARROW),
	"signalbox_a": Vector2i(Kind.INDUSTRY, Plot.HOUSE),
	"goods_b": Vector2i(Kind.INDUSTRY, Plot.LONG),
	"gantry_b": Vector2i(Kind.INDUSTRY, Plot.LONG),
	"coal_b": Vector2i(Kind.INDUSTRY, Plot.LONG),
	"cooling_c": Vector2i(Kind.INDUSTRY, Plot.BLOCK),
	"smalldome_a": Vector2i(Kind.CIVIC, Plot.HOUSE),
	"dish_a": Vector2i(Kind.CIVIC, Plot.HOUSE),
	"hydro_c": Vector2i(Kind.INDUSTRY, Plot.BLOCK),
	"sifter_a": Vector2i(Kind.INDUSTRY, Plot.HOUSE),
	"conveyor_b": Vector2i(Kind.INDUSTRY, Plot.LONG),
	"heap_a": Vector2i(Kind.INDUSTRY, Plot.HOUSE),
	"kirk_c": Vector2i(Kind.CIVIC, Plot.BLOCK),
	"mill_b": Vector2i(Kind.CIVIC, Plot.LONG),
	"viaduct_t": Vector2i(Kind.CIVIC, Plot.TINY),
	"viaductend_t": Vector2i(Kind.CIVIC, Plot.TINY),
}
## Only in towns of MID density and more.
const TOWN_ONLY: Array[String] = ["office_a", "hotel_b", "offices_c"]
## One of these is enough for a town.
const LANDMARKS: Array[String] = ["windmill_a", "water_tower_a", "fire_a", "chapel_a", "town_hall_b", "station_b", "hospital_c", "school_c",
	"b22_d", "power_c", "refinery_c", "substation_a", "hall_c", "manor_c", "petrol_a", "cement_a"]
const LANDMARK_GAP: float = 34.0
const SAME_GAP: float = 6.0
## Share of built-on ground within REACH cells either way, from which a place
## is LOW, MID and HIGH.
const REACH: int = 8
const DENSITY: Array[float] = [0.095, 0.17, 0.27]
## Shops and public buildings among a hundred, by the density of the place.
const SHOPS_PCT: Array[int] = [0, 6, 16, 18]
const CIVIC_PCT: Array[int] = [5, 7, 8, 7]

## Model name and Kind of each building, in the order of Scenery.buildings.
var models: PackedStringArray = PackedStringArray()
var kinds: PackedInt32Array = PackedInt32Array()

## Model -> middles of the buildings that have it so far.
var _placed: Dictionary[String, PackedVector2Array] = {}


func _init(map: GameMap, buildings: Array[Scenery.Building]) -> void:
	# built[(y) * (width + 1) + x]: building cells above and left of (x, y).
	var built: PackedInt32Array = PackedInt32Array()
	var w: int = map.width + 1
	built.resize(w * (map.height + 1))
	for y: int in map.height:
		var row: int = 0
		for x: int in map.width:
			row += 1 if map.terrain[y * map.width + x] == Terrain.Type.BUILDING else 0
			built[(y + 1) * w + x + 1] = built[y * w + x + 1] + row
	# The named ones first, so that no like one is chosen beside them.
	for b: Scenery.Building in buildings:
		var named: String = _named(map.config, b.rect)
		if named != "":
			_note(named, Vector2(b.rect.position) + Vector2(b.rect.size) * 0.5)
	for b: Scenery.Building in buildings:
		var fixed: String = _named(map.config, b.rect)
		if fixed != "":
			models.append(fixed)
			kinds.append(_kind_with(fixed, plot_of(b.rect.size)))
			continue
		var mid: Vector2 = Vector2(b.rect.position) + Vector2(b.rect.size) * 0.5
		var c: Vector2i = Vector2i(mid)
		var lo: Vector2i = (c - Vector2i.ONE * REACH).max(Vector2i.ZERO)
		var hi: Vector2i = (c + Vector2i.ONE * (REACH + 1)).min(Vector2i(map.width, map.height))
		var n: int = built[hi.y * w + hi.x] - built[lo.y * w + hi.x] - built[hi.y * w + lo.x] + built[lo.y * w + lo.x]
		_choose(map.config, b.rect, mid, n / float((REACH * 2 + 1) * (REACH * 2 + 1)))


static func plot_of(size: Vector2i) -> Plot:
	match size.x * size.y:
		1: return Plot.TINY
		2: return Plot.NARROW
		4: return Plot.HOUSE
		6: return Plot.LONG
	return Plot.BLOCK


static func every_model() -> Array[String]:
	var out: Array[String] = []
	for kind: Array in MODELS:
		for list: Array in kind:
			for m: String in list:
				if not out.has(m):
					out.append(m)
	out.append_array(UNIQUE.keys())
	return out


## The model map.json names for the building on `rect`, or "" (also when the
## model is not made for such a plot).
static func _named(config: MapConfig, rect: Rect2i) -> String:
	var m: String = config.building_models.get(rect.position, "")
	return m if m != "" and _kind_with(m, plot_of(rect.size)) >= 0 else ""


static func _kind_with(model: String, plot: Plot) -> int:
	if UNIQUE.has(model):
		return UNIQUE[model].x if UNIQUE[model].y == plot else -1
	for k: int in MODELS.size():
		if (MODELS[k][plot] as Array).has(model):
			return k
	return -1


static func _by_density(share: float) -> Kind:
	var k: int = Kind.RURAL
	while k < DENSITY.size() and share >= DENSITY[k]:
		k += 1
	return k as Kind


func _choose(config: MapConfig, rect: Rect2i, mid: Vector2, share: float) -> void:
	var kind: Kind = _by_density(share)
	for d: MapConfig.District in config.districts:
		if mid.distance_to(d.at) <= d.radius:
			kind = d.kind as Kind
			break
	var town: bool = kind == Kind.MID or kind == Kind.HIGH
	if kind <= Kind.HIGH:
		var roll: int = Scenery.mix(rect.position.x, rect.position.y, 21) / 8 % 100
		if roll < SHOPS_PCT[kind]:
			kind = Kind.COMMERCE
		elif roll < SHOPS_PCT[kind] + CIVIC_PCT[kind]:
			kind = Kind.CIVIC
	var list: Array = MODELS[kind][plot_of(rect.size)]
	var first: int = Scenery.mix(rect.position.x, rect.position.y, 5) / 32 % list.size()
	var best: String = ""
	var best_room: float = -1.0
	for n: int in list.size():
		var m: String = list[(first + n) % list.size()]
		if not town and kind == Kind.COMMERCE and TOWN_ONLY.has(m):
			continue
		# How far off the next one like it is, 1 = far enough.
		var room: float = minf(1.0, _nearest(m, mid) / (LANDMARK_GAP if LANDMARKS.has(m) else SAME_GAP))
		if room > best_room:
			best = m
			best_room = room
	kinds.append(kind)
	models.append(best)
	_note(best, mid)


func _note(model: String, mid: Vector2) -> void:
	if not _placed.has(model):
		_placed[model] = PackedVector2Array()
	_placed[model].append(mid)


func _nearest(model: String, at: Vector2) -> float:
	var d: float = INF
	for p: Vector2 in _placed.get(model, PackedVector2Array()):
		d = minf(d, p.distance_to(at))
	return d
