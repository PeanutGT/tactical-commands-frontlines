class_name CoverField
extends RefCounted
## How much the ground shields a soldier (0..1; hit chance × (1 − cover)).
## Two layers: per map cell from terrain and field works, and per tactical
## cell (5 m on most maps) from the map's cover objects (low walls, ruins,
## hedges, trenches, sandbags). A point gets the better of the two. cover_at
## is the most a point can give; cover_from what it gives against fire from
## one side, which is what shots and soldiers looking for cover use.

## Tried in a map cell when its nearest point is taken (metres).
const ELBOW_STEPS: Array[Vector2] = [Vector2.ZERO, Vector2(2.3, 0), Vector2(-2.3, 0), Vector2(0, 2.3), Vector2(0, -2.3),
	Vector2(4.6, 0), Vector2(-4.6, 0), Vector2(0, 4.6), Vector2(0, -4.6),
	Vector2(6.9, 0), Vector2(-6.9, 0), Vector2(0, 6.9), Vector2(0, -6.9), Vector2(9.2, 0), Vector2(-9.2, 0), Vector2(0, 9.2), Vector2(0, -9.2)]

var map: GameMap
## Per map cell, from terrain and field works.
var values: PackedFloat32Array = PackedFloat32Array()
## The part of `values` that shields from every side (not buildings beside).
var _all_round: PackedFloat32Array = PackedFloat32Array()
var _index: CoverIndex
## Per tactical cell, from cover objects; empty when the map has none.
var fine: PackedFloat32Array = PackedFloat32Array()
var fine_w: int = 0
var fine_h: int = 0
var fine_m: float = 5.0


func _init(p_map: GameMap) -> void:
	map = p_map
	values.resize(map.width * map.height)
	_all_round.resize(map.width * map.height)
	for y: int in map.height:
		for x: int in map.width:
			values[y * map.width + x] = _cell_cover(Vector2i(x, y))
			_all_round[y * map.width + x] = _cell_all_round(Vector2i(x, y))
	_build_fine()


## The ground changed under `cells`: re-reads them and their neighbours
## (a building shields the cells beside it).
func refresh(cells: Array[Vector2i]) -> void:
	for c: Vector2i in cells:
		for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if map.in_bounds(n):
				values[map.index_of(n)] = _cell_cover(n)
				_all_round[map.index_of(n)] = _cell_all_round(n)


## Cover object `k` broke: re-reads the tactical cells it lies on.
func refresh_object(k: int) -> void:
	if _index == null:
		return
	for c: Vector2i in map.cover_objects[k].tactical_cells(fine_m):
		if c.x < 0 or c.y < 0 or c.x >= fine_w or c.y >= fine_h:
			continue
		var most: float = 0.0
		for j: int in _index.about((Vector2(c) + Vector2(0.5, 0.5)) * fine_m, fine_m):
			var o: CoverObject = map.cover_objects[j]
			if o.cover() > most and o.tactical_cells(fine_m).has(c):
				most = o.cover()
		fine[c.y * fine_w + c.x] = most


func cover_at_cell(c: Vector2i) -> float:
	return values[map.index_of(c)] if map.in_bounds(c) else 0.0


func cover_at(p_m: Vector2) -> float:
	var v: float = cover_at_cell(map.cell_of_m(p_m))
	if not fine.is_empty():
		var x: int = floori(p_m.x / fine_m)
		var y: int = floori(p_m.y / fine_m)
		if x >= 0 and y >= 0 and x < fine_w and y < fine_h:
			v = maxf(v, fine[y * fine_w + x])
	return v


## Cover at `p_m` against fire from `threat_m`: woods, trenches and ruins
## shield all round, but a wall, hedge or sandbag line only when it lies
## between the two, and a building only on the side it stands.
func cover_from(p_m: Vector2, threat_m: Vector2) -> float:
	var c: Vector2i = map.cell_of_m(p_m)
	var v: float = 0.0
	if map.in_bounds(c):
		var i: int = map.index_of(c)
		v = _all_round[i]
		if values[i] > v and _building_towards(c, threat_m - p_m):
			v = values[i]
	if _index != null:
		for k: int in _index.at(p_m):
			var o: CoverObject = map.cover_objects[k]
			var give: float = o.cover()
			if give > v and o.shields(p_m, threat_m):
				v = give
	return v


