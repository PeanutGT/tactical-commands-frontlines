extends TestCase
## 河谷, the remake (maps/hegu288): real country below the Edertal dam
## (tools/real_map/make_hegu288.py). Checked is that it plays, and that its
## mountains stop men, sight and bullets.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

static var _valley: GameMap


static func _map() -> GameMap:
	if _valley == null:
		_valley = MapLoader.load_map("res://maps/hegu288")
	return _valley


func test_layout() -> void:
	var map: GameMap = _map()
	check_eq(map.config.errors().size(), 0, "map.json")
	check_eq(Vector2i(map.width, map.height), Vector2i(288, 288), "size")
	check_eq(map.pois.size(), 15, "15 points")
	check_eq(map.hqs.size(), 2, "two HQs")
	check(map.bridges.size() >= 6, "bridges (%d)" % map.bridges.size())
	var fords: int = 0
	for t: int in map.terrain:
		fords += 1 if t == Terrain.Type.FORD else 0
	check(fords > 60, "fords (%d cells)" % fords)


func test_all_that_matters_lies_in_the_zone() -> void:
	var map: GameMap = _map()
	var out: int = 0
	for group: Array[CellGroup] in [map.pois, map.hqs]:
		for g: CellGroup in group:
			for c: Vector2i in g.cells:
				out += 0 if map.is_playable(c) else 1
	check_eq(out, 0, "cells of points and HQs out of play")
	check(not map.is_playable(Vector2i(10, 10)) and not map.is_playable(Vector2i(60, 280)), "both far corners are out of play")


func test_every_named_building_stands() -> void:
	var map: GameMap = _map()
	var live: Scenery = Scenery.new(map)
	var kinds: BuildingKinds = BuildingKinds.new(map, live.buildings)
	var found: int = 0
	for k: int in live.buildings.size():
		var at: Vector2i = live.buildings[k].rect.position
		if map.config.building_models.has(at):
			found += 1
			check_eq(kinds.models[k], map.config.building_models[at], "at %s" % at)
	check_eq(found, map.config.building_models.size(), "each on its own plot")
	var land: int = 0
	for p: MapConfig.Prop in map.config.props:
		var wet: bool = map.terrain_at(Vector2i(p.at.floor())) == Terrain.Type.WATER
		check(wet != p.on_land, "%s at %s" % [p.model, p.at])
		land += int(p.on_land)
	check(land >= 8, "%d gardens, tracks and lamps" % land)


func test_roads_are_drawn_where_they_can_be_driven() -> void:
	var map: GameMap = _map()
	var off: int = 0
	var all: int = 0
	for way: MapConfig.Way in map.config.ways:
		for k: int in way.line.size() - 1:
			var c: Vector2i = Vector2i(((way.line[k] + way.line[k + 1]) * 0.5).floor())
			if map.in_bounds(c) and map.is_playable(c):
				all += 1
				off += 1 if map.terrain_at(c) in [Terrain.Type.WATER, Terrain.Type.BUILDING, Terrain.Type.FOREST, Terrain.Type.PLAIN] else 0
	check(all > 500, "stretches in play (%d)" % all)
	check(off <= all / 50, "stretches off the road cells: %d of %d" % [off, all])


func test_is_balanced() -> void:
	var s: MapBalance.Summary = MapBalance.summarize(MapBalance.rows(_map()))
	check_eq(s.unreached, 0, "every point reachable on foot")
	check(absf(s.own_value[P] - s.own_value[E]) <= 1.0, "value of each half (%.1f / %.1f)" % [s.own_value[P], s.own_value[E]])
	for key: String in ["own_walk", "enemy_walk", "neutral_walk", "own_supply", "enemy_supply", "neutral_supply"]:
		var pair: Array[float] = s.get(key)
		check(absf(s.gap(pair)) <= 0.22, "%s gap %.1f%% (%.0f / %.0f m)" % [key, s.gap(pair) * 100.0, pair[P], pair[E]])


