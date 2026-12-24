extends TestCase
## 河灣 (maps/hewan): real country (tools/real_map), so what is checked is
## that it still plays: both sides have a home, every point can be reached,
## the river has crossings, and neither side is much nearer to the prizes.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

static var _hewan: GameMap


static func _map() -> GameMap:
	if _hewan == null:
		_hewan = MapLoader.load_map("res://maps/hewan")
	return _hewan


func test_layout() -> void:
	var map: GameMap = _map()
	check_eq(Vector2i(map.width, map.height), Vector2i(384, 128), "size")
	check_eq(map.pois.size(), 14, "14 points")
	check_eq(map.hqs.size(), 2, "two HQs")
	check(map.bridges.size() >= 4, "bridges (%d)" % map.bridges.size())
	for g: CellGroup in map.hqs:
		check(g.center.x < map.width * 0.1 if g.owner == P else g.center.x > map.width * 0.9, "HQ %d at its own end" % g.owner)
	var count: PackedInt32Array = PackedInt32Array()
	count.resize(Terrain.Type.size())
	for t: int in map.terrain:
		count[t] += 1
	check(count[Terrain.Type.BUILDING] > 1500, "town (%d cells)" % count[Terrain.Type.BUILDING])
	check(count[Terrain.Type.FOREST] > 5000, "woods (%d cells)" % count[Terrain.Type.FOREST])
	check(count[Terrain.Type.FORD] > 5, "a ford (%d cells)" % count[Terrain.Type.FORD])


func test_cover_objects_stand_on_open_ground() -> void:
	var map: GameMap = _map()
	check(map.cover_objects.size() > 5000, "cover objects (%d)" % map.cover_objects.size())
	var bad: int = 0
	for o: CoverObject in map.cover_objects:
		var t: int = map.terrain_at(map.cell_of_m(o.pos))
		if t in [Terrain.Type.WATER, Terrain.Type.BUILDING, Terrain.Type.BRIDGE, Terrain.Type.HQ]:
			bad += 1
	check_eq(bad, 0, "objects in water or houses")


func test_is_balanced() -> void:
	var s: MapBalance.Summary = MapBalance.summarize(MapBalance.rows(_map()))
	check_eq(s.unreached, 0, "every point reachable on foot")
	check(absf(s.own_value[P] - s.own_value[E]) <= 1.0, "value of each half (%.1f / %.1f)" % [s.own_value[P], s.own_value[E]])
	for key: String in ["own_walk", "enemy_walk", "neutral_walk", "own_supply", "enemy_supply", "neutral_supply"]:
		var pair: Array[float] = s.get(key)
		check(absf(s.gap(pair)) <= 0.1, "%s gap %.1f%% (%.0f / %.0f m)" % [key, s.gap(pair) * 100.0, pair[P], pair[E]])
