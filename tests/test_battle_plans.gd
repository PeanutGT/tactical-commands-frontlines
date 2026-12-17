extends TestCase
## 作戰計畫 (docs/core_redesign.md section 6): 突擊、堅守、迂迴、補給, switched
## at any time with 10 s of no plan in between; +20% when the plan matches
## the general's specialty.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const Orders = preload("res://tests/test_group_orders.gd")
## Groups in Orders.LINEUP: 0 armour, 1 guerrilla, 2 logistics, 3 recon, 4 armour.
const ARMOR: int = 0
const GUERRILLA: int = 1
const LOGISTICS: int = 2
const RECON: int = 3


func _delta(u: SimUnit, stat: UnitMods.Stat, before: float) -> float:
	return u.mods.total(stat) - before


func test_a_plan_takes_effect_after_ten_seconds() -> void:
	var sim: Simulation = Orders.make_sim()
	var u: SimUnit = Orders.grouped(sim, [UnitType.infantry()], GUERRILLA)[0]
	var base: float = u.mods.total(UnitMods.Stat.SPEED)
	sim.issue(SimCommand.set_plan(P, GUERRILLA, BattlePlan.Plan.ASSAULT))
	sim.step()
	check_eq(sim.armies[P].plans[GUERRILLA], BattlePlan.Plan.ASSAULT, "plan chosen")
	check_eq(sim.armies[P].active_plan(GUERRILLA, sim.tick), BattlePlan.Plan.NONE, "switching: no plan yet")
	check(is_equal_approx(sim.armies[P].plan_transition_left(GUERRILLA, sim.tick), 10.0), "10 s to go")
	Orders.run(sim, 9.9)
	check(is_zero_approx(_delta(u, UnitMods.Stat.SPEED, base)), "no effect during the switch")
	Orders.run(sim, 0.2)
	check(is_equal_approx(_delta(u, UnitMods.Stat.SPEED, base), 0.15), "+15% speed after 10 s")
	check(is_equal_approx(u.mods.total(UnitMods.Stat.DAMAGE_VS_STRUCTURE), 0.20), "+20% against buildings")


func test_switching_again_starts_over_but_the_same_plan_does_not() -> void:
	var sim: Simulation = Orders.make_sim()
	Orders.grouped(sim, [UnitType.infantry()], GUERRILLA)
	var a: Army = sim.armies[P]
	sim.issue(SimCommand.set_plan(P, GUERRILLA, BattlePlan.Plan.ASSAULT))
	Orders.run(sim, 12.0)
	check_eq(a.active_plan(GUERRILLA, sim.tick), BattlePlan.Plan.ASSAULT, "in effect")
	sim.issue(SimCommand.set_plan(P, GUERRILLA, BattlePlan.Plan.ASSAULT))
	sim.step()
	check_eq(a.active_plan(GUERRILLA, sim.tick), BattlePlan.Plan.ASSAULT, "same plan again: no new switch")
	sim.issue(SimCommand.set_plan(P, GUERRILLA, BattlePlan.Plan.FLANK))
	sim.step()
	check_eq(a.active_plan(GUERRILLA, sim.tick), BattlePlan.Plan.NONE, "another plan: nothing for 10 s")
	sim.issue(SimCommand.set_plan(P, GUERRILLA, BattlePlan.Plan.NONE))
	Orders.run(sim, 12.0)
	check_eq(a.active_plan(GUERRILLA, sim.tick), BattlePlan.Plan.NONE, "plans can be dropped")


