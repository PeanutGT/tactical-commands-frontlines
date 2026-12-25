extends TestCase
## Water of the 3D view: where the ground dips under it, narrow land and
## water, the current, bridges.


func _river(rows: Array[String]) -> GameMap:
	return TestCase.map_from_rows(rows)


func test_ground_dips_under_water_only() -> void:
	var f: HeightField = HeightField.new(_river([".......", "..~~~..", "..~~~..", "..~~~..", "..~~~..", "......."] as Array[String]))
	check(f.ground_at(Vector2(3.5, 3.0)) < -0.35, "deep in the middle")
	check(is_equal_approx(f.ground_at(Vector2(0.5, 3.0)), 0.0), "dry away from it")
	check(f.ground_at(Vector2(1.4, 3.0)) > -GroundMasks.WATER_DROP, "the bank cell stands clear of the water")


func test_ford_is_shallow() -> void:
	var f: HeightField = HeightField.new(_river(["..~~~..", "..~~~..", "..ooo..", "..ooo..", "..ooo..", "..~~~.."] as Array[String]))
	var bed: float = f.ground_at(Vector2(3.5, 3.5))
	check(bed < -GroundMasks.WATER_DROP and bed > -0.6 * GroundMasks.BED, "wading depth: %f" % bed)


func test_narrow_island_is_dry_and_narrow_stream_wet() -> void:
	var island: HeightField = HeightField.new(_river(["~~~.~~~", "~~~.~~~", "~~~.~~~", "~~~.~~~"] as Array[String]))
	check(island.ground_at(Vector2(3.5, 2.0)) > -GroundMasks.WATER_DROP, "island one cell wide")
	var stream: HeightField = HeightField.new(_river(["...~...", "...~...", "...~...", "...~..."] as Array[String]))
	check(stream.ground_at(Vector2(3.5, 2.0)) < -GroundMasks.WATER_DROP, "stream one cell wide")


func test_current_runs_down_the_map_and_round_an_island() -> void:
	var rows: Array[String] = ["..~~~..", "..~~~..", ".~~~~~.", ".~~.~~.", ".~~.~~.", ".~~~~~.", "..~~~..", "..~~~.."]
	var map: GameMap = _river(rows)
	var wet: PackedByteArray = PackedByteArray()
	for t: int in map.terrain:
		wet.append(1 if t == Terrain.Type.WATER else 0)
	var v: PackedVector2Array = WaterFlow.solve(wet, map.width, map.height)
	for c: Vector2i in [Vector2i(3, 0), Vector2i(1, 3), Vector2i(5, 4), Vector2i(3, 7)]:
		check(v[c.y * map.width + c.x].y > 0.1, "down at %s: %s" % [c, v[c.y * map.width + c.x]])


func test_pond_stands_still() -> void:
	var map: GameMap = _river([".....", ".~~~.", ".~~~.", "....."] as Array[String])
	var wet: PackedByteArray = PackedByteArray()
	for t: int in map.terrain:
		wet.append(1 if t == Terrain.Type.WATER else 0)
	for v: Vector2 in WaterFlow.solve(wet, map.width, map.height):
		check_eq(v, Vector2.ZERO, "no current")


func test_bridge_follows_its_road_and_breaks() -> void:
	var map: GameMap = _river(["r..~~...", "rrrbb...", "...bbrrr", "...~~..r"] as Array[String])
	check_eq(map.bridges.size(), 1, "one bridge")
	var way: Vector2 = Bridges3D.heading(map, map.bridges[0])
	check(absf(way.x) > 0.9, "across the river: %s" % way)
	check(not Bridges3D.is_broken(map, map.bridges[0]), "whole")
	map.terrain[map.index_of(map.bridges[0].cells[0])] = Terrain.Type.WATER
	check(Bridges3D.is_broken(map, map.bridges[0]), "broken once it is water")


func test_bridge_shows_its_outside_whichever_way_it_runs() -> void:
	for rows: Array in [["r..~~...", "rrrbb...", "...bbrrr", "...~~..r"], [".rr.", ".rr.", "~bb~", "~bb~", ".rr.", ".rr."]]:
		var lines: Array[String] = []
		lines.assign(rows)
		var map: GameMap = _river(lines)
		for wreck: bool in [false, true]:
			var a: Array = Bridges3D._mesh(HeightField.new(map), map.bridges[0], wreck).surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var bad: int = 0
			var up: float = 0.0
			for i: int in range(0, v.size(), 3):
				var out: Vector3 = (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
				bad += 1 if out.dot(n[i]) <= 0.0 else 0
				up += out.y if absf(v[i].y - ViewMath3D.DECK_H) < 0.004 else 0.0
			check_eq(bad, 0, "triangles inside out")
			check(up > 0.0, "the deck faces up")
