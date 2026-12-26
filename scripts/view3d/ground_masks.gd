class_name GroundMasks
extends RefCounted
## What lies where on the ground, for the 3D view only: per-cell amounts that
## the ground and water shaders and HeightField read through the same smooth
## curve (a quadratic B-spline over 3 × 3 cells), so roads, woods and river
## banks run in curves instead of along cell borders, and the painted
## waterline sits where the ground dips under the water.
##
## None of it changes during a match: a broken bridge has always had water under
## it, a house that came down still stands in its yard, felled woods keep their
## floor. The simulation never reads this;
## a cell is passable or not as GameMap says.

## Bed of a river below its banks, and of a ford, in cells.
const BED: float = 0.5
const FORD_BED: float = 0.2
## Height of the water below the banks.
const WATER_DROP: float = 0.1
## The bank falls from the first amount of water to the second.
const BANK: Vector2 = Vector2(0.3, 0.9)
## Fields lie this many cells clear of anything else.
const FARM_CLEAR: int = 2
## How worn the ground is under an HQ's facilities and on its paths (0..1).
const WORN: float = 0.8
const PATH: float = 0.75
const FAR_OUT: float = 4.0
## Side of a square of fields that share one heading, in cells, and the
## headings (degrees): as tools/dress_hegu.py laid the hedges.
const FIELD_PATCH: int = 32
const FIELD_TURNS: Array[int] = [0, 12, -10, 20, -18, 6]

var width: int = 0
var height: int = 0
## 0..1 per cell, a little blurred: water (rivers, fords and what lies under
## bridges) and the share of it that is ford.
var water: PackedFloat32Array = PackedFloat32Array()
var ford: PackedFloat32Array = PackedFloat32Array()
## 1 where water may show in the cell (water within its 3 × 3 cells).
var wet: PackedByteArray = PackedByteArray()

var _map: GameMap


func _init(map: GameMap) -> void:
	_map = map
	width = map.width
	height = map.height
	var under: PackedByteArray = PackedByteArray()
	var shallow: PackedByteArray = PackedByteArray()
	under.resize(width * height)
	shallow.resize(width * height)
	for i: int in under.size():
		match map.terrain[i]:
			Terrain.Type.WATER, Terrain.Type.BRIDGE:
				under[i] = 1
			Terrain.Type.FORD:
				under[i] = 1
				shallow[i] = 1
	# Points on a bridge are deck too; the bridge knows its cells.
	for b: CellGroup in map.bridges:
		for c: Vector2i in b.cells:
			under[map.index_of(c)] = 1
	water = _spread(under)
	ford = _spread(shallow)
	# Narrow islands stay dry and narrow streams wet, whatever the blur says.
	for i: int in water.size():
		if under[i] == 1:
			water[i] = maxf(water[i], 0.72)
		elif water[i] > 0.0:
			water[i] = 0.0 if water[i] > 0.5 else minf(water[i], 0.2)
	wet.resize(width * height)
	for i: int in water.size():
		if water[i] > 0.0:
			for c: Vector2i in _around(i):
				wet[c.y * width + c.x] = 1


## `on` (0 / 1 per cell) blurred by [1 4 1] / 6 each way.
func _spread(on: PackedByteArray) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(on.size())
	const W: Array[float] = [1.0 / 6.0, 4.0 / 6.0, 1.0 / 6.0]
	for i: int in on.size():
		if on[i] == 0:
			continue
		var x: int = i % width
		var y: int = i / width
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var nx: int = x + dx
				var ny: int = y + dy
				if nx >= 0 and ny >= 0 and nx < width and ny < height:
					out[ny * width + nx] += W[dx + 1] * W[dy + 1]
	# The river runs on past the map's edge: make up for what is missing there.
	for i: int in out.size():
		if out[i] > 0.0:
			var x: int = i % width
			var y: int = i / width
			var share: float = (5.0 / 6.0 if x == 0 or x == width - 1 else 1.0) * (5.0 / 6.0 if y == 0 or y == height - 1 else 1.0)
			out[i] = minf(out[i] / share, 1.0)
	return out


