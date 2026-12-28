extends TestCase
## Map format version 2 (works.png, size from the PNG), the 192² 河城 and
## changing the ground while a match runs.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

static var _big: GameMap


static func _hecheng192() -> GameMap:
	if _big == null:
		_big = MapLoader.load_map("res://maps/hecheng192")
	return _big


func test_v1_config_has_no_works_file() -> void:
	var c: MapConfig = MapConfig.from_dict({"id": "old", "size": {"w": 4, "h": 3}})
	check_eq(c.version, 1, "no version key = 1")
	check_eq(c.works_file, "", "v1 never reads works")
	check_eq(c.size, Vector2i(4, 3), "size kept")


func test_v2_config_defaults_works_png() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 2, "id": "new"})
	check_eq(c.version, 2, "version")
	check_eq(c.works_file, "works.png", "default works file")
	check_eq(c.size, Vector2i.ZERO, "size left to the PNG")


func test_v1_map_loads_with_empty_works() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hecheng")
	check_eq(map.config.version, 1, "hecheng is v1")
	check_eq(Vector2i(map.width, map.height), Vector2i(128, 128), "old size")
	check_eq(map.works.size(), 128 * 128, "works grid")
	check_eq(map.works_hp.size(), 128 * 128, "works hp grid")
	check(_only_hq_works(map), "no works but those of the HQs")


func test_v2_map_without_works_png() -> void:
	var map: GameMap = _hecheng192()
	check(map != null, "hecheng192 loads")
	check_eq(map.config.version, 2, "v2")
	check_eq(Vector2i(map.width, map.height), Vector2i(192, 192), "size from the PNG")
	check_eq(map.config.size, Vector2i(192, 192), "config size filled in")
	check_eq(map.unknown_colors.size(), 0, "unknown colours")
	check(_only_hq_works(map), "works.png absent: no works but those of the HQs")


## Whether every trench or wire of `map` lies in front of an HQ (HqDefence).
func _only_hq_works(map: GameMap) -> bool:
	for i: int in map.works.size():
		if map.works[i] == Works.Type.NONE:
			continue
		var at: Vector2 = Vector2(i % map.width, i / map.width)
		if not map.hq_sites.any(func(s: HqSite) -> bool: return s.center.distance_to(at) < 25.0):
			return false
	return true


func test_v2_map_with_works_png() -> void:
	var map: GameMap = MapLoader.load_map("res://tests/maps/works_v2")
	check(map != null, "fixture loads")
	check_eq(Vector2i(map.width, map.height), Vector2i(8, 6), "size from the PNG")
	check_eq(map.works_at(Vector2i(3, 2)), Works.Type.TRENCH, "brown = trench")
	check_eq(map.works_at(Vector2i(4, 2)), Works.Type.WIRE, "white = wire")
	check_eq(map.works_at(Vector2i(3, 3)), Works.Type.MG_NEST, "orange = MG nest")
	check_eq(map.works_at(Vector2i(4, 3)), Works.Type.OBS_POST, "purple = observation post")
	check_eq(map.works_at(Vector2i(4, 4)), Works.Type.NONE, "black = none")
	check_eq(map.works_at(Vector2i(0, 0)), Works.Type.NONE, "transparent = none")
	check_eq(map.works_hp[map.index_of(Vector2i(3, 2))], Works.START_HP[Works.Type.TRENCH], "trench hp")
	check_eq(map.works_hp[map.index_of(Vector2i(0, 0))], 0, "no works, no hp")
	check_eq(map.works.count(Works.Type.NONE), 8 * 6 - 4, "four works")


func test_size_from_png_when_json_has_none() -> void:
	var rgba: PackedByteArray = rgba_from_rows(["..", ".."] as Array[String], {".": Terrain.RGB[Terrain.Type.PLAIN]})
	check(GameMap.build(MapConfig.new(), rgba, 2, 2) != null, "no size: the PNG decides")


func test_hecheng192_layout() -> void:
	var map: GameMap = _hecheng192()
	check_eq(map.pois.size(), 11, "11 points")
	check_eq(map.hqs.size(), 2, "two HQs")
	check_eq(map.bridges.size(), 4, "four bridges")
	check(map.player_spawn != null and map.enemy_spawn != null, "both spawn zones")
	var owners: Array[int] = []
	for h: CellGroup in map.hqs:
		owners.append(h.owner)
	owners.sort()
	check_eq(owners, [P, E], "one HQ per side")


func test_hecheng192_start_points() -> void:
	var sim: Simulation = Simulation.new(_hecheng192(), 1)
	check_eq(sim.points_held(P), 4, "player starts with 4")
	check_eq(sim.points_held(E), 4, "enemy starts with 4")
	check_eq(sim.poi_owner.count(CellGroup.NO_OWNER), 3, "3 neutral")
	var mine: Array[float] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == P:
			mine.append(sim.map.elevation_at(Vector2i(sim.map.pois[i].center.floor())))
	mine.sort()
	check_eq(mine, [0.0, 1.0, 1.0, 3.0] as Array[float], "player: the square, the high ground and two nearer neutral points")