## The houses leave lanes wide enough: vehicles get to every point and HQ.
func test_vehicles_reach_every_point() -> void:
	var map: GameMap = _map()
	var paths: Pathfinder = Pathfinder.new(map)
	for hq: CellGroup in map.hqs:
		var from: Vector2i = paths.reachable_near(Vector2i(191, 196), hq.cells[0], true)
		check(from.distance_to(hq.cells[0]) <= 6.0, "HQ by vehicle (%s)" % from)
		for p: CellGroup in map.pois:
			var way: Array[Vector2i] = paths.find_path(from, p.cells[0], true)
			check(not way.is_empty() and p.cells.has(way[-1]), "%s from %s by vehicle" % [p.cells[0], from])


## Nobody is shut in: every open cell of the brick town joins its streets.
func test_every_courtyard_has_a_way_in() -> void:
	var map: GameMap = _map()
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(map.terrain.size())
	var queue: Array[Vector2i] = [Vector2i(191, 196)]
	seen[map.index_of(queue[0])] = 1
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if not map.in_bounds(n) or seen[map.index_of(n)] == 1 or map.terrain_at(n) in [Terrain.Type.BUILDING, Terrain.Type.WATER]:
				continue
			seen[map.index_of(n)] = 1
			queue.append(n)
	var shut: int = 0
	for i: int in map.paving.size():
		if map.paving[i] == GameMap.Paving.BRICK and map.terrain[i] != Terrain.Type.BUILDING and seen[i] == 0:
			shut += 1
	check_eq(shut, 0, "cells shut in by houses")


func test_mountains_are_closed() -> void:
	var map: GameMap = _map()
	var n: int = 0
	var open: int = 0
	for i: int in map.mountain.size():
		if map.mountain[i] == 1:
			n += 1
			open += map.playable[i]
			if map.top_level(i) != GameMap.MOUNTAIN_LEVEL:
				open += 1
	check(n > 5000, "mountain cells (%d)" % n)
	check_eq(open, 0, "none of them in play or low")


## A ridge between the shore road and the north village hides one from the other.
func test_nobody_sees_through_a_mountain() -> void:
	var map: GameMap = _map()
	var world: SoldierWorld = SoldierWorld.new(map, 1)
	var shore: Vector2i = Vector2i(10, 183)
	var village: Vector2i = Vector2i(123, 170)
	check(map.is_playable(shore) and map.is_playable(village), "both ends in play")
	check(not world._trace(shore, village), "mountain between")
	# The mountain hides more than its bare ground would.
	var ridge: PackedByteArray = map.mountain
	var hidden: int = 0
	for y: int in range(140, 180, 4):
		var from: Vector2i = Vector2i(56, y)
		var to: Vector2i = Vector2i(96, y)
		var with: bool = world._trace(from, to)
		map.mountain = PackedByteArray()
		var without: bool = world._trace(from, to)
		map.mountain = ridge
		check(without or not with, "never opens a view")
		hidden += int(not with)
	check_eq(hidden, 10, "no view across")


func test_mountains_stand_above_the_ground_in_play() -> void:
	var map: GameMap = _map()
	var field: HeightField = HeightField.new(map)
	var top: float = 0.0
	for i: int in map.mountain.size():
		if map.mountain[i] == 1:
			top = maxf(top, field.ground_at(Vector2(i % map.width, i / map.width) + Vector2(0.5, 0.5)))
	check(top > 4.0, "highest %.1f" % top)
	check(top <= field.max_height(), "within max_height")


## The track from the east bank town meets a bridge, not a ford: vehicles cross,
## and lose the way once it is blown and have it back once it is rebuilt.
func test_vehicles_cross_south_of_the_east_bank_town() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu288")
	var sim: Simulation = Simulation.new(map, 1)
	var town: Vector2i = Vector2i(259, 184)
	var island: Vector2i = Vector2i(253, 191)
	var bridge: int = sim.bridges.at(Vector2i(256, 190))
	check(bridge >= 0, "a bridge")
	var metres: Array[float] = []
	for state: int in 3:
		if state == 1:
			sim.bridges.set_broken(bridge)
		elif state == 2:
			sim.bridges.rebuild(bridge)
		var way: Array[Vector2i] = Pathfinder.new(map).find_path(town, island, true)
		metres.append(MapBalance.path_metres(town, way) if not way.is_empty() and way[-1] == island else INF)
	check(metres[0] < 14.0, "straight over (%.1f cells)" % metres[0])
	check(metres[1] > 50.0, "a long way round when blown (%.1f cells)" % metres[1])
	check_eq(metres[2], metres[0], "rebuilt")
