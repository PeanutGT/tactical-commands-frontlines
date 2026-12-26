extends TestCase
## Generals' groups (docs/core_redesign.md sections 5 and 6): who a side can
## start with; the unit limit per general and the map's weight cap; the idle
## slot; moving units for free; recruiting more generals.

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
## 賀蘭策 (armour), 岑無咎 (guerrilla, infantry, +1 weight), 祁雲舒
## (logistics, infantry), 嚴懷瑾 (recon), 蘇霽月 (armour).
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const HELAN: int = 0
const CEN: int = 1
const QI: int = 2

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


func test_recruiting_costs_supply_and_adds_a_working_group() -> void:
	var sim: Simulation = _sim()
	sim.map.config.supply_cap = 15
	sim.setup_army(P, LINEUP.slice(0, 3))
	var a: Army = sim.armies[P]
	sim.sides[P].supply = GeneralRules.RECRUIT_COST - 1.0
	sim.issue(SimCommand.recruit(P, &"su_jiyue"))
	sim.step()
	check_eq(a.group_count(), 3, "one short of 12: refused")
	sim.sides[P].supply = GeneralRules.RECRUIT_COST
	sim.issue(SimCommand.recruit(P, &"helan_ce"))
	sim.step()
	check_eq(a.group_count(), 3, "already serving: refused")
	var before: int = sim.state_hash()
	sim.sides[P].supply = GeneralRules.RECRUIT_COST
	sim.issue(SimCommand.recruit(P, &"su_jiyue"))
	sim.issue(SimCommand.recruit(P, &"dora_vane"))
	sim.step()
	check_eq(a.group_count(), 4, "one joins; the second is not paid for")
	check(sim.sides[P].supply < 1.0, "12 supply gone: %.2f left" % sim.sides[P].supply)
	check(sim.state_hash() != before, "part of the state hash")
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 5))
	_assign(sim, [tank], 3)
	check_eq(a.group(tank.id), 3, "leads units")
	sim.issue(SimCommand.group_order(P, 3, GroupOrder.Kind.ATTACK, Vector2i(20, 5)))
	sim.issue(SimCommand.set_plan(P, 3, BattlePlan.Plan.ASSAULT))
	sim.issue(SimCommand.general_skill(P, 3))
	for i: int in 3 * Simulation.TICK_RATE:
		sim.step()
	check(tank.is_moving(), "his units follow his orders")
	check(a.skill_active(3, sim.tick), "his command skill works")


func test_there_is_no_limit_on_generals() -> void:
	var a: Army = Army.create(P, LINEUP.slice(0, 3), 40, cat)
	for i: int in cat.generals.size() * 2:
		check(a.recruit(a.recruits()[0], 0), "general %d" % (i + 4))
	check_eq(a.group_count(), cat.generals.size() * 2 + 3, "all taken on")
	var names: Dictionary[String, bool] = {}
	for g: General in a.generals:
		names[g.display_name] = true
	check_eq(names.size(), a.group_count(), "each group's general can be told apart")
	check(not a.recruits().has(a.generals[-1].id), "nobody leads a third group before all lead two")
	check_eq(a.report_state.size(), a.group_count() * GroupReport.KIND_COUNT, "reports for every group")


func test_new_units_start_idle_with_no_bonus() -> void:
	var sim: Simulation = _army_sim()
	var t: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 5))
	sim.step()
	check_eq(sim.armies[P].group(t.id), Army.IDLE, "a new unit is idle")
	check(t.mods.is_empty(), "idle: no bonus")
	check_eq(sim.speed_mps(t), t.type.speed_mps, "card speed")


func test_units_move_between_groups_and_idle_for_free() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var supply: float = sim.sides[P].supply
	_assign(sim, [inf], QI)
	check_eq(a.group(inf.id), QI, "into 祁雲舒's group")
	check_eq(a.group_weight(QI, sim.group_units()), 3, "the group holds its 3 weight")
	_assign(sim, [inf], HELAN)
	check_eq(a.group(inf.id), HELAN, "straight across to another group")
	check_eq(a.group_weight(QI, sim.group_units()), 0, "the old group is empty")
	_assign(sim, [inf], Army.IDLE)
	check_eq(a.group(inf.id), Army.IDLE, "back to idle")
	check_eq(sim.sides[P].supply, supply, "no supply spent")


