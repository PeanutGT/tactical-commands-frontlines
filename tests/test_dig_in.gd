extends TestCase
## Generals' squads on 防守 dig a trench where they stand and hold it (DigIn).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pp..............................................hh",
	"pp..............................................hh",
	"hh..............................................ee",
	"hh..............................................ee",
	"..............................................ee..",
	"..................................................",
	"..................................................",
	"..................................................",
	"..................................................",
	"..................................................",
]
const POST: Vector2i = Vector2i(25, 5)


func _sim(rows: Array[String] = ROWS) -> Simulation:
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 60
	var sim: Simulation = Simulation.new(map, 3)
	check_eq(sim.setup_army(P, [&"cen_wujiu", &"helan_ce", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"], PackedInt32Array([30, 5, 5, 5, 5])), Army.Setup.OK, "line-up")
	return sim


func _squads(sim: Simulation, n: int) -> Array[Squad]:
	var out: Array[Squad] = []
	for i: int in n:
		out.append(sim.field_card(&"infantry", P, POST + Vector2i(-2, i * 2 - 1), 0) as Squad)
	return out


func _run(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func _trenches(sim: Simulation) -> int:
	return Array(sim.map.works).count(Works.Type.TRENCH)


## Share of the men of `squads` standing in a trench.
func _in_trench(sim: Simulation, squads: Array[Squad]) -> float:
	var n: int = 0
	var all: int = 0
	for sq: Squad in squads:
		for s: Soldier in sq.soldiers:
			all += 1
			n += 1 if sim.map.works_at(sim.map.cell_of_m(s.ground_pos())) == Works.Type.TRENCH else 0
	return float(n) / all


func test_defending_squads_dig_in_where_they_stand_and_stay_there() -> void:
	var sim: Simulation = _sim()
	var squads: Array[Squad] = _squads(sim, 2)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, POST))
	_run(sim, 90.0)
	check(_trenches(sim) >= 5, "%d cells dug" % _trenches(sim))
	check(_in_trench(sim, squads) >= 0.8, "%.2f of the men in it" % _in_trench(sim, squads))
	for sq: Squad in squads:
		check(sim.armies[P].under_general(sq.id), "still under the general")
		check(not sim.squad_works.busy(sq.id), "done digging")


func test_the_trench_runs_across_the_enemys_way_whichever_way_they_came() -> void:
	var rows: Array[String] = ROWS.duplicate()
	for i: int in 14:
		rows.append(".".repeat(50))
	var sim: Simulation = _sim(rows)
	var sq: Squad = sim.field_card(&"infantry", P, POST + Vector2i(0, 16), 0) as Squad
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, POST))
	for i: int in 200 * Simulation.TICK_RATE:
		sim.step()
		if sq.digging_for == null:
			sq.facing = Vector2.UP
	var columns: Dictionary[int, bool] = {}
	for i: int in sim.map.works.size():
		if sim.map.works[i] == Works.Type.TRENCH:
			columns[i % sim.map.width] = true
	check(_trenches(sim) >= 2 and columns.size() == 1, "%d cells in columns %s" % [_trenches(sim), columns.keys()])


func test_nobody_digs_on_the_attack() -> void:
	var sim: Simulation = _sim()
	_squads(sim, 2)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, POST))
	_run(sim, 60.0)
	check_eq(_trenches(sim), 0, "none")


func test_a_new_order_calls_the_digging_off() -> void:
	var sim: Simulation = _sim()
	var squads: Array[Squad] = _squads(sim, 1)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, POST))
	for i: int in 60 * Simulation.TICK_RATE:
		sim.step()
		if sim.squad_works.left(squads[0].id) > 0:
			break
	check(sim.squad_works.busy(squads[0].id), "digging")
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(10, 5)))
	_run(sim, 90.0)
	check(not sim.squad_works.busy(squads[0].id), "stopped")
	check(sim.world_cells(squads[0]).distance_to(Vector2(10, 5)) < 4.0, "and gone where it was sent")


func test_no_trench_when_there_is_a_house_to_hold() -> void:
	var rows: Array[String] = ROWS.duplicate()
	for y: int in range(3, 8):
		rows[y] = rows[y].substr(0, 20) + "#.#.#.#.#." + rows[y].substr(30)
	var sim: Simulation = _sim(rows)
	_squads(sim, 1)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, POST))
	_run(sim, 60.0)
	check_eq(_trenches(sim), 0, "a house to hold instead")


func test_a_squad_taken_over_by_the_player_does_not_dig() -> void:
	var sim: Simulation = _sim()
	var squads: Array[Squad] = _squads(sim, 1)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, POST))
	sim.step()
	sim.issue(SimCommand.move(P, PackedInt32Array([squads[0].id]), POST + Vector2i(3, 0)))
	_run(sim, 60.0)
	check_eq(_trenches(sim), 0, "the player leads it")
