extends TestCase
## Explicit ramps (map.json "cliffs": "ramps") and the 高台 map.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

static var _gaotai: GameMap


static func _map() -> GameMap:
	if _gaotai == null:
		_gaotai = MapLoader.load_map("res://maps/gaotai")
	return _gaotai


## Plain map with explicit ramps; height chars 0-3 are levels, a / b / c are
## ramp cells up to level 1 / 2 / 3.
static func _ramp_map(heights: Array[String]) -> GameMap:
	var greys: Dictionary = {"0": 0, "1": 85, "2": 170, "3": 255, "a": 42, "b": 127, "c": 212}
	var w: int = heights[0].length()
	var terrain: Array[String] = []
	var rgba: PackedByteArray = PackedByteArray()
	for row: String in heights:
		terrain.append(".".repeat(w))
		for ch: String in row:
			var g: int = greys[ch]
			rgba.append_array(PackedByteArray([g, g, g, 255]))
	var config: MapConfig = MapConfig.from_dict({"id": "ramps", "cliffs": "ramps", "size": {"w": w, "h": heights.size()}})
	return GameMap.build(config, rgba_from_rows(terrain, {".": Terrain.RGB[Terrain.Type.PLAIN]}), w, heights.size(), rgba)


func test_config_reads_cliff_rule() -> void:
	check(MapConfig.from_dict({"cliffs": "ramps"}).explicit_ramps, "ramps")
	check(not MapConfig.from_dict({}).explicit_ramps, "default keeps the old rule")


func test_ramp_greys_parse() -> void:
	var map: GameMap = _ramp_map(["0a1b2c3"])
	var levels: Array[int] = []
	var ramps: Array[bool] = []
	for x: int in 7:
		levels.append(map.elevation_at(Vector2i(x, 0)))
		ramps.append(map.is_ramp(Vector2i(x, 0)))
	check_eq(levels, [0, 1, 1, 2, 2, 3, 3] as Array[int], "levels")
	check_eq(ramps, [false, true, false, true, false, true, false] as Array[bool], "ramp cells")


func test_one_level_step_is_a_cliff_without_a_ramp() -> void:
	var map: GameMap = _ramp_map([
		"0011",
		"0011",
		"0a11",
	])
	check(map.cliff_between(Vector2i(1, 0), Vector2i(2, 0)), "0 -> 1 without ramp is a cliff")
	check(not map.cliff_between(Vector2i(0, 2), Vector2i(1, 2)), "onto the ramp")
	check(not map.cliff_between(Vector2i(1, 2), Vector2i(2, 2)), "off the ramp to the top")
	check(not Movement.can_step(map, Vector2i(1, 0), Vector2i(2, 0), false), "no climbing the edge")
	var pf: Pathfinder = Pathfinder.new(map)
	var p: Array[Vector2i] = pf.find_path(Vector2i(0, 0), Vector2i(3, 0), true)
	check_eq(p.back(), Vector2i(3, 0), "reaches the top")
	check(p.has(Vector2i(1, 2)), "by the ramp")


func test_two_levels_need_two_ramp_steps() -> void:
	var map: GameMap = _ramp_map(["00ab22"])
	check(map.cliff_between(Vector2i(1, 0), Vector2i(3, 0)) == true, "0 next to level-2 ramp is still a cliff")
	var pf: Pathfinder = Pathfinder.new(map)
	check_eq(pf.find_path(Vector2i(0, 0), Vector2i(5, 0), true).back(), Vector2i(5, 0), "walks up both ramp steps")


func test_old_rule_unchanged_without_flag() -> void:
	var map: GameMap = map_from_rows(["...."], ["0011"])
	check(not map.cliff_between(Vector2i(1, 0), Vector2i(2, 0)), "one level is a ramp on 河城-style maps")


func test_gaotai_layout() -> void:
	var map: GameMap = _map()
	check_eq(Vector2i(map.width, map.height), Vector2i(192, 192), "size")
	check(map.config.explicit_ramps, "explicit ramps")
	check_eq(map.pois.size(), 11, "11 points")
	check_eq(map.hqs.size(), 2, "two HQs")
	var centre: CellGroup = null
	for p: CellGroup in map.pois:
		if p.center.distance_to(Vector2(96, 96)) < 2.0:
			centre = p
	check(centre != null, "a point at the centre")
	if centre != null:
		check_eq(map.elevation_at(Vector2i(centre.center.floor())), 3, "centre point on the peak")
	# Point-symmetric heights.
	var same: bool = true
	for i: int in map.elevation.size():
		same = same and map.elevation[i] == map.elevation[map.elevation.size() - 1 - i]
	check(same, "heights point-symmetric")


func test_gaotai_points_reachable() -> void:
	var map: GameMap = _map()
	var pf: Pathfinder = Pathfinder.new(map)
	for zone: CellGroup in [map.player_spawn, map.enemy_spawn]:
		for vehicle: bool in [false, true]:
			var from: Vector2i = passable_near(map, Vector2i(zone.center.floor()), vehicle)
			for p: CellGroup in map.pois:
				var to: Vector2i = passable_near(map, Vector2i(p.center.floor()), vehicle)
				var path: Array[Vector2i] = pf.find_path(from, to, vehicle)
				check(not path.is_empty() and path[path.size() - 1] == to,
					"point %d from %s vehicle=%s" % [p.id, from, vehicle])


func test_gaotai_start_points() -> void:
	var sim: Simulation = Simulation.new(_map(), 1)
	check_eq(sim.points_held(P), 4, "player starts with 4")
	check_eq(sim.points_held(E), 4, "enemy starts with 4")


## The centre plateau is only climbed by its ramps: a vehicle at its west
## foot cannot step straight up the cliff beside the ramp.
func test_gaotai_centre_is_cliffed() -> void:
	var map: GameMap = _map()
	check_eq(map.elevation_at(Vector2i(82, 100)), 2, "plateau edge")
	check_eq(map.elevation_at(Vector2i(81, 100)), 0, "foot of the cliff")
	check(not Movement.can_step(map, Vector2i(81, 100), Vector2i(82, 100), true), "no driving up the cliff")


func test_map_catalog_lists_maps_default_first() -> void:
	var dirs: Array[String] = []
	for e: MapCatalog.Entry in MapCatalog.list():
		dirs.append(e.dir)
	check_eq(dirs[0], MapCatalog.DEFAULT_DIR, "高台 first")
	check(dirs.has("res://maps/hecheng192"), "河城（大） listed")
	check_eq(MapCatalog.list()[0].name, "高台", "name from map.json")