func test_only_the_unit_limit_holds_a_group_back() -> void:
	var sim: Simulation = _army_sim()
	var tanks: Array[SimUnit] = []
	for i: int in 5:
		tanks.append(sim.spawn(UnitType.tank(), P, Vector2i(3 + i, 3)))
	_assign(sim, tanks, HELAN)
	check_eq(sim.armies[P].group_weight(HELAN, sim.group_units()), 40, "one general may lead the map's whole 40")


func test_a_weight_trait_counts_against_the_cap() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	sim.step()
	check_eq(sim.field_weight(P), 3, "an idle squad weighs 3")
	_assign(sim, [inf], CEN)
	check_eq(a.group_weight(CEN, sim.group_units()), 4, "岑無咎: +1 weight in his group")
	check_eq(sim.field_weight(P), 4, "and on the field")
	_assign(sim, [inf], Army.IDLE)
	check_eq(sim.field_weight(P), 3, "back to 3 when idle")


func test_the_weight_trait_cannot_push_the_side_past_the_map_cap() -> void:
	var sim: Simulation = _sim(12)
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
	var units: Array[SimUnit] = []
	for i: int in 4:
		units.append(sim.spawn(UnitType.infantry(), P, Vector2i(5 + i, 5)))
	_assign(sim, [units[0]], CEN)
	check_eq(sim.armies[P].group(units[0].id), Army.IDLE, "12 idle on a 12 cap: +1 in 岑無咎's group would make 13")
	check_eq(sim.field_weight(P), 12, "still 12")
	units[3].hp = 0.0
	sim.step()
	_assign(sim, [units[0]], CEN)
	check_eq(sim.armies[P].group(units[0].id), CEN, "with 9 on the field it fits (10)")


func test_moving_a_unit_keeps_its_orders() -> void:
	var sim: Simulation = _army_sim()
	var t: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(3, 5))
	sim.issue(SimCommand.move(P, PackedInt32Array([t.id]), Vector2i(25, 5)))
	sim.step()
	check(t.is_moving(), "on its way")
	_assign(sim, [t], HELAN)
	check(t.is_moving(), "still on its way after joining a group")
	check_eq(t.destination(), Vector2i(25, 5), "same destination")


func test_dead_units_leave_their_group() -> void:
	var sim: Simulation = _army_sim()
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	_assign(sim, [inf], QI)
	inf.hp = 0.0
	sim.step()
	sim.step()
	check_eq(sim.armies[P].group_weight(QI, sim.group_units()), 0, "nothing left in the group")
	check(not sim.armies[P].group_of.has(inf.id), "forgotten")


func test_only_own_live_units_can_be_moved() -> void:
	var sim: Simulation = _army_sim()
	var enemy: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(25, 5))
	sim.issue(SimCommand.assign(P, PackedInt32Array([enemy.id]), QI))
	sim.step()
	check_eq(sim.armies[P].group(enemy.id), Army.IDLE, "an enemy unit is not taken")
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), P, Vector2i(5, 6))
	truck.convoy_goal = SimUnit.GOAL_HQ
	check(not sim.armies[P].can_assign(truck, QI, sim.group_units()), "nor a supply truck on its run")


func test_a_general_commands_at_most_ten_units() -> void:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 100
	var sim: Simulation = Simulation.new(map, 7)
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
	var a: Army = sim.armies[P]
	var many: Array[SimUnit] = []
	for i: int in GeneralRules.MAX_UNITS + 1:
		many.append(sim.spawn(UnitType.infantry(), P, Vector2i(3 + i * 2, 5)))
	_assign(sim, many, HELAN)
	check_eq(a.members(HELAN, sim.group_units()).size(), GeneralRules.MAX_UNITS, "ten join, weight would allow more")
	check(a.is_full(HELAN, sim.group_units()), "full")
	check_eq(a.group(many[-1].id), Army.IDLE, "the eleventh stays idle")
