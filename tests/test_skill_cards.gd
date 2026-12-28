extends TestCase
## Skill cards played from the hand on squads and vehicles, as in a match:
## each does what its text says (tools/measure_skills.gd measures them all).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const LINEUP: Array[StringName] = [&"su_jiyue", &"casimir_lerot", &"augusta_black", &"yan_huaijin"]


func _sim(width: int = 40) -> Simulation:
	var rows: Array[String] = []
	for y: int in 12:
		rows.append(("hh" if y in [5, 6] else "pp") + ".".repeat(width - 4) + ("hh" if y in [5, 6] else "ee"))
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 100
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 5)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	sim.setup_army(P, LINEUP)
	return sim


func _play(sim: Simulation, card: StringName, at: Vector2i) -> void:
	sim.sides[P].hand[0] = card
	sim.sides[P].supply = 20.0
	sim.issue(SimCommand.deploy(P, 0, card, at))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "%s played" % card)
	land_cards(sim)


func _step(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func test_field_mend_repairs_every_vehicle_in_reach() -> void:
	var sim: Simulation = _sim()
	for id: StringName in [&"tank", &"scout_car"]:
		sim.field_card(id, P, Vector2i(8, 6))
	sim.step()
	for v: CombatVehicle in sim.vehicles_of(P):
		v.hp = v.max_hp * 0.4
	_play(sim, &"field_mend", Vector2i(8, 6))
	for v: CombatVehicle in sim.vehicles_of(P):
		check(is_equal_approx(v.strength(), 0.4 + Support.MEND_SHARE), "%s: +35%%: %s" % [v.type.id, v.strength()])
	_play(sim, &"field_mend", Vector2i(8, 6))
	check_eq(sim.vehicles_of(P)[0].strength(), 1.0, "never above full health")


func test_forced_march_holds_morale_back_after_the_run() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 6)) as Squad
	sim.step()
	_play(sim, &"forced_march", Vector2i(8, 6))
	var man: Soldier = sq.soldiers[0]
	man.morale = 50.0
	_step(sim, 1.0)
	check(man.morale > 50.0, "recovers while the march runs")
	_step(sim, Support.MARCH_SEC - 0.5)
	man.morale = 50.0
	_step(sim, Support.MARCH_TIRED_SEC - 1.0)
	check_eq(man.morale, 50.0, "nothing back while tired")
	_step(sim, 2.0)
	check(man.morale > 50.0, "then it recovers again: %s" % man.morale)


func test_addon_armor_is_over_once_shot_off() -> void:
	var sim: Simulation = _sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(8, 6)) as CombatVehicle
	sim.step()
	_play(sim, &"addon_armor", Vector2i(sim.world_cells(tank).floor()))
	var cars: Array[CombatVehicle] = sim.soldier_world.section(tank.section)
	sim.soldier_world.damage_vehicle(cars[0], cars[0].shield)
	sim.step()
	check_eq(sim.effects.size(), 1, "runs on while another vehicle has some left")
	for v: CombatVehicle in cars:
		sim.soldier_world.damage_vehicle(v, v.shield)
	sim.step()
	check(sim.effects.is_empty(), "over once all of it is gone")
	check(sim.sides[P].deck.has(&"addon_armor") or sim.sides[P].hand.has(&"addon_armor"), "and the card goes round again")


func test_emergency_withdraw_brings_a_cut_off_group_towards_home() -> void:
	var sim: Simulation = _sim(120)
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(90, 6), 0) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(90, 8), 0) as CombatVehicle
	_step(sim, 1.0)
	check(not sim.world_supplied(sq), "out of supply out there")
	var from: Array[float] = [sim.world_cells(sq).x, sim.world_cells(tank).x]
	_play(sim, &"emergency_withdraw", Vector2i(90, 6))
	_step(sim, 10.0)
	check(sim.world_cells(sq).x < from[0] - 2.0, "the squad heads home")
	check(sim.world_cells(tank).x < from[1] - 2.0, "so does the tank")


func test_mending_brings_dead_men_back_up_to_its_share() -> void:
	for row: Array in [[&"field_mend", 3], [&"airdrop_supply", 2]]:
		var sim: Simulation = _sim()
		var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 6)) as Squad
		sim.step()
		for i: int in 5:
			sim.soldier_world.kill(sq.soldiers[i])
		var lost: float = Battle.world_lost_value(sim, P)
		if row[0] == &"field_mend":
			_play(sim, row[0], Vector2i(8, 6))
		else:
			check(GeneralSkills.use(sim, P, 2), "空投補給 used")
		var up: Array[Soldier] = sq.soldiers.filter(func(s: Soldier) -> bool: return s.is_ok())
		check_eq(up.size(), sq.soldiers.size() - 5 + int(row[1]), "%s: so many back" % row[0])
		check(Battle.world_lost_value(sim, P) < lost, "they no longer count as lost")
		_step(sim, 3.0)
		for s: Soldier in up:
			check(s.is_ok() and s.ground_pos().distance_to(sq.center) < 40.0, "and stand with their squad")


func test_wounded_get_up_before_the_dead_come_back() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 6)) as Squad
	sim.step()
	for i: int in 3:
		sim.soldier_world.kill(sq.soldiers[i])
		sim.soldier_world.wound(sq.soldiers[i + 3])
	_play(sim, &"field_mend", Vector2i(8, 6))
	for i: int in 3:
		check(sq.soldiers[i].state == Soldier.State.DEAD and sq.soldiers[i + 3].is_ok(), "the wounded first")


func test_units_under_a_skill_are_marked() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 6)) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(9, 7)) as CombatVehicle
	sim.step()
	check(SkillMarks.active(sim, sq, true).is_empty(), "nothing to begin with")
	for row: Array in [[&"fire_suppression", SkillMarks.Kind.RAPID], [&"field_mend", SkillMarks.Kind.MEND], [&"forced_march", SkillMarks.Kind.SPEED]]:
		_play(sim, row[0], Vector2i(8, 6))
		check(SkillMarks.active(sim, sq, true).has(row[1]) and SkillMarks.active(sim, tank, true).has(row[1]), "%s shows on both" % row[0])
	_play(sim, &"aps", Vector2i(8, 6))
	_play(sim, &"addon_armor", Vector2i(sim.world_cells(tank).floor()))
	check(SkillMarks.active(sim, tank, true).has(SkillMarks.Kind.APS) and SkillMarks.active(sim, tank, true).has(SkillMarks.Kind.SHIELD), "both kinds of protection on the tank")
	GeneralSkills.use(sim, P, 1)
	check(SkillMarks.active(sim, sq, true).has(SkillMarks.Kind.AMBUSH), "伏擊 shows to its own side")
	check(not SkillMarks.active(sim, sq, false).has(SkillMarks.Kind.AMBUSH), "not to the other")
	_step(sim, 50.0)
	sq.ambush_armed = false
	tank.ambush_armed = false
	check(SkillMarks.active(sim, sq, true).is_empty() and SkillMarks.active(sim, tank, true).is_empty(), "all gone when over")
	GeneralSkills.use(sim, P, 0)
	check(SkillMarks.active(sim, sq, true).has(SkillMarks.Kind.SPEED), "突破 shows as speed")
