extends TestCase
## What the match keeps between ground changes (views in Vision, connected
## areas in Pathfinder) stays the same as working it all out again.


## Woods, houses and hills strewn over a small map, the same every time.
func _strewn(rng: RandomNumberGenerator) -> Simulation:
	var rows: Array[String] = []
	var heights: Array[String] = []
	for y: int in 26:
		var row: String = ""
		var height: String = ""
		for x: int in 30:
			row += ["f", "#", "#", "~", "h"][rng.randi() % 5] if rng.randf() < 0.24 else "."
			height += str(rng.randi_range(1, 3)) if rng.randf() < 0.12 else "0"
		rows.append(row)
		heights.append(height)
	return Simulation.new(map_from_rows(rows, heights), 5)


func _plain_ray(v: Vision, o: Vector2i, to: Vector2i, r: float, inner: int, out: Dictionary) -> void:
	var map: GameMap = v.map
	var eo: int = map.elevation_at(o)
	var d: Vector2i = Vector2i(absi(to.x - o.x), -absi(to.y - o.y))
	var err: int = d.x + d.y
	var c: Vector2i = o
	var ridge: int = -1
	while c != to:
		var e2: int = 2 * err
		if e2 >= d.y:
			err += d.y
			c.x += signi(to.x - o.x)
		if e2 <= d.x:
			err += d.x
			c.y += signi(to.y - o.y)
		if not map.in_bounds(c) or float((c - o).length_squared()) > r * r:
			return
		var i: int = map.index_of(c)
		var shown: bool = ridge <= maxi(eo, map.top_level(i))
		if shown:
			out[i] = true
		var ground: int = map.terrain[i]
		if ((Terrain.BLOCKS_SIGHT[ground] and not (v._over_hq and ground == Terrain.Type.HQ)) or v.smoke[i] > 0) \
				and maxi(absi(c.x - o.x), absi(c.y - o.y)) > inner:
			var house: Scenery.Building = v.scenery.building_on(c) if ground == Terrain.Type.BUILDING else null
			if house == null:
				return
			if v.smoke[i] > 0 or not house.rect.has_point(o):
				if shown:
					for h: Vector2i in house.cells():
						out[map.index_of(h)] = true
				return
		ridge = maxi(ridge, map.top_level(i))


## The view from `o`, ray by ray, cell indices in order.
func _plain_view(v: Vision, o: Vector2i, r: float, inner: int) -> Array:
	var out: Dictionary = {v.map.index_of(o): true}
	var reach: int = ceili(r)
	for k: int in range(-reach, reach):
		_plain_ray(v, o, o + Vector2i(k, -reach), r, inner, out)
		_plain_ray(v, o, o + Vector2i(reach, k), r, inner, out)
		_plain_ray(v, o, o + Vector2i(-k, reach), r, inner, out)
		_plain_ray(v, o, o + Vector2i(-reach, -k), r, inner, out)
	return out.keys()


func test_views_are_the_rays_walked_one_by_one() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	for round_no: int in 4:
		var v: Vision = _strewn(rng).vision
		v.add_smoke(Vector2(12, 12), 2.5)
		for k: int in 60:
			var o: Vector2i = Vector2i(rng.randi() % v.map.width, rng.randi() % v.map.height)
			var r: float = rng.randf_range(0.5, 14.0)
			var inner: int = k % 3
			v._over_hq = k % 4 == 0
			check_eq(Array(v._trace(o, r, inner)), _plain_view(v, o, r, inner), "from %s, %.2f cells, inner %d" % [o, r, inner])
		v._over_hq = false


func test_kept_views_are_right_after_the_ground_changes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var sim: Simulation = _strewn(rng)
	var v: Vision = sim.vision
	var from: Array[Vector2i] = []
	for k: int in 40:
		from.append(Vector2i(rng.randi() % v.map.width, rng.randi() % v.map.height))
	var kept: int = 0
	for change: int in 30:
		for o: Vector2i in from:
			v._view(o, 9.0, 0)
		var before: int = v.cached_views()
		var c: Vector2i = Vector2i(rng.randi() % v.map.width, rng.randi() % v.map.height)
		sim.change_cells([c, c + Vector2i.RIGHT] as Array[Vector2i], [Terrain.Type.RUBBLE, Terrain.Type.FELLED, Terrain.Type.FOREST][change % 3])
		kept += v.cached_views()
		check(v.cached_views() <= before, "none added")
		for o: Vector2i in from:
			check_eq(Array(v._view(o, 9.0, 0)), _plain_view(v, o, 9.0, 0), "change %d, from %s" % [change, o])
	check(kept > 30 * 20, "most views are kept (%d)" % kept)


func test_areas_are_right_after_the_ground_changes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	var sim: Simulation = _strewn(rng)
	var map: GameMap = sim.map
	var finder: Pathfinder = Pathfinder.new(map)
	var kept: int = 0
	for change: int in 120:
		for cls: int in 2:
			finder._ensure_regions(cls)
		var c: Vector2i = Vector2i(rng.randi() % map.width, rng.randi() % map.height)
		# Mostly houses and woods coming down, as in a match; now and then a wall.
		map.terrain[map.index_of(c)] = Terrain.Type.WATER if change % 5 == 0 else Terrain.Type.RUBBLE
		finder.refresh([c] as Array[Vector2i])
		var fresh: Pathfinder = Pathfinder.new(map)
		for cls: int in 2:
			kept += 0 if finder._region[cls].is_empty() else 1
			finder._ensure_regions(cls)
			fresh._ensure_regions(cls)
			check_eq(finder._step_mask[cls], fresh._step_mask[cls], "steps, change %d" % change)
			check(_same_areas(finder._region[cls], fresh._region[cls]), "areas, change %d class %d" % [change, cls])
	check(kept > 120, "most changes keep the areas (%d of 240)" % kept)


## Whether two labellings part the cells the same way.
func _same_areas(a: PackedInt32Array, b: PackedInt32Array) -> bool:
	var there: Dictionary[int, int] = {}
	var back: Dictionary[int, int] = {}
	for i: int in a.size():
		if there.get_or_add(a[i], b[i]) != b[i] or back.get_or_add(b[i], a[i]) != a[i]:
			return false
	return there.get(-1, -1) == -1
