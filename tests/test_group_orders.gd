extends TestCase
## Generals' orders (docs/core_redesign.md section 6): 攻擊、防守、掩護、迂迴、
## 待命. The general places its units in a line, keeps them there, pulls back
## shaken units and keeps idle ones in supply.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const W: int = 70
const H: int = 50
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [24, 4, 4, 4, 4]
const START: Vector2i = Vector2i(8, 25)
const TARGET: Vector2i = Vector2i(40, 25)


static func rows(spawns: bool) -> Array[String]:
	var out: Array[String] = []
	for y: int in H:
		var r: String = ""
		for x: int in W:
			if spawns and y >= 23 and y <= 26 and x <= 1:
				r += "p"
			elif spawns and y >= 23 and y <= 26 and x >= W - 2:
				r += "e"
			else:
				r += "."
		out.append(r)
	return out


static func make_sim(spawns: bool = false) -> Simulation:
	var map: GameMap = map_from_rows(rows(spawns))
	map.config.weight_cap = 40
	map.config.hand_size = 4
	var sim: Simulation = Simulation.new(map, 11)
	sim.setup_army(P, LINEUP, CAPS)
	return sim


static func ids_of(units: Array[SimUnit]) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for u: SimUnit in units:
		out.append(u.id)
	return out


## Spawns `types` in a column at START and puts them in group `g`.
static func grouped(sim: Simulation, types: Array[UnitType], g: int = 0, at: Vector2i = START) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for i: int in types.size():
		out.append(sim.spawn(types[i], P, at + Vector2i(0, i * 2 - types.size())))
	sim.issue(SimCommand.assign(P, ids_of(out), g))
	sim.step()
	return out


static func run(sim: Simulation, sec: float) -> void:
	for i: int in int(sec * Simulation.TICK_RATE):
		sim.step()


static func at(u: SimUnit) -> Vector2:
	return Vector2(u.pos) / Simulation.SUBCELL


func _infantry(n: int) -> Array[UnitType]:
	var out: Array[UnitType] = []
	for i: int in n:
		out.append(UnitType.infantry())
	return out


func test_attack_sends_the_group_together_to_the_target() -> void:
	var sim: Simulation = make_sim()
	var units: Array[SimUnit] = grouped(sim, [UnitType.infantry(), UnitType.infantry(), UnitType.tank()])
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET))
	sim.step()
	check_eq(sim.armies[P].orders[0].kind, GroupOrder.Kind.ATTACK, "order kept")
	for u: SimUnit in units:
		check(u.attack_move, "attack-moving")
		check(u.arrow_group != 0 and u.arrow_group == units[0].arrow_group, "moving together")
	run(sim, 90.0)
	for u: SimUnit in units:
		check(at(u).distance_to(Vector2(TARGET)) < 5.0, "reached the target: %s" % at(u))
		check(not sim.armies[P].is_manual(u.id), "still the general's")


func test_attack_lines_up_across_the_way_with_guns_behind() -> void:
	var sim: Simulation = make_sim()
	var units: Array[SimUnit] = grouped(sim, [UnitType.tank(), UnitType.mortar(), UnitType.tank()])
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET))
	run(sim, 90.0)
	var front: float = (at(units[0]).x + at(units[2]).x) * 0.5
	check(front - at(units[1]).x >= 2.0, "mortar behind the tanks: %s vs %s" % [front, at(units[1]).x])
	check(absf(at(units[0]).y - at(units[2]).y) >= 1.5, "tanks side by side: %s %s" % [at(units[0]), at(units[2])])


func test_defend_holds_a_line_and_digs_infantry_in() -> void:
	var sim: Simulation = make_sim()
	var units: Array[SimUnit] = grouped(sim, _infantry(3))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(25, 25)))
	run(sim, 70.0)
	for u: SimUnit in units:
		check(at(u).distance_to(Vector2(25, 25)) < 4.0, "at the line: %s" % at(u))
		check_eq(u.hold, SimUnit.Hold.HELD, "dug in")


func _spread(kind: GroupOrder.Kind) -> Array:
	var sim: Simulation = make_sim()
	var units: Array[SimUnit] = grouped(sim, _infantry(3))
	sim.issue(SimCommand.group_order(P, 0, kind, Vector2i(25, 25)))
	run(sim, 70.0)
	var ys: Array[float] = []
	var held: int = 0
	for u: SimUnit in units:
		ys.append(at(u).y)
		if u.hold == SimUnit.Hold.HELD:
			held += 1
	return [ys.max() - ys.min(), held]


func test_screen_is_a_thinner_line_that_does_not_dig_in() -> void:
	var defend: Array = _spread(GroupOrder.Kind.DEFEND)
	var screen: Array = _spread(GroupOrder.Kind.SCREEN)
	check(screen[0] > defend[0] + 2.0, "screen wider: %s vs %s" % [screen[0], defend[0]])
	check_eq(screen[1], 0, "screen does not dig in")


