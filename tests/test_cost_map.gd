extends TestCase
## The shared coarse cost map (docs/core_redesign.md section 11): roads and
## bridges cheap, plain ground middling, woods dear, rivers and high ground
## dearer still; outside the playable area it cannot be crossed.


## 20 m cells, 40 m coarse cells: each coarse cell is 2 x 2 terrain cells.
func _costs(rows: Array[String], heights: Array[String] = []) -> CostMap:
	return CostMap.new(map_from_rows(rows, heights))


func test_coarse_cells_are_whole_terrain_cells_in_metres() -> void:
	var c: CostMap = _costs(["......", "......", "......"])
	check_eq(c.factor, 2, "40 m over 20 m cells")
	check_eq(c.coarse_m, 40.0, "40 m")
	check_eq([c.cols, c.rows], [3, 2], "6 x 3 cells round up to 3 x 2")
	check_eq(c.index_of_cell(Vector2i(5, 2)), 5, "last cell in the last coarse cell")
	check_eq(c.first_cell(4), Vector2i(2, 2), "top-left cell of coarse cell 4")
	var fine: CostMap = CostMap.new(map_from_rows(["......"], [], 10.0))
	check_eq(fine.factor, 4, "40 m over 10 m cells")


func test_terrain_sets_the_cost() -> void:
	var c: CostMap = _costs([
		"..ffrr~~",
		"..ffrr~~",
	])
	check_eq(c.cost[0], SupplyRules.TERRAIN_COST[Terrain.Type.PLAIN], "plain")
	check_eq(c.cost[1], SupplyRules.TERRAIN_COST[Terrain.Type.FOREST], "woods")
	check_eq(c.cost[2], SupplyRules.TERRAIN_COST[Terrain.Type.ROAD], "road")
	check_eq(c.cost[3], SupplyRules.TERRAIN_COST[Terrain.Type.WATER], "river")
	check(c.cost[2] < c.cost[0] and c.cost[0] < c.cost[1] and c.cost[1] < c.cost[3], "road < plain < woods < river")


func test_a_road_through_a_coarse_cell_caps_its_cost() -> void:
	var c: CostMap = _costs([
		"ff~~",
		"fr~b",
	])
	check_eq(c.cost[0], SupplyRules.ROAD_THROUGH_COST, "woods with a road through")
	check_eq(c.cost[1], SupplyRules.ROAD_THROUGH_COST, "river with a bridge")


func test_mixed_ground_costs_its_mean() -> void:
	var c: CostMap = _costs([".f", ".f"])
	check(is_equal_approx(c.cost[0], 1.5), "half plain, half woods, got %f" % c.cost[0])


func test_high_ground_costs_more() -> void:
	var c: CostMap = _costs(["....", "...."], ["0022", "0022"])
	check(c.cost[1] > c.cost[0], "hill %f > flat %f" % [c.cost[1], c.cost[0]])


func test_outside_the_playable_area_cannot_be_crossed() -> void:
	var map: GameMap = map_from_rows(["......", "......"])
	for y: int in 2:
		map.playable[map.index_of(Vector2i(2, y))] = 0
		map.playable[map.index_of(Vector2i(3, y))] = 0
	map.playable[map.index_of(Vector2i(4, 0))] = 0
	var c: CostMap = CostMap.new(map)
	check(not c.passable(1), "all of it outside")
	check(c.passable(2), "partly outside still counts its playable cells")
	check_eq(c.cost[2], 1.0, "mean over the playable cells only")


func test_refresh_follows_a_broken_bridge() -> void:
	var map: GameMap = map_from_rows(["~bb~", "~bb~"])
	var c: CostMap = CostMap.new(map)
	check_eq(c.cost[0], SupplyRules.ROAD_THROUGH_COST, "bridge standing")
	for y: int in 2:
		for x: int in [1, 2]:
			map.terrain[map.index_of(Vector2i(x, y))] = Terrain.Type.WATER
	c.refresh([Vector2i(1, 0)] as Array[Vector2i])
	check_eq(c.cost[0], SupplyRules.TERRAIN_COST[Terrain.Type.WATER], "refreshed: all river")
	check_eq(c.cost[1], SupplyRules.ROAD_THROUGH_COST, "not refreshed yet")
