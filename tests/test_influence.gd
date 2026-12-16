extends TestCase
## Influence map (docs/core_redesign.md section 4): each side's influence per
## cell falls off with distance in metres, the other side's cancels it, and a
## lead held for 20 s turns a cell from contested into controlled.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## Full resolution, every cell refreshed every tick: exact numbers.
func _fine(w: int, h: int, tile_m: float = 20.0) -> InfluenceMap:
	return InfluenceMap.new(w, h, tile_m, 1, 1)


## World metres of a cell's centre.
func _at(cell: Vector2i, tile_m: float = 20.0) -> Vector3:
	return Vector3((cell.x + 0.5) * tile_m, (cell.y + 0.5) * tile_m, 0.0)


func _src(side: int, cell: Vector2i, strength: float, radius_m: float, tile_m: float = 20.0) -> Array[InfluenceSource]:
	var out: Array[InfluenceSource] = [InfluenceSource.make(side, _at(cell, tile_m), strength, radius_m)]
	return out


func _run(m: InfluenceMap, sources: Array[InfluenceSource], ticks: int) -> void:
	for t: int in ticks:
		m.update(sources)


# --- Decay ------------------------------------------------------------------

func test_influence_falls_off_linearly_with_distance_in_metres() -> void:
	var m: InfluenceMap = _fine(30, 30)
	m.update(_src(P, Vector2i(10, 10), 10.0, 200.0))
	check_eq(m.influence_at(P, Vector2i(10, 10)), 10.0, "at the source")
	check(is_equal_approx(m.influence_at(P, Vector2i(15, 10)), 5.0), "100 m away is half: %f" % m.influence_at(P, Vector2i(15, 10)))
	check_eq(m.influence_at(P, Vector2i(20, 10)), 0.0, "200 m away is nothing")
	check_eq(m.influence_at(P, Vector2i(25, 10)), 0.0, "beyond the radius")
	check_eq(m.influence_at(E, Vector2i(10, 10)), 0.0, "the other side has none")


func test_radius_is_in_metres_not_cells() -> void:
	# 10 m cells: the same 200 m radius reaches twice as many cells.
	var m: InfluenceMap = _fine(60, 60, 10.0)
	m.update(_src(P, Vector2i(20, 20), 10.0, 200.0, 10.0))
	check(is_equal_approx(m.influence_at(P, Vector2i(30, 20)), 5.0), "100 m = 10 cells away is half")
	check(m.influence_at(P, Vector2i(38, 20)) > 0.0, "180 m still reached")
	check_eq(m.influence_at(P, Vector2i(40, 20)), 0.0, "200 m = 20 cells is nothing")


func test_sources_of_one_side_add_up() -> void:
	var m: InfluenceMap = _fine(30, 30)
	var s: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(Vector2i(10, 10)), 10.0, 200.0),
		InfluenceSource.make(P, _at(Vector2i(10, 10)), 4.0, 200.0),
	]
	m.update(s)
	check(is_equal_approx(m.influence_at(P, Vector2i(10, 10)), 14.0), "10 + 4")


# --- Cancelling ---------------------------------------------------------------

func test_the_other_side_cancels_influence() -> void:
	var m: InfluenceMap = _fine(30, 30)
	var s: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(Vector2i(10, 10)), 10.0, 200.0),
		InfluenceSource.make(E, _at(Vector2i(10, 10)), 4.0, 200.0),
	]
	m.update(s)
	check(is_equal_approx(m.net_at(Vector2i(10, 10)), 6.0), "10 - 4 = 6, got %f" % m.net_at(Vector2i(10, 10)))
	check_eq(m.leader_at(Vector2i(10, 10)), P, "player ahead")
	check_eq(m.state_at(Vector2i(10, 10)), InfluenceMap.State.CONTESTED, "ahead but not yet for 20 s")


func test_equal_influence_leaves_the_cell_neutral() -> void:
	var m: InfluenceMap = _fine(30, 30)
	var s: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(Vector2i(10, 10)), 10.0, 200.0),
		InfluenceSource.make(E, _at(Vector2i(10, 10)), 10.0, 200.0),
	]
	_run(m, s, 30 * Simulation.TICK_RATE)
	check_eq(m.net_at(Vector2i(10, 10)), 0.0, "cancelled out")
	check_eq(m.leader_at(Vector2i(10, 10)), InfluenceMap.NO_SIDE, "nobody ahead")
	check_eq(m.state_at(Vector2i(10, 10)), InfluenceMap.State.NEUTRAL, "neutral even after 30 s")
	check_eq(m.controlled_cells(P) + m.controlled_cells(E), 0, "nobody controls anything")


