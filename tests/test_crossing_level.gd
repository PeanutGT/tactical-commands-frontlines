extends TestCase
## Campaign level 渡河 (CrossingLevel): its units, the bridge that comes back
## in two stages, and who wins.

const P: int = GameMap.Side.PLAYER


## The level on a map of its own.
func _level(at_break: bool = true, looked: bool = false) -> CrossingLevel:
	var l: CrossingLevel = CrossingLevel.new()
	l.setup(Simulation.new(MapLoader.load_map(CrossingLevel.MAP_DIR), 1), at_break, looked)
	return l


func _run(l: CrossingLevel, seconds: float) -> void:
	for i: int in roundi(seconds * Simulation.TICK_RATE):
		l.sim.step()
		l.update()


func _squads(l: CrossingLevel) -> Array[Squad]:
	return l.sim.squads_of(P).filter(func(s: Squad) -> bool: return s.type.id != UnitType.VILLAGERS)


func _put(l: CrossingLevel, t: CombatVehicle, c: Vector2i) -> void:
	var at: Vector2 = (Vector2(c) + Vector2(0.5, 0.5)) * l.sim.map.config.meters_per_cell
	t.pos = Vector3(at.x, at.y, 0.0)
	l.sim.soldier_world.order_halt(t)


func test_not_in_lists() -> void:
	for id: StringName in [UnitType.TRUCK, UnitType.VILLAGERS] as Array[StringName]:
		check(not UnitType.ids().has(id), "%s not to be picked" % id)
	for e: MapCatalog.Entry in MapCatalog.list():
		check(e.dir != CrossingLevel.MAP_DIR, "the level is no match map")


func test_truck_and_villagers() -> void:
	var l: CrossingLevel = _level(false)
	check_eq(l.trucks.size(), 3, "trucks")
	for i: int in 3:
		var t: CombatVehicle = l.trucks[i]
		check(t.weapon == null and t.mg == null, "unarmed truck")
		check(absf(t.speed_mps - 8.0) < 0.01, "8 m/s, is %.2f" % t.speed_mps)
		check(t.passengers == l.villagers[i], "people aboard")
		check_eq(l.villagers[i].soldiers.size(), 9, "nine")
		check(not l.villagers[i].type.can_dig(), "no field work")
		for s: Soldier in l.villagers[i].soldiers:
			check(not s.weapon.vs_soldiers and not s.weapon.vs_vehicles, "empty hands")
			check_eq(UnitModels.man_of(s), UnitModels.Man.VILLAGER, "look")
	check_eq(_squads(l).size(), 2, "two squads")
	check_eq(l.sim.vehicles_of(P).size(), 4, "one car and the trucks")
	l.sim.dispose()


func test_trucks_obey_once_found() -> void:
	var l: CrossingLevel = _level(false)
	var t: CombatVehicle = l.trucks[0]
	l.sim.issue(SimCommand.move(P, [t.id], Vector2i(22, 121)))
	_run(l, 1.0)
	check(not t.moving, "nobody there yet")
	var car: CombatVehicle = l.sim.vehicles_of(P).filter(func(v: CombatVehicle) -> bool: return v.type.id != UnitType.TRUCK)[0]
	_put(l, car, Vector2i(29, 115))
	_run(l, 0.2)
	check_eq(l.found(), 3, "found")
	check_eq(l.phase, CrossingLevel.Phase.DRIVE, "on")
	l.sim.issue(SimCommand.move(P, [t.id], Vector2i(22, 121)))
	_run(l, 1.0)
	check(t.moving, "goes")
	l.sim.dispose()


func test_bridge_breaks_before_the_first_truck() -> void:
	var l: CrossingLevel = _level(false)
	_put(l, l.trucks[0], Vector2i(33, 99))
	_run(l, 0.2)
	check_eq(l.phase, CrossingLevel.Phase.CROSS, "broken")
	check(l.sim.bridges.broken[l.bridge], "bridge down")
	check(l.trucks.all(func(t: CombatVehicle) -> bool: return not t.dead), "no truck lost")
	check(l.flood_left() > CrossingLevel.FLOOD_SEC - 1.0, "clock runs")
	l.sim.dispose()


