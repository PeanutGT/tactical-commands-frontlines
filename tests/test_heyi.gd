extends TestCase
## 合議城 (maps/heyi): real country (tools/real_map) with a battle zone drawn
## across it. Checked is that it plays, and that the fort can only be entered
## by its three gates.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const FORT: Vector2i = Vector2i(133, 121)
## From the middle of the fort to the outside of its walls, in cells.
const HALF: int = 10

static var _heyi: GameMap


static func _map() -> GameMap:
	if _heyi == null:
		_heyi = MapLoader.load_map("res://maps/heyi")
	return _heyi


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
	check(not map.is_playable(Vector2i(10, 10)) and not map.is_playable(Vector2i(280, 200)), "both far corners are out of play")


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
	check(land >= 25, "%d gardens, tracks and lamps" % land)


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


func test_the_fort_has_three_ways_in() -> void:
	var map: GameMap = _map()
	var ways: Dictionary[String, int] = {"north": 0, "east": 0, "south": 0, "west": 0}
	for u: int in range(-HALF, HALF + 1):
		for side: Array in [["north", Vector2i(u, -HALF)], ["east", Vector2i(HALF, u)], ["south", Vector2i(u, HALF)], ["west", Vector2i(-HALF, u)]]:
			if map.terrain_at(FORT + side[1]) != Terrain.Type.BUILDING:
				ways[side[0]] += 1
	check_eq(ways, {"north": 3, "east": 0, "south": 3, "west": 3} as Dictionary[String, int], "open cells in each wall")


func test_is_balanced() -> void:
	var s: MapBalance.Summary = MapBalance.summarize(MapBalance.rows(_map()))
	check_eq(s.unreached, 0, "every point reachable on foot")
	check(absf(s.own_value[P] - s.own_value[E]) <= 1.0, "value of each half (%.1f / %.1f)" % [s.own_value[P], s.own_value[E]])
	for key: String in ["own_walk", "enemy_walk", "neutral_walk", "own_supply", "enemy_supply", "neutral_supply"]:
		var pair: Array[float] = s.get(key)
		check(absf(s.gap(pair)) <= 0.1, "%s gap %.1f%% (%.0f / %.0f m)" % [key, s.gap(pair) * 100.0, pair[P], pair[E]])


func test_turns_and_props_are_read() -> void:
	var c: MapConfig = MapConfig.from_dict({"buildings": [{"x": 3, "y": 4, "model": "gate_b", "turn": 5}, {"x": 9, "y": 9, "model": "b11_a"}],
		"props": [{"x": 2.5, "y": 6, "model": "weir_p", "rot": 30, "length": 5}, {"x": 1, "y": 1, "model": "weir_p", "length": 0}, {"x": 2, "y": 2, "model": "garden_p", "land": true}]})
	check_eq(c.building_turns, {Vector2i(3, 4): 1.0} as Dictionary[Vector2i, float], "turns")
	check_eq(c.props.size(), 2, "good props")
	check(c.props[1].on_land and c.props[1].length == 0.0 and not c.props[0].on_land, "one on land, as large as drawn")
	check_eq(c.errors().size(), 1, "the bad one is named")


func test_lots_and_paving_are_read() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 3, "files": {"paving": "p.png"}, "lots": [[2, 3, 3, 2, 1.1, "terrace1_b"], [5, 3, 2, 1], [1, 1, 0, 2]]})
	check_eq(c.paving_file, "p.png", "paving")
	check_eq(c.lots, [Rect2i(2, 3, 3, 2), Rect2i(5, 3, 2, 1)] as Array[Rect2i], "good lots")
	check_eq(c.building_models, {Vector2i(2, 3): "terrace1_b"} as Dictionary[Vector2i, String], "models")
	check(absf(c.building_turns[Vector2i(2, 3)] - 1.1) < 0.001 and c.building_turns.size() == 1, "turns")
	check_eq(c.errors().size(), 1, "the bad one is named")


func test_the_old_town_stands_as_laid_out() -> void:
	var map: GameMap = _map()
	var live: Scenery = Scenery.new(map)
	var standing: Dictionary[Rect2i, bool] = {}
	for b: Scenery.Building in live.buildings:
		standing[b.rect] = true
	var missing: int = 0
	var beside: int = 0
	var town: Array[Rect2i] = map.config.lots.filter(func(r: Rect2i) -> bool: return map.paving[map.index_of(r.position)] == GameMap.Paving.BRICK)
	for r: Rect2i in map.config.lots:
		missing += 0 if standing.has(r) else 1
	for r: Rect2i in town:
		for o: Rect2i in town:
			if o != r and o.grow(1).intersection(r).get_area() >= 1:
				beside += 1
				break
		for y: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				if map.paving[y * map.width + x] != GameMap.Paving.BRICK:
					missing += 1
	check(town.size() > 150, "houses (%d)" % town.size())
	check_eq(missing, 0, "lots without their house, or house cells not on brick")
	check(beside > town.size() * 7 / 10, "houses in a row (%d)" % beside)


## The houses leave lanes wide enough: vehicles get to every point and HQ.
func test_vehicles_reach_every_point() -> void:
	var map: GameMap = _map()
	var paths: Pathfinder = Pathfinder.new(map)
	for hq: CellGroup in map.hqs:
		var from: Vector2i = paths.reachable_near(Vector2i(129, 201), hq.cells[0], true)
		check(from.distance_to(hq.cells[0]) <= 6.0, "HQ by vehicle (%s)" % from)
		for p: CellGroup in map.pois:
			var way: Array[Vector2i] = paths.find_path(from, p.cells[0], true)
			check(not way.is_empty() and p.cells.has(way[-1]), "%s from %s by vehicle" % [p.cells[0], from])


## Nobody is shut in: every open cell of the brick town joins its streets.
func test_every_courtyard_has_a_way_in() -> void:
	var map: GameMap = _map()
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(map.terrain.size())
	var queue: Array[Vector2i] = [Vector2i(129, 201)]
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
