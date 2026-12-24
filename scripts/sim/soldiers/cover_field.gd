class_name CoverField
extends RefCounted
## How much the ground shields a soldier (0..1; hit chance × (1 − cover)).
## Two layers: per map cell from terrain and field works, and per tactical
## cell (5 m on most maps) from the map's cover objects (low walls, ruins,
## hedges, trenches, sandbags). A point gets the better of the two. Soldiers
## only use cover_at / best_near.

var map: GameMap
## Per map cell, from terrain and field works.
var values: PackedFloat32Array = PackedFloat32Array()
## Per tactical cell, from cover objects; empty when the map has none.
var fine: PackedFloat32Array = PackedFloat32Array()
var fine_w: int = 0
var fine_h: int = 0
var fine_m: float = 5.0


func _init(p_map: GameMap) -> void:
	map = p_map
	values.resize(map.width * map.height)
	for y: int in map.height:
		for x: int in map.width:
			values[y * map.width + x] = _cell_cover(Vector2i(x, y))
	_build_fine()


## The ground changed under `cells`: re-reads them and their neighbours
## (a building shields the cells beside it).
func refresh(cells: Array[Vector2i]) -> void:
	for c: Vector2i in cells:
		for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if map.in_bounds(n):
				values[map.index_of(n)] = _cell_cover(n)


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


## Best cover an infantryman can stand in within `radius_m` of `from_m`: the
## point of that map cell or cover-object cell nearest to `from_m` (so
## soldiers sharing a cell spread out). Ties go to the nearer point. Returns
## `from_m` when nothing nearby beats where it already is. Ground outside the
## playable area is never picked.
func best_near(from_m: Vector2, radius_m: float) -> Vector2:
	var best: Array = [cover_at(from_m), from_m, 0.0]
	_search(best, from_m, radius_m, map.config.meters_per_cell, map.width, map.height, values)
	if not fine.is_empty():
		_search(best, from_m, radius_m, fine_m, fine_w, fine_h, fine)
	return best[1]


## One grid's pass of best_near; `best` is [value, point, distance²].
func _search(best: Array, from_m: Vector2, radius_m: float, cell_m: float, w: int, h: int, grid: PackedFloat32Array) -> void:
	var here: Vector2i = Vector2i((from_m / cell_m).floor())
	var r: int = ceili(radius_m / cell_m)
	var r2: float = radius_m * radius_m
	var inset: float = minf(SoldierRules.COVER_INSET_M, cell_m * 0.5)
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var c: Vector2i = here + Vector2i(dx, dy)
			if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
				continue
			var v: float = grid[c.y * w + c.x]
			if v <= 0.0 or v < float(best[0]):
				continue
			var lo: Vector2 = Vector2(c) * cell_m
			var p: Vector2 = from_m.clamp(lo + Vector2(inset, inset), lo + Vector2(cell_m - inset, cell_m - inset))
			var d2: float = p.distance_squared_to(from_m)
			if d2 > r2:
				continue
			if not Movement.passable(map, map.cell_of_m(p), false) or not map.is_playable_m(p):
				continue
			# The point's real value: a fine cell inside a better map cell gets that cell's value.
			v = cover_at(p)
			if v > float(best[0]) or (v == float(best[0]) and d2 < float(best[2])):
				best[0] = v
				best[1] = p
				best[2] = d2


func _build_fine() -> void:
	if map.cover_objects.is_empty():
		return
	fine_m = map.config.tactical_m
	var size: Vector2i = map.tactical_size()
	fine_w = size.x
	fine_h = size.y
	fine.resize(fine_w * fine_h)
	for o: CoverObject in map.cover_objects:
		for c: Vector2i in o.tactical_cells(fine_m):
			if c.x >= 0 and c.y >= 0 and c.x < fine_w and c.y < fine_h:
				var i: int = c.y * fine_w + c.x
				fine[i] = maxf(fine[i], CoverObject.COVER[o.kind])


func _cell_cover(c: Vector2i) -> float:
	var v: float = 0.0
	match map.works_at(c):
		Works.Type.TRENCH:
			v = SoldierRules.COVER_TRENCH
		Works.Type.MG_NEST:
			v = SoldierRules.COVER_MG_NEST
		Works.Type.OBS_POST:
			v = SoldierRules.COVER_OBS_POST
	var t: int = map.terrain_at(c)
	if t == Terrain.Type.FOREST:
		v = maxf(v, SoldierRules.COVER_FOREST)
	if Terrain.INFANTRY_OK[t]:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if map.in_bounds(n) and map.terrain_at(n) == Terrain.Type.BUILDING:
				v = maxf(v, SoldierRules.COVER_BESIDE_BUILDING)
				break
	return v
