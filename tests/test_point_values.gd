extends TestCase
## Task 9: points of interest carry a location value from map.json
## ("points"), which control-zone scoring reads (InfluenceFeed.cell_values).

const ROWS: Array[String] = [
	"............",
	".yy......yy.",
	".yy......yy.",
	"............",
	"............",
]


static func _with_specs(specs: Array, radius_m: float = 0.0) -> GameMap:
	var map: GameMap = map_from_rows(ROWS)
	var d: Dictionary = {"version": 3, "points": specs, "pointValueRadiusM": radius_m}
	var parsed: MapConfig = MapConfig.from_dict(d)
	map.config.points = parsed.points
	map.config.point_value_radius_m = parsed.point_value_radius_m
	map.match_points()
	return map


static func _poi_near(map: GameMap, at: Vector2) -> int:
	for i: int in map.pois.size():
		if map.pois[i].center.distance_to(at) < 1.5:
			return i
	return -1


func test_config_reads_points() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 3, "pointValueRadiusM": 100, "points": [
		{"x": 2, "y": 2, "value": 4.0, "name": "橋頭堡", "home": "player"},
		{"x": 10, "y": 2, "value": 1.5},
	]})
	check_eq(c.points.size(), 2, "two specs")
	check_eq(c.points[0].at, Vector2(2, 2), "position in cells")
	check_eq(c.points[0].value, 4.0, "value")
	check_eq(c.points[0].name, "橋頭堡", "name")
	check_eq(c.points[0].home, GameMap.Side.PLAYER, "home side")
	check_eq(c.points[1].home, MapConfig.NO_HOME, "no home by default")
	check_eq(c.point_value_radius_m, 100.0, "radius")
	check(c.errors().is_empty(), "valid: %s" % ", ".join(c.errors()))


func test_config_without_points_has_none() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 3})
	check(c.points.is_empty(), "no specs")
	check_eq(c.point_value_radius_m, 0.0, "no radius")


func test_config_rejects_bad_point() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 3, "points": [{"x": 1, "y": 1, "value": 0}]})
	check(not c.errors().is_empty(), "value 0 is an error")
	c = MapConfig.from_dict({"version": 3, "points": [{"value": 2}]})
	check(not c.errors().is_empty(), "missing position is an error")
	c = MapConfig.from_dict({"version": 3, "points": [{"x": 1, "y": 1, "value": 2, "home": "north"}]})
	check(not c.errors().is_empty(), "unknown home is an error")


func test_specs_match_the_nearest_point() -> void:
	var map: GameMap = _with_specs([
		{"x": 10, "y": 2, "value": 1.5, "name": "east"},
		{"x": 2, "y": 2, "value": 4.0, "name": "west", "home": "enemy"},
	])
	var west: int = _poi_near(map, Vector2(2, 2))
	var east: int = _poi_near(map, Vector2(10, 2))
	check_eq(map.poi_value[west], 4.0, "west value")
	check_eq(map.poi_name[west], "west", "west name")
	check_eq(map.poi_home[west], GameMap.Side.ENEMY, "west home")
	check_eq(map.poi_value[east], 1.5, "east value")
	check_eq(map.unmatched_point_specs, 0, "all matched")


func test_point_without_spec_keeps_default() -> void:
	var map: GameMap = _with_specs([{"x": 2, "y": 2, "value": 4.0}, {"x": 6, "y": 4, "value": 2.0}])
	var east: int = _poi_near(map, Vector2(10, 2))
	check_eq(map.poi_value[east], 0.0, "unset")
	check_eq(map.unmatched_point_specs, 1, "spec far from any point is unmatched")
	var v: PackedFloat32Array = InfluenceFeed.cell_values(map)
	check_eq(v[map.index_of(Vector2i(9, 1))], InfluenceRules.VALUE_POINT, "default point value")
	check_eq(v[map.index_of(Vector2i(1, 1))], 4.0, "spec value on the point")


func test_low_value_point_is_worth_less_than_default() -> void:
	var map: GameMap = _with_specs([{"x": 2, "y": 2, "value": 1.5}])
	var v: PackedFloat32Array = InfluenceFeed.cell_values(map)
	check_eq(v[map.index_of(Vector2i(1, 1))], 1.5, "low value")
	check_eq(v[map.index_of(Vector2i(5, 3))], InfluenceRules.VALUE_BASE, "plain ground")


func test_value_spreads_over_radius() -> void:
	# 40 m on a 20 m map: two cells from the point's centre (2, 2).
	var map: GameMap = _with_specs([{"x": 2, "y": 2, "value": 4.0}], 40.0)
	var v: PackedFloat32Array = InfluenceFeed.cell_values(map)
	check_eq(v[map.index_of(Vector2i(2, 3))], 4.0, "inside the radius")
	check_eq(v[map.index_of(Vector2i(0, 2))], 4.0, "edge cell centre 1.5 cells away")
	check_eq(v[map.index_of(Vector2i(5, 2))], InfluenceRules.VALUE_BASE, "outside the radius")
	var none: GameMap = _with_specs([{"x": 2, "y": 2, "value": 4.0}])
	check_eq(InfluenceFeed.cell_values(none)[none.index_of(Vector2i(2, 3))], InfluenceRules.VALUE_BASE, "no radius: point cells only")
