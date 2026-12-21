extends TestCase
## Generals' groups (docs/core_redesign.md sections 5 and 6): five generals,
## at least one carrying engineers; a weight cap per group that together fit
## the map's cap; the idle slot; moving units for free.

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
## 賀蘭策 (armour), 岑無咎 (guerrilla, engineers, +1 weight), 祁雲舒
## (logistics, engineers), 嚴懷瑾 (recon), 蘇霽月 (armour).
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [10, 8, 8, 8, 6]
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
	check_eq(sim.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up accepted")
	return sim


func _assign(sim: Simulation, units: Array[SimUnit], g: int) -> void:
	var ids: PackedInt32Array = PackedInt32Array()
	for u: SimUnit in units:
		ids.append(u.id)
	sim.issue(SimCommand.assign(P, ids, g))
	sim.step()


func test_a_side_takes_exactly_five_different_generals() -> void:
	var four: Array[StringName] = LINEUP.slice(0, 4)
	check_eq(Army.check(four, CAPS.slice(0, 4), 40, cat), Army.Setup.WRONG_COUNT, "four is too few")
	var six: Array[StringName] = LINEUP.duplicate()
	six.append(&"dora_vane")
	check_eq(Army.check(six, PackedInt32Array([8, 8, 8, 8, 4, 4]), 40, cat), Army.Setup.WRONG_COUNT, "six is too many")
	var twice: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"helan_ce"]
	check_eq(Army.check(twice, CAPS, 40, cat), Army.Setup.DUPLICATE_GENERAL, "the same general twice")
	var unknown: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"nobody"]
	check_eq(Army.check(unknown, CAPS, 40, cat), Army.Setup.UNKNOWN_GENERAL, "a name not in the roster")
	check_eq(Army.check(LINEUP, CAPS, 40, cat), Army.Setup.OK, "five different generals")


func test_without_an_engineer_general_the_match_cannot_start() -> void:
	var no_eng: Array[StringName] = [&"helan_ce", &"valerian_thorne", &"su_jiyue", &"yan_huaijin", &"dora_vane"]
	check_eq(Army.check(no_eng, CAPS, 40, cat), Army.Setup.NO_ENGINEERS, "armour and recon only")
	var sim: Simulation = _sim()
	check_eq(sim.setup_army(P, no_eng, CAPS), Army.Setup.NO_ENGINEERS, "setup refuses it")
	check(sim.armies[P] == null, "and sets nothing up")
	var one_eng: Array[StringName] = [&"helan_ce", &"valerian_thorne", &"su_jiyue", &"yan_huaijin", &"augusta_black"]
	check_eq(sim.setup_army(P, one_eng, CAPS), Army.Setup.OK, "one logistics general is enough")
	check(sim.armies[P] != null, "set up")


func test_group_caps_must_fit_the_map_cap() -> void:
	check_eq(Army.check(LINEUP, PackedInt32Array([10, 8, 8, 8, 7]), 40, cat), Army.Setup.CAPS_OVER_TOTAL, "41 over a 40 cap")
	check_eq(Army.check(LINEUP, PackedInt32Array([20, 5, 5, 5, 5]), 40, cat), Army.Setup.OK, "uneven: a main group with more")
	check_eq(Army.check(LINEUP, PackedInt32Array([4, 4, 4, 4, 4]), 40, cat), Army.Setup.OK, "less than the map cap")
	check_eq(Army.check(LINEUP, PackedInt32Array([10, 8, 8, -1, 6]), 40, cat), Army.Setup.NEGATIVE_CAP, "no negative cap")
	check_eq(Army.check(LINEUP, PackedInt32Array([10, 8, 8, 8]), 40, cat), Army.Setup.WRONG_CAP_COUNT, "one cap per general")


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


func test_a_group_cap_limits_who_can_join() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	var units: Array[SimUnit] = []
	for i: int in 3:
		units.append(sim.spawn(UnitType.infantry(), P, Vector2i(5 + i, 5)))
	_assign(sim, units, QI)
	check_eq(a.group(units[0].id), QI, "3 of 8")
	check_eq(a.group(units[1].id), QI, "6 of 8")
	check_eq(a.group(units[2].id), Army.IDLE, "a third (9) does not fit and stays idle")
	check(not a.can_assign(units[2], QI, sim.group_units()), "refused")
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(9, 5))
	check(not a.can_assign(tank, CEN, sim.group_units()), "a tank (8, 9 with 岑無咎) does not fit an 8 cap")
	check(a.can_assign(tank, HELAN, sim.group_units()), "it fits 賀蘭策's 10")


func test_the_idle_slot_has_no_cap_of_its_own() -> void:
	var sim: Simulation = _sim(40)
	sim.setup_army(P, LINEUP, PackedInt32Array([8, 8, 8, 8, 8]))
	var t: Array[SimUnit] = []
	for i: int in 4:
		t.append(sim.spawn(UnitType.tank(), P, Vector2i(3 + i, 3)))
	sim.step()
	check_eq(sim.field_weight(P), 32, "32 weight sits idle, more than any group's cap")
	check(sim.armies[P].can_assign(t[0], Army.IDLE, sim.group_units()), "idle always takes a unit back")


func test_a_weight_trait_counts_against_the_caps() -> void:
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
	check_eq(sim.setup_army(P, LINEUP, PackedInt32Array([0, 12, 0, 0, 0])), Army.Setup.OK, "all 12 to 岑無咎")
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


func test_a_cap_can_change_in_the_match_within_the_total() -> void:
	var sim: Simulation = _army_sim()
	var a: Army = sim.armies[P]
	var inf: Array[SimUnit] = [sim.spawn(UnitType.infantry(), P, Vector2i(5, 5)), sim.spawn(UnitType.infantry(), P, Vector2i(6, 5))]
	_assign(sim, inf, QI)
	sim.issue(SimCommand.set_cap(P, HELAN, 6))
	sim.step()
	check_eq(a.caps[HELAN], 6, "賀蘭策 down to 6")
	sim.issue(SimCommand.set_cap(P, QI, 12))
	sim.step()
	check_eq(a.caps[QI], 12, "the 4 freed go to 祁雲舒")
	sim.issue(SimCommand.set_cap(P, QI, 13))
	sim.step()
	check_eq(a.caps[QI], 12, "13 would make the caps 41 > 40: refused")
	sim.issue(SimCommand.set_cap(P, QI, 5))
	sim.step()
	check_eq(a.caps[QI], 12, "5 is below the 6 it holds: refused")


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
	check_eq(sim.setup_army(P, LINEUP, PackedInt32Array([60, 10, 10, 10, 10])), Army.Setup.OK, "a roomy cap")
	var a: Army = sim.armies[P]
	var many: Array[SimUnit] = []
	for i: int in GeneralRules.MAX_UNITS + 1:
		many.append(sim.spawn(UnitType.infantry(), P, Vector2i(3 + i * 2, 5)))
	_assign(sim, many, HELAN)
	check_eq(a.members(HELAN, sim.group_units()).size(), GeneralRules.MAX_UNITS, "ten join, weight would allow more")
	check(a.is_full(HELAN, sim.group_units()), "full")
	check_eq(a.group(many[-1].id), Army.IDLE, "the eleventh stays idle")