func test_a_lead_smaller_than_the_threshold_is_no_lead() -> void:
	var m: InfluenceMap = _fine(30, 30)
	var s: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(Vector2i(10, 10)), 10.5, 200.0),
		InfluenceSource.make(E, _at(Vector2i(10, 10)), 10.0, 200.0),
	]
	m.update(s)
	check_eq(m.leader_at(Vector2i(10, 10)), InfluenceMap.NO_SIDE, "0.5 ahead is below the 1.0 threshold")


# --- 20 s to control ----------------------------------------------------------

func test_a_lead_becomes_control_after_20_seconds() -> void:
	var m: InfluenceMap = _fine(30, 30)
	var s: Array[InfluenceSource] = _src(P, Vector2i(10, 10), 10.0, 200.0)
	_run(m, s, 19 * Simulation.TICK_RATE)
	check_eq(m.state_at(Vector2i(10, 10)), InfluenceMap.State.CONTESTED, "19 s: still contested")
	check_eq(m.controller_at(Vector2i(10, 10)), InfluenceMap.NO_SIDE, "19 s: nobody controls it")
	_run(m, s, 1 * Simulation.TICK_RATE)
	check_eq(m.state_at(Vector2i(10, 10)), InfluenceMap.State.CONTROLLED, "20 s: controlled")
	check_eq(m.controller_at(Vector2i(10, 10)), P, "by the player")


func test_losing_the_lead_restarts_the_20_seconds() -> void:
	var m: InfluenceMap = _fine(30, 30)
	_run(m, _src(P, Vector2i(10, 10), 10.0, 200.0), 25 * Simulation.TICK_RATE)
	check_eq(m.controller_at(Vector2i(10, 10)), P, "player holds it first")
	var enemy: Array[InfluenceSource] = _src(E, Vector2i(10, 10), 10.0, 200.0)
	_run(m, enemy, 1)
	check_eq(m.state_at(Vector2i(10, 10)), InfluenceMap.State.CONTESTED, "enemy ahead: contested at once")
	check_eq(m.leader_at(Vector2i(10, 10)), E, "enemy leads")
	_run(m, enemy, 20 * Simulation.TICK_RATE - 2)
	check_eq(m.controller_at(Vector2i(10, 10)), InfluenceMap.NO_SIDE, "not quite 20 s")
	_run(m, enemy, 1)
	check_eq(m.controller_at(Vector2i(10, 10)), E, "20 s later the enemy controls it")


func test_bands_refresh_each_sample_once_per_update_period() -> void:
	# 2x2 samples, rows split into 10 bands: control lands within the last
	# 0.5 s before 20 s, never after.
	var m: InfluenceMap = InfluenceMap.new(40, 40, 20.0, 2, 10)
	var s: Array[InfluenceSource] = _src(P, Vector2i(20, 20), 10.0, 200.0)
	_run(m, s, 20 * Simulation.TICK_RATE - 10)
	check_eq(m.state_at(Vector2i(20, 20)), InfluenceMap.State.CONTESTED, "19.5 s: contested")
	_run(m, s, 10)
	check_eq(m.controller_at(Vector2i(20, 20)), P, "20 s: controlled")


# --- Queries ------------------------------------------------------------------

func test_counts_controlled_cells_and_area_times_value() -> void:
	# Radius 30 m, strength 10: lead >= 1 within 27 m, so the source cell and
	# its 4 orthogonal neighbours (20 m) but not the diagonals (28.3 m).
	var m: InfluenceMap = _fine(10, 10)
	var values: PackedFloat32Array = PackedFloat32Array()
	values.resize(100)
	values.fill(1.0)
	values[5 * 10 + 5] = 3.0
	m.set_cell_values(values)
	_run(m, _src(P, Vector2i(5, 5), 10.0, 30.0), 20 * Simulation.TICK_RATE)
	check_eq(m.controlled_cells(P), 5, "5 cells")
	check_eq(m.controlled_cells(E), 0, "enemy none")
	check(is_equal_approx(m.controlled_value(P), (3.0 + 4.0) * 400.0), "(3 + 4 x 1) x 400 m², got %f" % m.controlled_value(P))
	check_eq(m.controlled_value(E), 0.0, "enemy value none")


func test_coarse_samples_count_every_cell_they_cover() -> void:
	# 5 x 3 cells in 2 x 2 samples: the right column and bottom row of samples
	# only cover 1 cell wide / high.
	var m: InfluenceMap = InfluenceMap.new(5, 3, 20.0, 2, 1)
	_run(m, _src(P, Vector2i(2, 1), 50.0, 1000.0), 20 * Simulation.TICK_RATE)
	check_eq(m.controlled_cells(P), 15, "all 15 cells")
	check(is_equal_approx(m.controlled_value(P), 15.0 * 400.0), "15 x 400 m²")
