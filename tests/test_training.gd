extends TestCase
## Units trained at capture points for supply (Training).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
## Two points centred (10.5, 2.5) and (30.5, 2.5).
const ROWS: Array[String] = [
	"hh......................................hh",
	"hh.......yyy.................yyy........hh",
	"pp.......yyy.................yyy........ee",
	"pp.......yyy.................yyy........ee",
	"pp......................................ee",
	"pp......................................ee",
	"..........................................",
	"..........................................",
	"..........................................",
	"..........................................",
	"..........................................",
	"..........................................",
	"..........................................",
	"..........................................",
]
const NEAR: Vector2i = Vector2i(11, 5)
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [12, 8, 8, 8, 4]


func _sim(held: bool = true, army: bool = false) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 15
	var sim: Simulation = Simulation.new(map, 3)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	if army:
		check_eq(sim.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up accepted")
	if held:
		sim.poi_owner[0] = P
	return sim


func _order(sim: Simulation, card: StringName, type: StringName, cell: Vector2i = NEAR, g: int = Army.IDLE) -> Simulation.Deploy:
	var s: SideState = sim.sides[P]
	s.hand = [card, SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 10.0
	sim.issue(SimCommand.deploy_order(P, 0, card, cell, type, g))
	sim.step()
	return sim.last_deploy[P]


func _run(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func test_the_unit_comes_in_after_its_training_time() -> void:
	var sim: Simulation = _sim()
	check_eq(_order(sim, &"deploy_light", &"infantry"), Simulation.Deploy.OK, "played")
	check(absf(sim.sides[P].supply - 8.0) < 0.1, "2 supply paid at once")
	check_eq(sim.trainings.size(), 1, "in training")
	check_eq(sim.stats[P].deployed, 0, "nobody on the field yet")
	_run(sim, Training.seconds(&"deploy_light") - 0.05)
	check(sim.squads_of(P).is_empty(), "a tick short")
	sim.step()
	check_eq(sim.squads_of(P).size(), 1, "there it is")
	check(sim.trainings.is_empty(), "training over")
	check_eq(sim.stats[P].deployed, 1, "counted")
	var d: float = sim.world_cells(sim.squads_of(P)[0]).distance_to(sim.map.pois[0].center)
	check(d <= Training.reach_cells(sim, 0) + 1.0, "next to the point")


func test_heavier_orders_train_longer() -> void:
	check(Training.seconds(&"deploy_light") < Training.seconds(&"deploy_medium"), "light before medium")
	check(Training.seconds(&"deploy_medium") < Training.seconds(&"deploy_heavy"), "medium before heavy")
	check(Card.text(&"deploy_heavy").contains("%d 秒" % roundi(Training.seconds(&"deploy_heavy"))), "the card says how long")


func test_only_near_a_point_the_side_holds() -> void:
	var sim: Simulation = _sim()
	check_eq(_order(sim, &"deploy_light", &"infantry", Vector2i(20, 3)), Simulation.Deploy.BAD_PLACE, "between the points")
	check_eq(_order(sim, &"deploy_light", &"infantry", Vector2i(30, 2)), Simulation.Deploy.BAD_PLACE, "nobody's point")
	check_eq(_order(sim, &"deploy_light", &"infantry", Vector2i(1, 3)), Simulation.Deploy.BAD_PLACE, "not at the HQ while a point is held")
	sim.poi_owner[1] = E
	check_eq(_order(sim, &"deploy_light", &"infantry", Vector2i(30, 2)), Simulation.Deploy.BAD_PLACE, "the enemy's point")
	check(absf(sim.sides[P].supply - 10.0) < 0.1, "nothing paid")


func test_a_side_with_no_point_trains_at_its_hq() -> void:
	var sim: Simulation = _sim(false)
	check_eq(_order(sim, &"deploy_light", &"infantry", Vector2i(3, 3)), Simulation.Deploy.OK, "at the HQ")
	check_eq(sim.trainings[0].place, Training.HQ, "there")
	sim.poi_owner[0] = P
	_run(sim, Training.seconds(&"deploy_light") + 1.0)
	check_eq(sim.squads_of(P).size(), 1, "goes on though a point was taken meanwhile")


func test_enemies_on_the_point_stop_the_clock() -> void:
	var sim: Simulation = _sim()
	_order(sim, &"deploy_light", &"infantry")
	sim.spawn(UnitType.infantry(), E, Vector2i(10, 3))
	_run(sim, 0.2)
	var left: int = sim.trainings[0].ticks_left
	check(sim.trainings[0].paused, "paused")
	_run(sim, 0.5)
	check_eq(sim.trainings[0].ticks_left, left, "no time counted")
	sim.points.presence[0] = 0
	Training.update(sim)
	check_eq(sim.trainings[0].ticks_left, left - 1, "goes on once they are gone")


func test_losing_the_point_gives_the_supply_back() -> void:
	var sim: Simulation = _sim()
	_order(sim, &"deploy_heavy", &"tank")
	var t: Training = sim.trainings[0]
	check(absf(sim.sides[P].supply - 3.0) < 0.1, "7 paid")
	sim.poi_owner[0] = E
	sim.step()
	check(sim.trainings.is_empty(), "called off")
	check_eq(t.state, Training.State.LOST, "because the point fell")
	check(absf(sim.sides[P].supply - 10.0) < 0.1, "all 7 back")
	check(absf(sim.stats[P].supply_spent) < 0.01, "not counted as spent")


func test_the_player_calls_it_off() -> void:
	var sim: Simulation = _sim()
	_order(sim, &"deploy_medium", &"light_tank")
	var t: Training = sim.trainings[0]
	sim.issue(SimCommand.cancel_training(E, t.id))
	sim.step()
	check_eq(sim.trainings.size(), 1, "not by the enemy")
	sim.issue(SimCommand.cancel_training(P, t.id))
	sim.step()
	check(sim.trainings.is_empty(), "gone")
	check_eq(t.state, Training.State.CANCELLED, "by the player")
	check(absf(sim.sides[P].supply - 10.0) < 0.1, "4 back")
	_run(sim, Training.seconds(&"deploy_medium") + 1.0)
	check(sim.vehicles_of(P).is_empty(), "nothing comes in")


func test_a_point_trains_only_so_many_at_a_time() -> void:
	var sim: Simulation = _sim()
	for i: int in Training.MAX_PER_PLACE:
		check_eq(_order(sim, &"deploy_light", &"infantry"), Simulation.Deploy.OK, "unit %d" % (i + 1))
	check_eq(_order(sim, &"deploy_light", &"infantry"), Simulation.Deploy.POINT_FULL, "no more there")
	sim.poi_owner[1] = P
	check_eq(_order(sim, &"deploy_light", &"infantry", Vector2i(30, 5)), Simulation.Deploy.OK, "but at the other point")
	_run(sim, Training.seconds(&"deploy_light") + 1.0)
	var squads: Array[Squad] = sim.squads_of(P)
	check_eq(squads.size(), Training.MAX_PER_PLACE + 1, "all come in")
	for i: int in squads.size():
		for j: int in i:
			check(sim.world_cells(squads[i]).distance_to(sim.world_cells(squads[j])) > 0.8, "not on top of each other")


func test_training_counts_against_the_caps() -> void:
	var sim: Simulation = _sim(true, true)
	check_eq(_order(sim, &"deploy_heavy", &"tank", NEAR, 0), Simulation.Deploy.OK, "8 of the group's 12")
	check_eq(sim.field_weight(P), 0, "does not slow income yet")
	check_eq(sim.committed_weight(P), sim.trainings[0].weight, "but is spoken for")
	check_eq(_order(sim, &"deploy_heavy", &"tank", NEAR, 0), Simulation.Deploy.GROUP_FULL, "a second would not fit the group")
	sim.map.config.weight_cap = 9
	check_eq(_order(sim, &"deploy_light", &"infantry"), Simulation.Deploy.OVER_WEIGHT, "nor the map's cap")
	_run(sim, Training.seconds(&"deploy_heavy") + 1.0)
	var tanks: Array[CombatVehicle] = sim.vehicles_of(P)
	check(not tanks.is_empty() and sim.armies[P].group(tanks[0].id) == 0, "joins its group when it comes in")


func test_dropped_on_a_building_it_comes_in_beside_it() -> void:
	var rows: Array[String] = ROWS.duplicate()
	rows[5] = rows[5].substr(0, 10) + "###" + rows[5].substr(13)
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	var sim: Simulation = Simulation.new(map, 3)
	sim.poi_owner[0] = P
	var c: Vector2i = Training.muster_cell(sim, P, 0, NEAR, true)
	check(c != Training.NO_CELL and Movement.passable(map, c, true), "open ground")
	check(c.distance_to(NEAR) < 2.0, "right beside")


func test_the_ai_trains_at_the_point_nearest_its_goal() -> void:
	var sim: Simulation = _sim()
	sim.poi_owner[0] = E
	sim.poi_owner[1] = E
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.NORMAL, 1)
	var goal: Vector2 = ai._goal_of(Army.IDLE)
	var near: int = 0 if sim.map.pois[0].center.distance_to(goal) < sim.map.pois[1].center.distance_to(goal) else 1
	check_eq(Training.place_at(sim, E, ai._training_cell(false, Army.IDLE)), near, "the front point")
	sim.points.presence[near] = 1 << P
	check_eq(Training.place_at(sim, E, ai._training_cell(false, Army.IDLE)), 1 - near, "not with enemies on it")


func test_every_map_has_a_supply_cap_of_15() -> void:
	for id: String in DirAccess.get_directories_at("res://maps"):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/%s/map.json" % id))
		check_eq(int(d["supplyCap"]), 15, id)


func test_same_orders_same_match() -> void:
	var hashes: Array[int] = []
	for run: int in 2:
		var sim: Simulation = _sim()
		_order(sim, &"deploy_light", &"infantry")
		_run(sim, Training.seconds(&"deploy_light") + 2.0)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "replays")
