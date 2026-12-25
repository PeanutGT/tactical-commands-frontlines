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
	check_eq(map.config.version, 3, "map format v3")
	check_eq([map.config.tile_m, map.config.tactical_m, map.config.coarse_m], [30.0, 5.0, 60.0], "grids: drawn at 20 and 40 m, grown 1.5 times")
	check(map.config.explicit_ramps, "explicit ramps")
	check_eq(map.pois.size(), 13, "13 points")
	check_eq(map.hqs.size(), 2, "two HQs")
	for g: CellGroup in map.hqs:
		var west: bool = g.center.x < map.width * 0.1
		var east: bool = g.center.x > map.width * 0.9
		check(west if g.owner == P else east, "HQ %d at its own end" % g.owner)


## Playable cells in column x.
static func _column(map: GameMap, x: int) -> int:
	var n: int = 0
	for y: int in map.height:
		n += map.playable[map.index_of(Vector2i(x, y))]
	return n


static func _narrowest(map: GameMap, x0: int, x1: int) -> Vector2i:
	var best: Vector2i = Vector2i(-1, 1 << 20)
	for x: int in range(x0, x1):
		var n: int = _column(map, x)
		if n < best.y:
			best = Vector2i(x, n)
	return best


## Hourglass: wide at both spawn ends, two narrow necks in the middle (the
## river line and the highland) with a wider field between them.
func test_hegu_hourglass_mask() -> void:
	var map: GameMap = _map()
	check(map.play_area != null, "has a mask")
	var west_end: int = _column(map, 10)
	var east_end: int = _column(map, 373)
	var neck1: Vector2i = _narrowest(map, 120, 176)
	var neck2: Vector2i = _narrowest(map, 208, 264)
	var middle: int = _column(map, 192)
	check(west_end >= 100 and east_end >= 100, "wide ends %d / %d" % [west_end, east_end])
	check(neck1.y <= 60 and neck2.y <= 60, "narrow necks %d at %d, %d at %d" % [neck1.y, neck1.x, neck2.y, neck2.x])
	check(middle >= neck1.y + 20 and middle >= neck2.y + 20, "wider field between the necks (%d)" % middle)
	check(absi(neck1.y - neck2.y) <= 6, "necks about as wide")


## The river: two bridges and one ford, all inside the first neck.
func test_hegu_river_crossings() -> void:
	var map: GameMap = _map()
	check_eq(map.bridges.size(), 2, "two bridges")
	var fords: Array[CellGroup] = MapParser.group_cells(map.terrain, map.width, Terrain.Type.FORD)
	check_eq(fords.size(), 1, "one ford")
	var crossings: Array[CellGroup] = []
	crossings.append_array(map.bridges)
	crossings.append_array(fords)
	for g: CellGroup in crossings:
		check(g.center.x > 130.0 and g.center.x < 166.0, "crossing at x %.0f is on the river line" % g.center.x)
		check(map.is_playable(Vector2i(g.center.floor())), "crossing at %s is in play" % g.center)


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


## Every point has a name and a value: bridgeheads and high ground high, rear
## towns middling, flank points low; five in each half, three in between,
## and both halves worth the same.
func test_hegu_point_values() -> void:
	var map: GameMap = _map()
	check_eq(map.unmatched_point_specs, 0, "every map.json point matches")
	var halves: Array[int] = [0, 0, 0]
	var worth: Array[float] = [0.0, 0.0]
	for i: int in map.pois.size():
		check(map.poi_value[i] > 0.0 and map.poi_name[i] != "", "point %d has a value and a name" % i)
		var h: int = map.poi_home[i]
		halves[2 if h == MapConfig.NO_HOME else h] += 1
		if h != MapConfig.NO_HOME:
			worth[h] += map.poi_value[i]
	check_eq(halves, [5, 5, 3], "points per half (player, enemy, neither)")
	check_eq(worth[P], worth[E], "both halves worth the same")
	var values: Array[float] = []
	for v: float in map.poi_value:
		if not values.has(v):
			values.append(v)
	check(values.size() >= 3, "at least three value tiers (%s)" % str(values))
	check(map.config.point_value_radius_m > 0.0, "values spread round each point")