func test_flank_goes_round_the_side_before_attacking() -> void:
	var sim: Simulation = make_sim()
	var units: Array[SimUnit] = grouped(sim, _infantry(2))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.FLANK, TARGET))
	sim.step()
	var order: GroupOrder = sim.armies[P].orders[0]
	check(absf(order.waypoint.y - TARGET.y) >= 15, "waypoint off to the side: %s" % order.waypoint)
	check(not units[0].attack_move, "marches, does not attack-move, to the waypoint")
	var closest: float = INF
	for i: int in 120 * Simulation.TICK_RATE:
		sim.step()
		closest = minf(closest, at(units[0]).distance_to(Vector2(order.waypoint)))
	check(closest < 4.0, "passed the waypoint: %s" % closest)
	check(order.turned, "turned to attack")
	for u: SimUnit in units:
		check(at(u).distance_to(Vector2(TARGET)) < 5.0, "then reached the target: %s" % at(u))


func test_flank_takes_the_side_with_fewer_seen_enemies() -> void:
	var sim: Simulation = make_sim()
	grouped(sim, _infantry(2))
	var probe: Vector2i = GroupLeader.flank_waypoint(sim, P, Vector2(START), TARGET)
	var enemy_cell: Vector2i = Vector2i(TARGET.x, probe.y)
	sim.spawn(UnitType.infantry(), E, enemy_cell)
	sim.spawn(UnitType.infantry(), P, enemy_cell + Vector2i(-2, 0))
	sim.vision.update(sim.units, sim.poi_owner)
	var other: Vector2i = GroupLeader.flank_waypoint(sim, P, Vector2(START), TARGET)
	check(signi(other.y - TARGET.y) == -signi(probe.y - TARGET.y), "swapped sides: %s then %s" % [probe, other])


func test_standby_stops_the_group() -> void:
	var sim: Simulation = make_sim()
	var units: Array[SimUnit] = grouped(sim, _infantry(2))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET))
	run(sim, 3.0)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.STANDBY))
	sim.step()
	var where: Array[Vector2] = [at(units[0]), at(units[1])]
	run(sim, 5.0)
	for i: int in units.size():
		check(not units[i].is_moving(), "stopped")
		check(at(units[i]).distance_to(where[i]) < 0.6, "stayed put")


func test_an_order_needs_a_target_except_standby() -> void:
	var sim: Simulation = make_sim()
	grouped(sim, _infantry(1))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK))
	sim.step()
	check_eq(sim.armies[P].orders[0].kind, GroupOrder.Kind.STANDBY, "attack without a target refused")
	sim.issue(SimCommand.group_order(P, 7, GroupOrder.Kind.ATTACK, TARGET))
	sim.step()
	check_eq(sim.armies[P].orders[0].kind, GroupOrder.Kind.STANDBY, "no such group")


func test_idle_slot_and_other_groups_ignore_the_order() -> void:
	var sim: Simulation = make_sim()
	grouped(sim, _infantry(1), 0)
	var other: Array[SimUnit] = grouped(sim, _infantry(1), 1, START + Vector2i(0, 8))
	var idle: SimUnit = sim.spawn(UnitType.infantry(), P, START + Vector2i(0, -8))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET))
	run(sim, 5.0)
	check(not idle.is_moving() and at(idle).distance_to(Vector2(START + Vector2i(0, -8)) + Vector2(0.5, 0.5)) < 0.6, "idle unit stays")
	check(not other[0].is_moving(), "group 1 stays")


func test_a_unit_that_joins_later_takes_its_place_in_line() -> void:
	var sim: Simulation = make_sim()
	grouped(sim, _infantry(2))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(25, 25)))
	run(sim, 60.0)
	var late: Array[SimUnit] = grouped(sim, _infantry(1), 0, START + Vector2i(0, 10))
	run(sim, 60.0)
	check(at(late[0]).distance_to(Vector2(25, 25)) < 5.0, "joined the line: %s" % at(late[0]))


func test_a_shaken_unit_falls_back_and_rejoins_when_recovered() -> void:
	var sim: Simulation = make_sim(true)
	var units: Array[SimUnit] = grouped(sim, _infantry(2))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.SCREEN, Vector2i(30, 25)))
	run(sim, 60.0)
	var u: SimUnit = units[0]
	var x0: float = at(u).x
	u.org = u.type.max_org * 0.2
	run(sim, 1.2)
	check(sim.armies[P].falling_back.has(u.id), "falling back")
	run(sim, 20.0)
	check(at(u).x < x0 - 5.0, "went back towards home: %s from %s" % [at(u).x, x0])
	u.org = u.type.max_org
	run(sim, 40.0)
	check(not sim.armies[P].falling_back.has(u.id), "rejoined")
	check(at(u).x > x0 - 2.5, "back at the line: %s" % at(u).x)


func test_on_standby_idle_units_out_of_supply_walk_back() -> void:
	var sim: Simulation = make_sim(true)
	# The spawn zone's supply is in range 900 m (45 cells) out on plain ground.
	var units: Array[SimUnit] = grouped(sim, _infantry(1), 0, Vector2i(52, 25))
	sim.step()
	check(not sim.unit_supplied(units[0]), "starts out of supply")
	run(sim, 90.0)
	check(sim.unit_supplied(units[0]), "walked back into supply: %s" % at(units[0]))


func test_orders_replay_the_same() -> void:
	var hashes: Array[int] = []
	for run_i: int in 2:
		var sim: Simulation = make_sim(true)
		grouped(sim, [UnitType.infantry(), UnitType.tank(), UnitType.mortar()])
		sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.FLANK, TARGET))
		run(sim, 30.0)
		sim.issue(SimCommand.set_plan(P, 0, BattlePlan.Plan.ASSAULT))
		run(sim, 30.0)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "same state")
