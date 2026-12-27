extends TestCase
## 戰車救濟車: a vehicle of the soldiers' world that mends its side's vehicles.
## Also the generals' traits that ignored squads and vehicles.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


static func _sim(ground: String = ".") -> Simulation:
	var rows: Array[String] = []
	for y: int in 30:
		rows.append("p" + ground.repeat(58) + "e")
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 60
	var sim: Simulation = Simulation.new(map, 5)
	sim.sides[P].supply = 20.0
	return sim


func _run(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func _hurt(sim: Simulation, card: StringName, side: int, at: Vector2i) -> CombatVehicle:
	var v: CombatVehicle = sim.field_card(card, side, at) as CombatVehicle
	v.hp = v.max_hp * 0.3
	return v


func test_it_mends_a_damaged_tank_nearby() -> void:
	var sim: Simulation = _sim()
	var r: CombatVehicle = sim.field_card(&"recovery_vehicle", P, Vector2i(10, 10)) as CombatVehicle
	check(r != null and r.weapon == null and r.mg == null, "an unarmed vehicle")
	check(r.top_mps() < 15.0, "no faster than other vehicles: %s" % r.top_mps())
	var near: CombatVehicle = _hurt(sim, &"tank", P, Vector2i(14, 10))
	var far: CombatVehicle = _hurt(sim, &"tank", P, Vector2i(40, 10))
	var foe: CombatVehicle = _hurt(sim, &"scout_car", E, Vector2i(58, 28))
	_run(sim, 4.0)
	check(near.hp > near.max_hp * 0.4, "mended: %s" % near.strength())
	check(is_equal_approx(far.strength(), 0.3), "too far away")
	check(is_equal_approx(foe.strength(), 0.3), "not the enemy's")
	var m: MemberStatus = MemberStatus.of_section(sim.soldier_world.section(r.section), 20.0, sim.soldier_world.tick)
	check_eq(m.doing, MemberStatus.Doing.REPAIRING, "its card says so")
	_run(sim, 30.0)
	check(is_equal_approx(near.hp, near.max_hp), "up to full health and no more")


func test_no_repairs_on_the_move_under_fire_or_without_supply() -> void:
	var sim: Simulation = _sim()
	var r: CombatVehicle = sim.field_card(&"recovery_vehicle", P, Vector2i(10, 10)) as CombatVehicle
	var t: CombatVehicle = _hurt(sim, &"tank", P, Vector2i(14, 10))
	var w: SoldierWorld = sim.soldier_world
	check_eq(Recovery.patient(w, r), t, "at rest")
	t.moving = true
	check(Recovery.patient(w, r) == null, "driving")
	t.moving = false
	w.damage_vehicle(t, 1.0)
	check(Recovery.patient(w, r) == null, "just hit")
	t.hurt_tick = -100000
	t.dead = true
	check(Recovery.patient(w, r) == null, "a wreck")


func test_it_stays_behind_the_front_rank() -> void:
	check(GroupLeader.is_rear(UnitType.of(&"recovery_vehicle")), "rear rank")
	check(not GroupLeader.is_rear(UnitType.of(&"tank")), "tanks in front")


func test_artillery_spotting_counts_recon_vehicles() -> void:
	var sim: Simulation = _sim()
	sim.setup_army(P, [&"valerian_thorne", &"elena_weiss", &"qi_yunshu", &"sebastian_lockwood"] as Array[StringName])
	check(is_equal_approx(Support.artillery_mult(sim, P, Vector2(20, 10)), 1.0), "nobody looks")
	sim.field_card(&"scout_car", P, Vector2i(12, 10))
	check(is_equal_approx(Support.artillery_mult(sim, P, Vector2(20, 10)), 1.15), "a scout car does")


func test_forest_sight_trait_counts_for_squads() -> void:
	var sim: Simulation = _sim("f")
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(10, 10)) as Squad
	var plain: float = sim._eye(sq, Vector2(10.5, 10.5), true, false).sight
	var mods: UnitMods = UnitMods.new()
	mods.add(UnitMods.Stat.VISION_FOREST, 0.2)
	sq.mods = mods
	check(is_equal_approx(sim._eye(sq, Vector2(10.5, 10.5), true, false).sight, plain * 1.2), "+20% in the woods")