## Best place within `radius_m` of `from_m` to fight `threat_m` from: cover
## against it, less COVER_TRAVEL_COST per metre away, never on a point in
## `taken` (squadmates' places) or in `extra`'s way. `extra` holds more
## places to try as (x, y, cover): the lee of vehicles. `can_see`
## (Callable(Vector2) -> bool) keeps only places with a line of fire.
## Returns `from_m` when nothing beats it.
func best_against(from_m: Vector2, radius_m: float, threat_m: Vector2, taken: PackedVector2Array = PackedVector2Array(),
		extra: PackedVector3Array = PackedVector3Array(), can_see: Callable = Callable()) -> Vector2:
	var best: Array = [cover_from(from_m, threat_m), from_m]
	if not _free(from_m, taken):
		best[0] = 0.0
	var mpc: float = map.config.meters_per_cell
	var here: Vector2i = map.cell_of_m(from_m)
	var r: int = ceili(radius_m / mpc)
	var inset: Vector2 = Vector2.ONE * minf(SoldierRules.COVER_INSET_M, mpc * 0.5)
	for y: int in range(maxi(0, here.y - r), mini(map.height, here.y + r + 1)):
		for x: int in range(maxi(0, here.x - r), mini(map.width, here.x + r + 1)):
			var v: float = values[y * map.width + x]
			if v <= best[0] or map.terrain[y * map.width + x] == Terrain.Type.BUILDING:
				continue
			var lo: Vector2 = Vector2(x, y) * mpc
			var hi: Vector2 = lo + Vector2.ONE * mpc - inset
			for step: Vector2 in ELBOW_STEPS:
				if _try(best, (from_m.clamp(lo + inset, hi) + step).clamp(lo + inset, hi), v, from_m, radius_m, threat_m, taken, can_see):
					break
	for k: int in _index.about(from_m, radius_m) if _index != null else PackedInt32Array():
		var o: CoverObject = map.cover_objects[k]
		var v: float = o.cover()
		if v <= best[0]:
			continue
		for p: Vector2 in o.places(from_m, threat_m):
			if _try(best, p, v, from_m, radius_m, threat_m, taken, can_see):
				break
	for e: Vector3 in extra:
		_try(best, Vector2(e.x, e.y), e.z, from_m, radius_m, threat_m, taken, can_see, e.z)
	return best[1]


## Puts `p` in `best` ([score, point]) when it scores higher; `most` is the
## most cover it can give, `given` its cover when not the field's to say.
func _try(best: Array, p: Vector2, most: float, from_m: Vector2, radius_m: float, threat_m: Vector2, taken: PackedVector2Array,
		can_see: Callable, given: float = -1.0) -> bool:
	var d: float = p.distance_to(from_m)
	var travel: float = d * SoldierRules.COVER_TRAVEL_COST
	if d > radius_m or most - travel <= best[0] or not _free(p, taken):
		return false
	var score: float = (given if given >= 0.0 else cover_from(p, threat_m)) - travel
	if score <= best[0] or not Movement.passable(map, map.cell_of_m(p), false) or not map.is_playable_m(p):
		return false
	if can_see.is_valid() and not can_see.call(p):
		return false
	best[0] = score
	best[1] = p
	return true


static func _free(p: Vector2, taken: PackedVector2Array) -> bool:
	for t: Vector2 in taken:
		if t.distance_squared_to(p) < SoldierRules.COVER_ELBOW_M * SoldierRules.COVER_ELBOW_M:
			return false
	return true


func _building_towards(c: Vector2i, way: Vector2) -> bool:
	var least: float = way.length() * SoldierRules.COVER_BUILDING_SIDE
	return (absf(way.x) >= least and _is_building(c + Vector2i(signi(roundi(signf(way.x))), 0))) \
		or (absf(way.y) >= least and _is_building(c + Vector2i(0, signi(roundi(signf(way.y))))))


func _is_building(c: Vector2i) -> bool:
	return map.in_bounds(c) and map.terrain_at(c) == Terrain.Type.BUILDING


func _build_fine() -> void:
	if map.cover_objects.is_empty():
		return
	_index = map.cover_index()
	fine_m = map.config.tactical_m
	var size: Vector2i = map.tactical_size()
	fine_w = size.x
	fine_h = size.y
	fine.resize(fine_w * fine_h)
	for o: CoverObject in map.cover_objects:
		for c: Vector2i in o.tactical_cells(fine_m):
			if c.x >= 0 and c.y >= 0 and c.x < fine_w and c.y < fine_h:
				var i: int = c.y * fine_w + c.x
				fine[i] = maxf(fine[i], o.cover())


## Cover of cell `c` from what is on it: the same against fire from anywhere.
func _cell_all_round(c: Vector2i) -> float:
	var v: float = 0.0
	match map.works_at(c):
		Works.Type.TRENCH:
			v = SoldierRules.COVER_TRENCH
		Works.Type.MG_NEST:
			v = SoldierRules.COVER_MG_NEST
		Works.Type.OBS_POST:
			v = SoldierRules.COVER_OBS_POST
	var t: int = map.terrain_at(c)
	match t:
		Terrain.Type.FOREST:
			v = maxf(v, SoldierRules.COVER_FOREST)
		Terrain.Type.RUBBLE:
			v = maxf(v, SoldierRules.COVER_RUBBLE)
		Terrain.Type.FELLED:
			v = maxf(v, SoldierRules.COVER_FELLED)
		Terrain.Type.BUILDING:
			v = maxf(v, SoldierRules.COVER_BUILDING)
	return v


## The same, or that of a building right beside it.
func _cell_cover(c: Vector2i) -> float:
	var v: float = _cell_all_round(c)
	if Terrain.INFANTRY_OK[map.terrain_at(c)]:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if map.in_bounds(n) and map.terrain_at(n) == Terrain.Type.BUILDING:
				v = maxf(v, SoldierRules.COVER_BESIDE_BUILDING)
				break
	return v