func _around(i: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(maxi(0, i / width - 1), mini(height, i / width + 2)):
		for x: int in range(maxi(0, i % width - 1), mini(width, i % width + 2)):
			out.append(Vector2i(x, y))
	return out


## How deep the ground dips for `w` water of which `f` is ford (0..1 each).
## surface.gdshaderinc has the same sum.
static func dip(w: float, f: float) -> float:
	return lerpf(BED, FORD_BED, clampf(f / maxf(w, 0.01), 0.0, 1.0)) * smoothstep(BANK.x, BANK.y, w)


## Picture of water and woods for the shader: R = water, A = wood.
func cover_image() -> Image:
	var ground: PackedInt32Array = TerrainLayer.ground_types(_map)
	var out: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for i: int in ground.size():
		var wood: bool = ground[i] == Terrain.Type.FOREST or ground[i] == Terrain.Type.FELLED
		out.set_pixel(i % width, i / width, Color(water[i], 0.0, 0.0, 1.0 if wood else 0.0))
	return out


## Picture of the roads (RoadLines.image).
func road_image() -> Image:
	return road_lines().image()


func road_lines() -> RoadLines:
	if not _map.config.ways.is_empty():
		return RoadLines.from_ways(_map.config.ways, width, height)
	var ground: PackedInt32Array = TerrainLayer.ground_types(_map)
	var road: PackedByteArray = PackedByteArray()
	var house: PackedByteArray = PackedByteArray()
	road.resize(ground.size())
	house.resize(ground.size())
	for i: int in ground.size():
		# A road runs on over its bridges.
		road[i] = 1 if ground[i] == Terrain.Type.ROAD or ground[i] == Terrain.Type.BRIDGE else 0
		house[i] = 1 if ground[i] == Terrain.Type.BUILDING else 0
	var places: Array[CellGroup] = _map.pois.duplicate()
	# A road ends at the bunker, whatever else of the HQ stands beside it.
	for s: HqSite in _map.hq_sites:
		var g: CellGroup = CellGroup.new()
		g.cells = HqSite.cells_of(s.facilities[0].cells)
		g.center = s.center
		places.append(g)
	return RoadLines.new(road, house, places, width, height)


## How far each cell of water lies from dry land, in cells up to FAR_OUT; 0 on
## land. Where the river is deep.
func offshore() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(width * height)
	for i: int in out.size():
		if water[i] < 0.7:
			continue
		var c: Vector2i = Vector2i(i % width, i / width)
		var best: float = FAR_OUT
		for y: int in range(maxi(0, c.y - int(FAR_OUT)), mini(height, c.y + int(FAR_OUT) + 1)):
			for x: int in range(maxi(0, c.x - int(FAR_OUT)), mini(width, c.x + int(FAR_OUT) + 1)):
				if water[y * width + x] < 0.7:
					best = minf(best, Vector2(x - c.x, y - c.y).length())
		out[i] = best
	return out


## Picture of the rest: R = yards round houses, G = open enough for fields,
## B = ford, A = assembly ground of the spawn zones.
func use_image() -> Image:
	var ground: PackedInt32Array = TerrainLayer.ground_types(_map)
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(ground.size())
	for i: int in ground.size():
		var busy: bool = ground[i] != Terrain.Type.PLAIN or _map.terrain[i] != Terrain.Type.PLAIN or is_paved(i)
		if not busy and i % width + 1 < width and i + width < ground.size():
			busy = _map.elevation[i] != _map.elevation[i + 1] or _map.elevation[i] != _map.elevation[i + width]
		if not busy:
			continue
		for y: int in range(maxi(0, i / width - FARM_CLEAR), mini(height, i / width + FARM_CLEAR + 1)):
			for x: int in range(maxi(0, i % width - FARM_CLEAR), mini(width, i % width + FARM_CLEAR + 1)):
				taken[y * width + x] = 1
	var out: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for i: int in ground.size():
		var spawn: bool = ground[i] == Terrain.Type.ENEMY_SPAWN or ground[i] == Terrain.Type.PLAYER_SPAWN
		out.set_pixel(i % width, i / width, Color(1.0 if _is_yard(ground[i]) else 0.0, 1.0 - taken[i], ford[i], 1.0 if spawn else 0.0))
	for s: HqSite in _map.hq_sites:
		_wear(s, out)
	return out


## Trodden earth under an HQ's facilities and on the paths to its bunker.
func _wear(s: HqSite, out: Image) -> void:
	for f: HqSite.Facility in s.facilities:
		for c: Vector2i in HqSite.cells_of(f.cells):
			_tread(out, c, WORN)
		if f.kind >= HqSite.Kind.NEST:
			continue
		for c: Vector2i in HqSite.cells_of(f.cells.grow(1)):
			_tread(out, c, PATH * 0.6)
		var from: Vector2 = Vector2(f.cells.position) + Vector2(f.cells.size) * 0.5
		var steps: int = ceili(from.distance_to(s.center) * 2.0)
		for k: int in steps:
			_tread(out, Vector2i(from.lerp(s.center, float(k) / steps).floor()), PATH)


func _tread(out: Image, c: Vector2i, much: float) -> void:
	if not _map.in_bounds(c):
		return
	var was: Color = out.get_pixelv(c)
	was.r = maxf(was.r, much)
	out.set_pixelv(c, was)


func is_paved(i: int) -> bool:
	return not _map.paving.is_empty() and _map.paving[i] != GameMap.Paving.NONE


## Picture of the paving of towns: R = brick, G = concrete.
func paving_image() -> Image:
	var out: Image = Image.create_empty(width, height, false, Image.FORMAT_RG8)
	for i: int in _map.paving.size():
		out.set_pixel(i % width, i / width, Color(1.0 if _map.paving[i] == GameMap.Paving.BRICK else 0.0,
				1.0 if _map.paving[i] == GameMap.Paving.CONCRETE else 0.0, 0.0))
	return out


static func _is_yard(t: int) -> bool:
	return t == Terrain.Type.BUILDING or t == Terrain.Type.RUBBLE


## Picture of the ground that has rules of its own: R = marsh, G = standing
## crops, B = mud, A = sand.
func soil_image() -> Image:
	var ground: PackedInt32Array = TerrainLayer.ground_types(_map)
	var out: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for i: int in ground.size():
		var c: Color = Color(0.0, 0.0, 0.0, 0.0)
		if ground[i] >= Terrain.Type.MARSH and ground[i] <= Terrain.Type.SAND:
			c[ground[i] - Terrain.Type.MARSH] = 1.0
		out.set_pixel(i % width, i / width, c)
	return out


## Heading in radians of the fields in each FIELD_PATCH square, one texel each.
func field_turns() -> Image:
	var out: Image = Image.create_empty(ceili(float(width) / FIELD_PATCH), ceili(float(height) / FIELD_PATCH), false, Image.FORMAT_RF)
	for y: int in out.get_height():
		for x: int in out.get_width():
			out.set_pixel(x, y, Color(deg_to_rad(FIELD_TURNS[Scenery.mix(x, y, 2) % FIELD_TURNS.size()]), 0.0, 0.0))
	return out
