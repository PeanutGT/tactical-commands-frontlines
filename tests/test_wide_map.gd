extends TestCase
## Phase 2: the wide 河谷 map and the camera helpers for long fronts.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

static var _hegu: GameMap


static func _map() -> GameMap:
	if _hegu == null:
		_hegu = MapLoader.load_map("res://maps/hegu")
	return _hegu


func test_hegu_layout() -> void:
	var map: GameMap = _map()
	check_eq(Vector2i(map.width, map.height), Vector2i(384, 128), "size")
	check(map.config.explicit_ramps, "explicit ramps")
	check_eq(map.pois.size(), 13, "13 points: six a side and the bridge town")
	check_eq(map.hqs.size(), 2, "two HQs")
	for g: CellGroup in map.hqs:
		var west: bool = g.center.x < map.width * 0.1
		var east: bool = g.center.x > map.width * 0.9
		check(west if g.owner == P else east, "HQ %d at its own end" % g.owner)
	var centre: int = 0
	for p: CellGroup in map.pois:
		if p.center.distance_to(Vector2(192, 64)) < 2.0:
			centre += 1
	check_eq(centre, 1, "one point at the centre")


## Every cell matches its 180-degree image (spawn zones swap sides).
func test_hegu_is_point_symmetric() -> void:
	var map: GameMap = _map()
	var bad: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var a: Vector2i = Vector2i(x, y)
			var b: Vector2i = Vector2i(map.width - 1 - x, map.height - 1 - y)
			var ta: int = map.terrain_at(a)
			var tb: int = map.terrain_at(b)
			var spawns: bool = ta in [Terrain.Type.PLAYER_SPAWN, Terrain.Type.ENEMY_SPAWN] and tb in [Terrain.Type.PLAYER_SPAWN, Terrain.Type.ENEMY_SPAWN]
			if (ta != tb and not spawns) or map.elevation_at(a) != map.elevation_at(b) or map.works[map.index_of(a)] != map.works[map.index_of(b)]:
				bad += 1
	check_eq(bad, 0, "asymmetric cells")


func test_hegu_points_reachable() -> void:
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


## Each side starts with its rear village and pass town; the rest of the
## front has to be taken line by line.
func test_hegu_start_points() -> void:
	var sim: Simulation = Simulation.new(_map(), 1)
	check_eq(sim.points_held(P), 2, "player starts with 2")
	check_eq(sim.points_held(E), 2, "enemy starts with 2")
	for i: int in sim.map.pois.size():
		var own: int = sim.points.owner[i]
		if own == P:
			check(sim.map.pois[i].center.x < 120.0, "player start point %d behind the ridges" % i)
		elif own == E:
			check(sim.map.pois[i].center.x > 264.0, "enemy start point %d behind the ridges" % i)


func test_hegu_has_cover_and_works() -> void:
	var map: GameMap = _map()
	var forest: int = 0
	var buildings: int = 0
	var trench: int = 0
	for i: int in map.terrain.size():
		match map.terrain[i]:
			Terrain.Type.FOREST:
				forest += 1
			Terrain.Type.BUILDING:
				buildings += 1
		if map.works[i] == Works.Type.TRENCH:
			trench += 1
	check(forest > 2000, "woods and hedgerows (%d cells)" % forest)
	check(buildings > 150, "villages (%d cells)" % buildings)
	check(trench > 40, "old trench lines (%d cells)" % trench)


func test_smooth_pan_eases_in_and_stops() -> void:
	var v: Vector2 = CameraMath.smooth_pan(Vector2.ZERO, Vector2(800, 0), 1.0 / 60.0)
	check(v.x > 0.0 and v.x < 800.0, "starts below full speed")
	for i: int in 60:
		v = CameraMath.smooth_pan(v, Vector2(800, 0), 1.0 / 60.0)
	check(absf(v.x - 800.0) < 1.0, "reaches full speed within a second")
	for i: int in 60:
		v = CameraMath.smooth_pan(v, Vector2.ZERO, 1.0 / 60.0)
	check_eq(v, Vector2.ZERO, "settles to a stop")