func test_a_look_beforehand_does_the_first_stage() -> void:
	var l: CrossingLevel = _level(true, true)
	check(l.sim.bridges.open_to_walkers(l.bridge), "people can cross at once")
	check(absf(l.sim.bridges.staged.done_sec - 40.0) < 0.01, "40 s done")
	var c: Vector2i = l.sim.map.bridges[l.bridge].cells[0]
	check(Movement.passable(l.sim.map, c, false) and not Movement.passable(l.sim.map, c, true), "on foot only")
	l.sim.dispose()


## Seconds of work until `done`, with `n` squads.
func _repair(n: int, whole: bool) -> float:
	var l: CrossingLevel = _level()
	l.sim.squad_works.start(_squads(l)[0])
	if n > 1:
		l.sim.squad_works.start(_squads(l)[1])
	check_eq(l.sim.squad_works.repairing(l.bridge).size(), n, "at work")
	check_eq(l.sim.sides[P].supply, 0.0, "free")
	var t: float = 0.0
	while t < 200.0 and (l.sim.bridges.broken[l.bridge] if whole else not l.sim.bridges.open_to_walkers(l.bridge)):
		_run(l, 0.5)
		t += 0.5
	if whole:
		check(Movement.passable(l.sim.map, l.sim.map.bridges[l.bridge].cells[0], true), "vehicles can cross")
		check(l.sim.squad_works.repairing(l.bridge).is_empty(), "work over")
	l.sim.dispose()
	return t


func test_repair_in_two_stages() -> void:
	check(absf(_repair(1, false) - 40.0) <= 1.0, "walkers at 40 s")
	check(absf(_repair(1, true) - 120.0) <= 1.0, "vehicles at 120 s")
	check(absf(_repair(2, true) - 80.0) <= 1.0, "two squads: 80 s")


func test_won_when_all_are_across() -> void:
	var l: CrossingLevel = _level()
	for i: int in 3:
		_put(l, l.trucks[i], Vector2i(48, 134 + i))
	_run(l, 0.2)
	check_eq(l.sim.winner, P, "won")
	check(l.won and l.saved() == 27 and l.trucks_saved() == 3, "27 people, 3 trucks")
	check(l.result_text().contains("27／27"), l.result_text())
	l.sim.dispose()


func test_the_water_decides() -> void:
	for n: int in [1, 2]:
		var l: CrossingLevel = _level()
		for i: int in n:
			_put(l, l.trucks[i], Vector2i(48, 134 + i))
		_run(l, 0.2)
		check_eq(l.sim.winner, Simulation.NO_WINNER, "not over yet")
		l.flood_ticks = roundi(CrossingLevel.FLOOD_SEC * Simulation.TICK_RATE) - 2
		_run(l, 0.2)
		check_eq(l.sim.winner, P if n == 2 else GameMap.Side.ENEMY, "%d trucks across" % n)
		check(l.trucks[2].dead and l.villagers[2].is_wiped_out(), "the island is lost")
		check(l.result_text().contains("9 位被洪水沖走"), l.result_text())
		l.sim.dispose()


func test_lost_with_too_few_alive() -> void:
	var l: CrossingLevel = _level()
	for i: int in 2:
		for s: Soldier in l.villagers[i].soldiers:
			l.sim.soldier_world.kill(s)
	_run(l, 0.1)
	check_eq(l.sim.winner, GameMap.Side.ENEMY, "lost")
	l.sim.dispose()


func test_a_normal_match_has_none_of_it() -> void:
	var sim: Simulation = Simulation.new(preload("res://tests/test_squads.gd").open_map(), 1)
	check(not sim.scripted and sim.locked.is_empty(), "not scripted")
	check(sim.bridges.staged == null and not sim.bridges.in_stages(-1), "bridges as ever")
	check(sim.columns.hash_parts().is_empty(), "no columns")
	sim.dispose()