## Every point can be reached on foot and by vehicle from each spawn zone.
func test_hecheng192_points_reachable() -> void:
	var map: GameMap = _hecheng192()
	var pf: Pathfinder = Pathfinder.new(map)
	for zone: CellGroup in [map.player_spawn, map.enemy_spawn]:
		for vehicle: bool in [false, true]:
			var from: Vector2i = passable_near(map, Vector2i(zone.center.floor()), vehicle)
			for p: CellGroup in map.pois:
				var to: Vector2i = passable_near(map, Vector2i(p.center.floor()), vehicle)
				var path: Array[Vector2i] = pf.find_path(from, to, vehicle)
				check(not path.is_empty() and path[path.size() - 1] == to,
					"point %d from %s vehicle=%s" % [p.id, from, vehicle])


func test_hecheng192_river_crossings() -> void:
	var map: GameMap = _hecheng192()
	var pf: Pathfinder = Pathfinder.new(map)
	var west: Vector2i = passable_near(map, Vector2i(40, 96), true)
	var east: Vector2i = passable_near(map, Vector2i(150, 96), true)
	var path: Array[Vector2i] = pf.find_path(west, east, true)
	check(not path.is_empty() and path[path.size() - 1] == east, "vehicles cross the river")
	var on_bridge: bool = false
	for c: Vector2i in path:
		on_bridge = on_bridge or map.terrain_at(c) == Terrain.Type.BRIDGE
	check(on_bridge, "vehicles cross on a bridge")


func test_change_cells_reroutes_paths() -> void:
	var rows: Array[String] = [
		"#####",
		".....",
		"#####",
	]
	var sim: Simulation = Simulation.new(map_from_rows(rows), 1)
	check_eq(sim.find_path(Vector2i(0, 1), Vector2i(4, 1), false).size(), 4, "corridor open")
	var rev: int = sim.map_revision
	sim.change_cells([Vector2i(2, 1)] as Array[Vector2i], Terrain.Type.WATER)
	check_eq(sim.map.terrain_at(Vector2i(2, 1)), Terrain.Type.WATER, "terrain changed")
	check(sim.map_revision > rev, "view told to redraw")
	var blocked: Array[Vector2i] = sim.find_path(Vector2i(0, 1), Vector2i(4, 1), false)
	check(not blocked.has(Vector2i(2, 1)) and not blocked.has(Vector2i(4, 1)), "water cuts the corridor")
	sim.change_cells([Vector2i(2, 1)] as Array[Vector2i], Terrain.Type.ROAD)
	check_eq(sim.find_path(Vector2i(0, 1), Vector2i(4, 1), false).size(), 4, "open again")


func test_change_cells_sets_works() -> void:
	var sim: Simulation = Simulation.new(map_from_rows([".....", "....."] as Array[String]), 1)
	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(9, 9)]
	sim.change_cells(cells, Simulation.KEEP, Works.Type.TRENCH)
	check_eq(sim.map.works_at(Vector2i(1, 0)), Works.Type.TRENCH, "trench dug")
	check_eq(sim.map.works_hp[sim.map.index_of(Vector2i(2, 0))], Works.START_HP[Works.Type.TRENCH], "new works at full hp")
	check_eq(sim.map.terrain_at(Vector2i(1, 0)), Terrain.Type.PLAIN, "terrain kept")
	sim.change_cells([Vector2i(1, 0)] as Array[Vector2i], Simulation.KEEP, Simulation.KEEP, 7)
	check_eq(sim.map.works_hp[sim.map.index_of(Vector2i(1, 0))], 7, "hp alone")
	check_eq(sim.map.works_at(Vector2i(1, 0)), Works.Type.TRENCH, "works kept")


## A building put up between a unit and its target hides the target, even
## though what the unit's cell sees was cached before.
func test_change_cells_refreshes_cached_sight() -> void:
	var sim: Simulation = Simulation.new(map_from_rows([
		"..........",
		"..........",
		"..........",
	] as Array[String]), 5)
	sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	sim.step()
	check(sim.vision.cell_visible(P, Vector2i(7, 1)), "open ground: seen")
	check(sim.vision.cached_views() > 0, "view cached")
	sim.change_cells([Vector2i(4, 0), Vector2i(4, 1), Vector2i(4, 2)] as Array[Vector2i], Terrain.Type.BUILDING)
	for i: int in Simulation.VISION_TICKS:
		sim.step()
	check(not sim.vision.cell_visible(P, Vector2i(7, 1)), "behind the new building: hidden")
	check(sim.vision.cell_visible(P, Vector2i(4, 1)), "the building itself is seen")


func test_invalidate_drops_only_views_in_reach() -> void:
	var map: GameMap = map_from_rows([
		"........................................",
		"........................................",
	] as Array[String])
	var sim: Simulation = Simulation.new(map, 5)
	sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	sim.spawn(UnitType.infantry(), P, Vector2i(38, 1))
	sim.step()
	check_eq(sim.vision.cached_views(), 2, "two views")
	sim.vision.invalidate([Vector2i(2, 0)] as Array[Vector2i])
	check_eq(sim.vision.cached_views(), 1, "only the near one dropped")
