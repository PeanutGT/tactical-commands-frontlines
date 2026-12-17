class_name CoverField
extends RefCounted
## How much each map cell shields a soldier (0..1; hit chance × (1 − cover)),
## from terrain and field works. Task 1 adds a cover-object layer on finer
## cells; soldiers only use cover_at / best_near, so that can slot in here.

var map: GameMap
var values: PackedFloat32Array = PackedFloat32Array()


func _init(p_map: GameMap) -> void:
	map = p_map
	values.resize(map.width * map.height)
	for y: int in map.height:
		for x: int in map.width:
			values[y * map.width + x] = _cell_cover(Vector2i(x, y))


func cover_at_cell(c: Vector2i) -> float:
	return values[map.index_of(c)] if map.in_bounds(c) else 0.0


func cover_at(p_m: Vector2) -> float:
	return cover_at_cell(map.cell_of_m(p_m))


## Best cover an infantryman can stand in within `radius_m` of `from_m`: the
## point of that cell nearest to `from_m` (so soldiers sharing a cell spread
## out). Ties go to the nearer cell. Returns `from_m` when nothing nearby
## beats where it already is.
func best_near(from_m: Vector2, radius_m: float) -> Vector2:
	var mpc: float = map.config.meters_per_cell
	var here: Vector2i = map.cell_of_m(from_m)
	var best_val: float = cover_at_cell(here)
	var best: Vector2 = from_m
	var best_d2: float = 0.0
	var r: int = ceili(radius_m / mpc)
	var r2: float = radius_m * radius_m
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var c: Vector2i = here + Vector2i(dx, dy)
			if not map.in_bounds(c):
				continue
			var v: float = values[c.y * map.width + c.x]
			if v < best_val or v <= 0.0:
				continue
			if not Movement.passable(map, c, false):
				continue
			var lo: Vector2 = Vector2(c) * mpc
			var inset: float = minf(SoldierRules.COVER_INSET_M, mpc * 0.5)
			var p: Vector2 = from_m.clamp(lo + Vector2(inset, inset), lo + Vector2(mpc - inset, mpc - inset))
			var d2: float = p.distance_squared_to(from_m)
			if d2 > r2:
				continue
			if v > best_val or d2 < best_d2:
				best_val = v
				best = p
				best_d2 = d2
	return best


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
