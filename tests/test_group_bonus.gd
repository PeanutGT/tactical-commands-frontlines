extends TestCase
## Bonuses (docs/core_redesign.md sections 5 and 6): every general's passive
## and traits on the whole army, formation bonuses (突擊, 守備, 砲兵) for units
## settled 5 s in their group; percentages of one stat add up. Then the
## simulation uses them (compared with a side that has no generals).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = Simulation.TICK_RATE
const ROWS: Array[String] = [
	"pp............................",
	"pp............................",
	"..............................",
	"..............................",
	"..............................",
	"..........f...................",
	"..............................",
	"..............................",
	"............................ee",
	"............................ee",
]
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin"]
const SU_LINEUP: Array[StringName] = [&"su_jiyue", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin"]

var sim: Simulation
var army: Army


func _setup(lineup: Array[StringName] = LINEUP) -> void:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 60
	sim = Simulation.new(map, 11)
	check_eq(sim.setup_army(P, lineup), Army.Setup.OK, "line-up accepted")
	army = sim.armies[P]


func _unit(card: StringName, cell: Vector2i, side: int = P) -> SimUnit:
	return sim.spawn(UnitType.of(card), side, cell)


## The same unit with no generals behind it.
func _plain(card: StringName, cell: Vector2i) -> SimUnit:
	var u: SimUnit = _unit(card, cell)
	u.mods = UnitMods.new()
	return u


func _speed(u: SimUnit) -> float:
	return u.mods.mult(UnitMods.Stat.SPEED)


func _join(units: Array[SimUnit], g: int) -> void:
	var ids: PackedInt32Array = PackedInt32Array()
	for u: SimUnit in units:
		ids.append(u.id)
	sim.issue(SimCommand.assign(P, ids, g))
	sim.step()


func _run(ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _counts(armor: int, inf: int, arty: int, recon: int) -> PackedInt32Array:
	var c: PackedInt32Array = PackedInt32Array()
	c.resize(FormationBonus.ROLE_COUNT)
	c[FormationBonus.Role.ARMOR] = armor
	c[FormationBonus.Role.INFANTRY] = inf
	c[FormationBonus.Role.ARTILLERY] = arty
	c[FormationBonus.Role.RECON] = recon
	return c


func test_each_unit_has_one_role() -> void:
	var roles: Dictionary = {&"tank": FormationBonus.Role.ARMOR, &"light_tank": FormationBonus.Role.ARMOR,
		&"infantry": FormationBonus.Role.INFANTRY, &"javelin": FormationBonus.Role.INFANTRY,
		&"sniper": FormationBonus.Role.INFANTRY, &"spg": FormationBonus.Role.ARTILLERY,
		&"mortar": FormationBonus.Role.ARTILLERY, &"mrl": FormationBonus.Role.ARTILLERY,
		&"scout_car": FormationBonus.Role.RECON, &"sf_recon": FormationBonus.Role.RECON,
		&"bridge_layer": FormationBonus.Role.NONE}
	for id: StringName in roles:
		check_eq(FormationBonus.role_of(UnitType.of(id)), roles[id], "%s role" % id)
	check_eq(FormationBonus.role_of(UnitType.supply_truck()), FormationBonus.Role.NONE, "supply truck")


func test_formation_bonuses_need_their_mix() -> void:
	var A: FormationBonus.Kind = FormationBonus.Kind.ASSAULT
	var D: FormationBonus.Kind = FormationBonus.Kind.DEFENSE
	var R: FormationBonus.Kind = FormationBonus.Kind.ARTILLERY
	check_eq(FormationBonus.active(_counts(2, 1, 0, 0)), [A] as Array[FormationBonus.Kind], "突擊: 2 armour + 1 infantry")
	check_eq(FormationBonus.active(_counts(1, 2, 0, 0)), [] as Array[FormationBonus.Kind], "1 armour is not enough")
	check_eq(FormationBonus.active(_counts(0, 3, 0, 0)), [D] as Array[FormationBonus.Kind], "守備: 3 infantry")
	check_eq(FormationBonus.active(_counts(0, 2, 0, 0)), [] as Array[FormationBonus.Kind], "two are not enough for 守備")
	check_eq(FormationBonus.active(_counts(0, 0, 1, 1)), [R] as Array[FormationBonus.Kind], "砲兵: 1 artillery + 1 recon")
	check_eq(FormationBonus.active(_counts(0, 0, 2, 0)), [] as Array[FormationBonus.Kind], "no recon, no 砲兵")
	check_eq(FormationBonus.active(_counts(2, 3, 1, 1)), [A, D, R] as Array[FormationBonus.Kind], "all three at once")


func test_formation_bonus_waits_5_seconds_after_joining() -> void:
	_setup()
	var t1: SimUnit = _unit(&"light_tank", Vector2i(4, 3))
	var t2: SimUnit = _unit(&"light_tank", Vector2i(6, 3))
	var inf: SimUnit = _unit(&"infantry", Vector2i(8, 3))
	_join([t1, t2, inf], 2)
	check_eq(army.formations(2, sim.group_units(), sim.tick), [] as Array[FormationBonus.Kind], "just joined: no 突擊 yet")
	check(is_equal_approx(_speed(t1), 1.25), "no speed bonus yet")
	_run(5 * SEC - 1)
	check(is_equal_approx(_speed(t1), 1.25), "a tick short of 5 s: still none")
	_run(1)
	check_eq(army.formations(2, sim.group_units(), sim.tick), [FormationBonus.Kind.ASSAULT] as Array[FormationBonus.Kind], "5 s: 突擊")
	check(is_equal_approx(_speed(t1), 1.35), "+10% speed")
	check(is_equal_approx(_speed(inf), 1.25), "for the infantry too")


func test_a_newcomer_neither_gets_nor_makes_the_bonus_for_5_seconds() -> void:
	_setup()
	var t1: SimUnit = _unit(&"light_tank", Vector2i(4, 3))
	var inf: SimUnit = _unit(&"infantry", Vector2i(8, 3))
	_join([t1, inf], 2)
	_run(5 * SEC)
	var t2: SimUnit = _unit(&"light_tank", Vector2i(6, 3))
	_join([t2], 2)
	check_eq(army.formations(2, sim.group_units(), sim.tick), [] as Array[FormationBonus.Kind], "the second tank does not count yet")
	_run(5 * SEC)
	check_eq(army.formations(2, sim.group_units(), sim.tick), [FormationBonus.Kind.ASSAULT] as Array[FormationBonus.Kind], "it does once settled")
	_join([t2], 0)
	_join([t2], 2)
	check_eq(army.formations(2, sim.group_units(), sim.tick), [] as Array[FormationBonus.Kind], "out and back in starts the wait again")


func test_passive_and_traits_work_in_every_group_and_idle() -> void:
	_setup()
	var t: SimUnit = _unit(&"tank", Vector2i(4, 3))
	_join([t], 0)
	check(is_equal_approx(t.mods.mult(UnitMods.Stat.SPEED), 1.25), "賀蘭策: armour +10% and 冒進 +15%")
	check(is_equal_approx(t.mods.mult(UnitMods.Stat.DAMAGE_TAKEN), 1.10), "and 受傷 +10%")
	_join([t], Army.IDLE)
	check(is_equal_approx(_speed(t), 1.25), "the same in the idle slot")
	_join([t], 8)
	check(is_equal_approx(_speed(t), 1.25), "and in another group")


func test_bonuses_of_one_stat_add_up() -> void:
	_setup()
	var t1: SimUnit = _unit(&"light_tank", Vector2i(4, 3))
	var t2: SimUnit = _unit(&"light_tank", Vector2i(6, 3))
	var inf: SimUnit = _unit(&"infantry", Vector2i(8, 3))
	_join([t1, t2, inf], 0)
	_run(5 * SEC)
	check(is_equal_approx(t1.mods.mult(UnitMods.Stat.SPEED), 1.35), "armour 10%% + 冒進 15%% + 突擊 10%% = ×1.35, got %s" % t1.mods.mult(UnitMods.Stat.SPEED))
	check(is_equal_approx(inf.mods.mult(UnitMods.Stat.SPEED), 1.25), "infantry: 冒進 15% + 突擊 10% (no armour passive)")
	var scout: SimUnit = _unit(&"scout_car", Vector2i(4, 6))
	_join([scout], 3)
	check(is_equal_approx(scout.mods.mult(UnitMods.Stat.VISION), 1.40), "嚴懷瑾: recon 20% + 20% = ×1.4")
	# 賀蘭策 +10% damage taken and 守備 −10% cancel out.
	var e1: SimUnit = _unit(&"infantry", Vector2i(10, 3))
	var e2: SimUnit = _unit(&"infantry", Vector2i(12, 3))
	var eng: SimUnit = _unit(&"infantry", Vector2i(14, 3))
	_join([e1, e2, eng], 0)
	_run(5 * SEC)
	check(is_equal_approx(e1.mods.mult(UnitMods.Stat.DAMAGE_TAKEN), 1.0), "+10% and −10%: ×1.0")
	check(is_equal_approx(t1.mods.mult(UnitMods.Stat.DAMAGE_TAKEN), 1.0), "the whole group gets 守備")


func test_bonus_units_move_faster() -> void:
	_setup()
	var bare: Simulation = Simulation.new(sim.map, 11)
	var gone: Array[float] = []
	for s: Simulation in [sim, bare]:
		var t: SimUnit = s.spawn(UnitType.of(&"tank"), P, Vector2i(2, 3))
		s.step()
		s.issue(SimCommand.move(P, PackedInt32Array([t.id]), Vector2i(28, 3)))
		var x0: int = t.pos.x
		for i: int in 3 * SEC:
			s.step()
		gone.append(float(t.pos.x - x0))
	check(absf(gone[0] / gone[1] - 1.25) < 0.03, "賀蘭策's tank covers ×1.25 the ground, got %s" % (gone[0] / gone[1]))


func test_damage_bonuses_reach_the_shots() -> void:
	_setup()
	var mine: SimUnit = _unit(&"tank", Vector2i(4, 4))
	_join([mine], 0)
	var plain: SimUnit = _plain(&"tank", Vector2i(4, 3))
	var inf: SimUnit = _unit(&"infantry", Vector2i(10, 3), E)
	var tank: SimUnit = _unit(&"tank", Vector2i(10, 4), E)
	check(is_equal_approx(sim.shot_damage(mine, inf) / sim.shot_damage(plain, inf), 1.10), "armour +10% against infantry")
	check(is_equal_approx(sim.shot_damage(mine, tank) / sim.shot_damage(plain, tank), 1.0), "not against armour")
	check(is_equal_approx(sim.damage_taken(mine) / sim.damage_taken(plain), 1.10), "冒進: +10% damage taken")
	_setup(SU_LINEUP)
	var su_tank: SimUnit = _unit(&"tank", Vector2i(4, 5))
	_join([su_tank], 0)
	plain = _plain(&"tank", Vector2i(4, 3))
	inf = _unit(&"infantry", Vector2i(10, 3), E)
	inf.routing = true
	check(is_equal_approx(sim.shot_damage(su_tank, inf) / sim.shot_damage(plain, inf), 1.10 * 1.30), "蘇霽月: armour ×1.1 and routing ×1.3 multiply (different stats)")


func test_artillery_formation_adds_range_and_hit_chance() -> void:
	_setup()
	var mortar: SimUnit = _unit(&"mortar", Vector2i(4, 3))
	var scout: SimUnit = _unit(&"scout_car", Vector2i(6, 3))
	_join([mortar, scout], 3)
	var idle: SimUnit = _plain(&"mortar", Vector2i(4, 2))
	var target: SimUnit = _unit(&"infantry", Vector2i(12, 3), E)
	check(is_equal_approx(sim.range_cells(mortar, target), sim.range_cells(idle, target)), "not settled: same range")
	_run(5 * SEC)
	idle.mods = UnitMods.new()
	check(is_equal_approx(sim.range_cells(mortar, target) / sim.range_cells(idle, target), 1.10), "砲兵: range +10%")
	target.prev_pos = target.pos - Vector2i(1, 0)
	check(is_equal_approx(sim.hit_chance(mortar, target) / sim.hit_chance(idle, target), 1.10), "hit chance +10% on a moving target")
	target.prev_pos = target.pos
	check_eq(sim.hit_chance(mortar, target), 1.0, "never above 100%")


func test_sight_bonuses() -> void:
	_setup()
	var scout: SimUnit = _unit(&"scout_car", Vector2i(4, 4))
	_join([scout], 3)
	var idle: SimUnit = _plain(&"scout_car", Vector2i(4, 3))
	check(is_equal_approx(sim.vision.sight_cells(scout) / sim.vision.sight_cells(idle), 1.40), "嚴懷瑾: sight ×1.4")


func test_works_go_faster() -> void:
	_setup()
	var cen: SimUnit = _unit(&"infantry", Vector2i(4, 4))
	_join([cen], 1)
	var idle: SimUnit = _plain(&"infantry", Vector2i(4, 3))
	for u: SimUnit in [idle, cen]:
		u.work = SimUnit.Work.BUILD
		u.works_kind = Works.Type.TRENCH
	var base: int = Simulation.work_total_ticks(idle)
	check_eq(base, FieldWorks.work_ticks(Works.Type.TRENCH), "no general: the normal time")
	check_eq(Simulation.work_total_ticks(cen), ceili(base / 1.5), "岑無咎: trenches +50% faster")
	cen.works_kind = Works.Type.MG_NEST
	check_eq(Simulation.work_total_ticks(cen), FieldWorks.work_ticks(Works.Type.MG_NEST), "but not MG nests")


func test_guerrillas_are_spotted_closer_in_forest() -> void:
	_setup()
	var viewer: SimUnit = _unit(&"infantry", Vector2i(13, 5), E)
	var mine: SimUnit = _unit(&"infantry", Vector2i(10, 5))
	_run(Simulation.VISION_TICKS + 1)
	check(not sim.vision.sees(E, mine), "岑無咎's side in forest 60 m off: only from 42 m")
	var bare: Simulation = Simulation.new(sim.map, 11)
	bare.spawn(UnitType.infantry(), E, Vector2i(13, 5))
	var seen: SimUnit = bare.spawn(UnitType.infantry(), P, Vector2i(10, 5))
	bare.step()
	check(bare.vision.sees(E, seen), "with no general it is picked out")
	check(viewer.is_alive(), "viewer still there")


func test_idle_units_next_to_a_group_get_no_formation_bonus() -> void:
	_setup()
	var t1: SimUnit = _unit(&"light_tank", Vector2i(4, 3))
	var t2: SimUnit = _unit(&"light_tank", Vector2i(6, 3))
	var inf: SimUnit = _unit(&"infantry", Vector2i(8, 3))
	var loner: SimUnit = _unit(&"light_tank", Vector2i(10, 3))
	_join([t1, t2, inf], 2)
	_run(5 * SEC)
	check(is_equal_approx(_speed(loner), 1.25), "idle: the generals only")
	check(is_equal_approx(_speed(t1), 1.35), "the group: 突擊 as well")
	check(loner.mods.mult(UnitMods.Stat.ORG_REGEN) > 1.0, "祁雲舒: organization +20% for everybody")