## Each side starts with its rear depot village and main town.
func test_hegu_start_points() -> void:
	var sim: Simulation = Simulation.new(_map(), 1)
	check_eq(sim.points_held(P), 4, "player starts with 4")
	check_eq(sim.points_held(E), 4, "enemy starts with 4")
	for i: int in sim.map.pois.size():
		var own: int = sim.points.owner[i]
		if own == P:
			check(sim.map.pois[i].center.x < 120.0, "player start point %d in its rear" % i)
		elif own == E:
			check(sim.map.pois[i].center.x > 264.0, "enemy start point %d in its rear" % i)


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
	check(map.cover_objects.size() >= 300, "cover objects (%d)" % map.cover_objects.size())
	var kinds: Array[int] = []
	kinds.resize(CoverObject.Kind.size())
	for o: CoverObject in map.cover_objects:
		kinds[o.kind] += 1
		check(map.is_playable_m(o.pos), "cover object at %s in play" % o.pos)
	for k: int in kinds.size():
		check(kinds[k] > 0, "has %s" % CoverObject.KEYS[k])


## Not a mirror image, but even: walking and supply distances from each
## home to its own half, the other half and the points in between differ by
## no more than 10% (MapBalance, tools/check_balance.gd).
func test_hegu_is_balanced() -> void:
	var s: MapBalance.Summary = MapBalance.summarize(MapBalance.rows(_map()))
	check_eq(s.unreached, 0, "every point reachable on foot")
	for key: String in ["own_walk", "enemy_walk", "neutral_walk", "own_supply", "enemy_supply", "neutral_supply"]:
		var pair: Array[float] = s.get(key)
		check(absf(s.gap(pair)) <= 0.1, "%s gap %.1f%% (%.0f / %.0f m)" % [key, s.gap(pair) * 100.0, pair[P], pair[E]])


## Cover within 10 m (as drawn) of over a third of the ground where the fighting happens
## (villages, banks, woods): Peanut chose clean grass over more of it. Open
## killing ground is left in front of the highland.
func test_hegu_has_cover_but_open_killing_zones() -> void:
	var map: GameMap = _map()
	var shares: PackedFloat32Array = MapBalance.cover_shares(map,
		[Vector2i(40, 135), Vector2i(135, 165), Vector2i(260, 344), Vector2i(200, 218)], 10.0 * map.config.size_scale)
	check(shares[0] >= 0.35, "west bank belt %.0f%% within 10 m" % (shares[0] * 100.0))
	check(shares[1] >= 0.35, "river belt %.0f%% within 10 m" % (shares[1] * 100.0))
	check(shares[2] >= 0.35, "east bank belt %.0f%% within 10 m" % (shares[2] * 100.0))
	check(shares[3] <= 0.3, "field below the highland stays open (%.0f%%)" % (shares[3] * 100.0))


## Blowing the main bridge does not cut the player off from the far bank:
## the longer north road and its bridge still carry supply there.
func test_hegu_side_road_survives_main_bridge() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu")
	var main: CellGroup = map.bridges[0]
	for g: CellGroup in map.bridges:
		if absf(g.center.y - 64.0) < absf(main.center.y - 64.0):
			main = g
	var far: Vector2i = Vector2i(164, 64)
	var whole: CostMap = CostMap.new(map)
	var before: float = MapBalance.supply_table(whole, MapBalance.home_cells(map, P))[whole.index_of_cell(far)]
	for c: Vector2i in main.cells:
		map.terrain[map.index_of(c)] = Terrain.Type.WATER
	var costs: CostMap = CostMap.new(map)
	var after: float = MapBalance.supply_table(costs, MapBalance.home_cells(map, P))[costs.index_of_cell(far)]
	check(after > before, "longer without the main bridge (%.0f > %.0f)" % [after, before])
	check(after < before * 1.6, "but not cut off (%.0f vs %.0f)" % [after, before])


func test_smooth_pan_eases_in_and_stops() -> void:
	var v: Vector2 = CameraMath.smooth_pan(Vector2.ZERO, Vector2(800, 0), 1.0 / 60.0)
	check(v.x > 0.0 and v.x < 800.0, "starts below full speed")
	for i: int in 60:
		v = CameraMath.smooth_pan(v, Vector2(800, 0), 1.0 / 60.0)
	check(absf(v.x - 800.0) < 1.0, "reaches full speed within a second")
	for i: int in 60:
		v = CameraMath.smooth_pan(v, Vector2.ZERO, 1.0 / 60.0)
	check_eq(v, Vector2.ZERO, "settles to a stop")