func test_each_plan_and_the_specialty_match() -> void:
	var cases: Array = [
		# plan, stat, amount for a non-matching general, amount for the matching one
		[BattlePlan.Plan.ASSAULT, UnitMods.Stat.SPEED, 0.15, 0.18],
		[BattlePlan.Plan.ASSAULT, UnitMods.Stat.DAMAGE_VS_STRUCTURE, 0.20, 0.24],
		[BattlePlan.Plan.HOLD, UnitMods.Stat.DAMAGE_TAKEN, -0.20, -0.24],
		[BattlePlan.Plan.HOLD, UnitMods.Stat.SPEED, -0.15, -0.15],
		[BattlePlan.Plan.FLANK, UnitMods.Stat.VISION, 0.15, 0.18],
		[BattlePlan.Plan.FLANK, UnitMods.Stat.FIREPOWER, -0.10, -0.10],
		[BattlePlan.Plan.SUPPLY, UnitMods.Stat.SUPPLY_RANGE, 0.40, 0.48],
		[BattlePlan.Plan.SUPPLY, UnitMods.Stat.SPEED, -0.10, -0.10],
	]
	var match_of: Dictionary = {
		BattlePlan.Plan.ASSAULT: General.Specialty.ARMOR, BattlePlan.Plan.HOLD: General.Specialty.GUERRILLA,
		BattlePlan.Plan.FLANK: General.Specialty.RECON, BattlePlan.Plan.SUPPLY: General.Specialty.LOGISTICS,
	}
	for c: Array in cases:
		var plan: BattlePlan.Plan = c[0]
		var other: General.Specialty = General.Specialty.ARMOR if match_of[plan] != General.Specialty.ARMOR else General.Specialty.RECON
		check(is_equal_approx(_sum(plan, other, c[1]), c[2]), "%s %s plain" % [BattlePlan.NAMES[plan], UnitMods.NAMES[c[1]]])
		check(is_equal_approx(_sum(plan, match_of[plan], c[1]), c[3]), "%s %s matching" % [BattlePlan.NAMES[plan], UnitMods.NAMES[c[1]]])


func _sum(plan: BattlePlan.Plan, spec: General.Specialty, stat: UnitMods.Stat) -> float:
	var m: UnitMods = UnitMods.new()
	for e: GeneralEffect in BattlePlan.effects(plan, spec):
		e.apply(m, UnitType.infantry())
	return m.total(stat)


func test_plans_reach_units_taken_over_but_not_idle_ones() -> void:
	var sim: Simulation = Orders.make_sim()
	var u: SimUnit = Orders.grouped(sim, [UnitType.infantry()], GUERRILLA)[0]
	var idle: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 10))
	sim.issue(SimCommand.stop(P, PackedInt32Array([u.id])))
	sim.issue(SimCommand.set_plan(P, GUERRILLA, BattlePlan.Plan.HOLD))
	Orders.run(sim, 11.0)
	check(sim.armies[P].is_manual(u.id), "taken over")
	check(u.mods.total(UnitMods.Stat.DAMAGE_TAKEN) < -0.19, "still gets its group's plan")
	check(idle.mods.is_empty(), "idle units get nothing")


func test_supply_plan_stretches_supply_range() -> void:
	var sim: Simulation = Orders.make_sim(true)
	# The spawn zone's supply range ends at x 45 (coarse cells of 40 m, 900 m
	# from the zone); the plan adds 60 m (3 cells).
	var u: SimUnit = Orders.grouped(sim, [UnitType.infantry()], ARMOR, Vector2i(48, 25))[0]
	Orders.run(sim, 0.5)
	check(not sim.unit_supplied(u), "just out of supply")
	sim.issue(SimCommand.set_plan(P, ARMOR, BattlePlan.Plan.SUPPLY))
	Orders.run(sim, 10.5)
	check(sim.unit_supplied(u), "the supply plan reaches it")


func test_assault_plan_hits_buildings_harder() -> void:
	var sim: Simulation = Orders.make_sim()
	var u: SimUnit = Orders.grouped(sim, [UnitType.tank()], ARMOR)[0]
	var hq: SimUnit = sim.spawn(UnitType.hq(), E, Vector2i(12, 25))
	var before: float = sim.shot_damage(u, hq)
	sim.issue(SimCommand.set_plan(P, ARMOR, BattlePlan.Plan.ASSAULT))
	Orders.run(sim, 10.5)
	var after: float = sim.shot_damage(u, hq)
	check(after > before, "more damage on the HQ")
