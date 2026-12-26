extends TestCase
## The player's groups and the generals behind the army
## (docs/core_redesign.md sections 5 and 6): who a side can start with; groups
## of any size under the map's weight cap; the idle slot; moving units for
## free; what the generals do for everybody.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pp............................",
	"pp............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"............................ee",
	"............................ee",
]
const LINEUP: Array[StringName] = [&"helan_ce", &"casimir_lerot", &"murtagh_hard", &"yan_huaijin"]
## The same with 岑無咎 (+1 weight) as the guerrilla general.
const HEAVY: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"murtagh_hard", &"yan_huaijin"]

var cat: GeneralCatalog = GeneralCatalog.shared()


func _sim(cap: int = 40) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = cap
	map.config.hand_size = 4
	return Simulation.new(map, 7)


func _army_sim() -> Simulation:
	var sim: Simulation = _sim()
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
	return sim


func _assign(sim: Simulation, units: Array[SimUnit], g: int) -> void:
	var ids: PackedInt32Array = PackedInt32Array()
	for u: SimUnit in units:
		ids.append(u.id)
	sim.issue(SimCommand.assign(P, ids, g))
	sim.step()


func test_a_side_starts_with_different_known_generals() -> void:
	check_eq(Army.check([] as Array[StringName], cat), Army.Setup.NO_GENERALS, "at least one")
	check_eq(Army.check([&"helan_ce", &"cen_wujiu", &"helan_ce"] as Array[StringName], cat), Army.Setup.DUPLICATE_GENERAL, "the same general twice")
	check_eq(Army.check([&"helan_ce", &"nobody"] as Array[StringName], cat), Army.Setup.UNKNOWN_GENERAL, "a name not in the roster")
	check_eq(Army.check(LINEUP, cat), Army.Setup.OK, "different generals")


func test_nine_groups_are_there_from_the_start_and_carry_out_orders() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	check_eq(a.generals.size(), GeneralRules.GENERALS, "four generals")
	check_eq(a.group_count(), 9, "nine groups")
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 5))
	_assign(sim, [tank], 8)
	check_eq(a.group(tank.id), 8, "the last one takes units")
	sim.issue(SimCommand.group_order(P, 8, GroupOrder.Kind.ATTACK, Vector2i(20, 5)))
	for i: int in 3 * Simulation.TICK_RATE:
		sim.step()
	check(tank.is_moving(), "and leads them")


func test_a_group_made_anew_forgets_its_old_orders() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	var first: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 5))
	var other: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 7))
	_assign(sim, [first], 4)
	sim.issue(SimCommand.group_order(P, 4, GroupOrder.Kind.ATTACK, Vector2i(20, 5)))
	sim.issue(SimCommand.set_plan(P, 4, BattlePlan.Plan.ASSAULT))
	sim.step()
	_assign(sim, [other], 4)
	check_eq(a.orders[4].kind, GroupOrder.Kind.ATTACK, "joining keeps them")
	_assign(sim, [first, other], Army.IDLE)
	_assign(sim, [other], 4)
	check_eq(a.orders[4].kind, GroupOrder.Kind.STANDBY, "a new group stands by")
	check_eq(a.plans[4], BattlePlan.Plan.NONE, "with no plan")


func test_the_generals_work_on_idle_units_too() -> void:
	var sim: Simulation = _army_sim()
	var t: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 5))
	sim.step()
	check_eq(sim.armies[P].group(t.id), Army.IDLE, "a new unit is idle")
	check(is_equal_approx(t.mods.total(UnitMods.Stat.SPEED), sim.armies[P].bonus(UnitMods.Stat.SPEED, t.type)) and t.mods.total(UnitMods.Stat.SPEED) > 0.2, "裝甲 +10% and 冒進 +15%: %s" % t.mods.total(UnitMods.Stat.SPEED))
	_assign(sim, [t], 6)
	check(is_equal_approx(t.mods.total(UnitMods.Stat.SPEED), sim.armies[P].bonus(UnitMods.Stat.SPEED, t.type)), "the same in any group")


func test_units_move_between_groups_and_idle_for_free() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var supply: float = sim.sides[P].supply
	_assign(sim, [inf], 2)
	check_eq(a.group(inf.id), 2, "into the third group")
	check_eq(a.group_weight(2, sim.group_units()), 3, "the group holds its 3 weight")
	_assign(sim, [inf], 0)
	check_eq(a.group(inf.id), 0, "straight across to another group")
	check_eq(a.group_weight(2, sim.group_units()), 0, "the old group is empty")
	_assign(sim, [inf], Army.IDLE)
	check_eq(a.group(inf.id), Army.IDLE, "back to idle")
	check_eq(sim.sides[P].supply, supply, "no supply spent")


func test_one_group_may_hold_the_whole_cap() -> void:
	var sim: Simulation = _army_sim()
	var tanks: Array[SimUnit] = []
	for i: int in 5:
		tanks.append(sim.spawn(UnitType.tank(), P, Vector2i(3 + i, 3)))
	_assign(sim, tanks, 0)
	check_eq(sim.armies[P].group_weight(0, sim.group_units()), 40, "all of the map's 40")


func test_a_weight_trait_counts_for_every_unit() -> void:
	var sim: Simulation = _sim()
	sim.setup_army(P, HEAVY)
	var a: Army = sim.armies[P]
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	sim.step()
	check_eq(sim.field_weight(P), 4, "岑無咎: an idle squad weighs 3 + 1")
	_assign(sim, [inf], 0)
	check_eq(a.group_weight(0, sim.group_units()), 4, "and the same in a group")
	check_eq(sim.field_weight(P), 4, "on the field")


func test_moving_a_unit_keeps_its_orders() -> void:
	var sim: Simulation = _army_sim()
	var t: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(3, 5))
	sim.issue(SimCommand.move(P, PackedInt32Array([t.id]), Vector2i(25, 5)))
	sim.step()
	check(t.is_moving(), "on its way")
	_assign(sim, [t], 0)
	check(t.is_moving(), "still on its way after joining a group")
	check_eq(t.destination(), Vector2i(25, 5), "same destination")


func test_dead_units_leave_their_group() -> void:
	var sim: Simulation = _army_sim()
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	_assign(sim, [inf], 2)
	inf.hp = 0.0
	sim.step()
	sim.step()
	check_eq(sim.armies[P].group_weight(2, sim.group_units()), 0, "nothing left in the group")
	check(not sim.armies[P].group_of.has(inf.id), "forgotten")


func test_only_own_live_units_can_be_moved() -> void:
	var sim: Simulation = _army_sim()
	var enemy: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(25, 5))
	sim.issue(SimCommand.assign(P, PackedInt32Array([enemy.id]), 2))
	sim.step()
	check_eq(sim.armies[P].group(enemy.id), Army.IDLE, "an enemy unit is not taken")
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), P, Vector2i(5, 6))
	truck.convoy_goal = SimUnit.GOAL_HQ
	check(not sim.armies[P].can_assign(truck, 2), "nor a supply truck on its run")


func test_a_group_takes_any_number_of_units() -> void:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 100
	var sim: Simulation = Simulation.new(map, 7)
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
	var many: Array[SimUnit] = []
	for i: int in 14:
		many.append(sim.spawn(UnitType.infantry(), P, Vector2i(1 + i * 2, 5)))
	_assign(sim, many, 0)
	check_eq(sim.armies[P].members(0, sim.group_units()).size(), 14, "more than the old ten")
