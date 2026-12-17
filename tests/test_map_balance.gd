extends TestCase
## Task 9: the balance check behind tools/check_balance.gd — walking and
## supply distance from each side's home to every point (MapBalance).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

## Mirror image along x: the point sits half-way between the two homes.
const EVEN: Array[String] = [
	"pp..........ee",
	"ph....yy....he",
	"pp....yy....ee",
	"pp..........ee",
]
## The same, with a road from the player's home to the point.
const ROAD: Array[String] = [
	"pprrrrrr....ee",
	"ph....yy....he",
	"pp....yy....ee",
	"pp..........ee",
]


func test_even_map_gives_equal_distances() -> void:
	var map: GameMap = map_from_rows(EVEN)
	var rows: Array[MapBalance.Row] = MapBalance.rows(map)
	check_eq(rows.size(), 1, "one point")
	var r: MapBalance.Row = rows[0]
	check(r.reached[P] and r.reached[E], "both sides reach it")
	check(r.walk_m[P] > 0.0, "walk is above 0 (%.1f)" % r.walk_m[P])
	check(absf(r.walk_m[P] - r.walk_m[E]) < 0.01, "equal walk %.1f / %.1f" % [r.walk_m[P], r.walk_m[E]])
	check(absf(r.supply_m[P] - r.supply_m[E]) < 0.01, "equal supply distance %.1f / %.1f" % [r.supply_m[P], r.supply_m[E]])


func test_walk_counts_metres_along_the_path() -> void:
	var map: GameMap = map_from_rows(EVEN)
	var r: MapBalance.Row = MapBalance.rows(map)[0]
	# Spawn zone centre (0, 2) to the point's near edge (6, 2): six steps of
	# 20 m.
	check(absf(r.walk_m[P] - 120.0) < 0.01, "walk %.2f m" % r.walk_m[P])


func test_road_shortens_supply_distance() -> void:
	var map: GameMap = map_from_rows(ROAD)
	var r: MapBalance.Row = MapBalance.rows(map)[0]
	check(r.supply_m[P] < r.supply_m[E], "road side %.1f < plain side %.1f" % [r.supply_m[P], r.supply_m[E]])


func test_cut_off_point_is_not_reached() -> void:
	var map: GameMap = map_from_rows([
		"pp....~.....ee",
		"ph....~yy...he",
		"pp....~yy...ee",
		"pp....~.....ee",
	])
	var r: MapBalance.Row = MapBalance.rows(map)[0]
	check(not r.reached[P], "player cannot walk across the river")
	check(r.reached[E], "enemy can")
	check(r.supply_m[P] > r.supply_m[E], "supply across the river costs more")


func test_summary_compares_sides() -> void:
	var map: GameMap = map_from_rows(EVEN)
	var spec: MapConfig = MapConfig.from_dict({"version": 3, "points": [{"x": 7, "y": 2, "value": 3.0, "home": "none"}]})
	map.config.points = spec.points
	map.match_points()
	var s: MapBalance.Summary = MapBalance.summarize(MapBalance.rows(map))
	check(absf(s.neutral_walk[P] - s.neutral_walk[E]) < 0.01, "neutral walk equal")
	check(absf(s.gap(s.neutral_walk)) < 0.001, "gap 0 (%.3f)" % s.gap(s.neutral_walk))
	check_eq(s.own_walk[P], 0.0, "no own points")


## A wood of one 20 m cell: 16 of its 5 m cells are cover; 52 of the 288
## ground cells have cover within 10 m (centre to centre, two 5 m cells);
## the far column has none.
func test_cover_shares_count_ground_with_cover_nearby() -> void:
	var map: GameMap = map_from_rows(["......", "..f...", "......"])
	var shares: PackedFloat32Array = MapBalance.cover_shares(map, [Vector2i(0, 6), Vector2i(0, 6), Vector2i(5, 6)], 0.0)
	check(absf(shares[0] - 16.0 / 288.0) < 0.001, "on cover %.4f" % shares[0])
	shares = MapBalance.cover_shares(map, [Vector2i(0, 6), Vector2i(5, 6)], 10.0)
	check(absf(shares[0] - 52.0 / 288.0) < 0.001, "within 10 m %.4f" % shares[0])
	check_eq(shares[1], 0.0, "nothing near the far column")
