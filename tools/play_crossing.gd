extends SceneTree
## Plays the campaign level 渡河 without a picture, giving the orders a player
## would, and prints when each step was done.
##   godot --headless --path . --script res://tools/play_crossing.gd -- repair|ford|mixed|idle [break] [looked]
## repair: both squads on the bridge, one crosses at the first stage to clear
## the wood. ford: everybody down to the ford. mixed: one truck's people walk
## over the half-built bridge, the others go through the ford. idle: nothing
## after the break.

const P: int = GameMap.Side.PLAYER

var sim: Simulation
var level: CrossingLevel


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var map: GameMap = MapLoader.load_map(CrossingLevel.MAP_DIR)
	sim = Simulation.new(map, 1)
	level = CrossingLevel.new()
	level.setup(sim, args.has("break"), args.has("looked"))
	if not args.has("break"):
		_to_the_break(args.has("looked"))
	match args[0]:
		"repair": _repair()
		"ford": _ford(level.trucks)
		"mixed": _mixed()
	_run(func() -> bool: return false, 400.0)
	print("[%s] %s: %s\n%s" % [" ".join(args), _time(), "WON" if level.won else "LOST", level.result_text()])
	sim.dispose()
	quit()


func _to_the_break(look: bool) -> void:
	var squads: PackedInt32Array = _squads()
	var car: PackedInt32Array = [_car().id]
	sim.issue(SimCommand.move(P, car, Vector2i(28, 114)))
	sim.issue(SimCommand.move(P, squads, Vector2i(33, 99)))
	_run(func() -> bool: return level.found() == 3, 200.0)
	_say("trucks found")
	var convoy: PackedInt32Array = car + _ids(level.trucks)
	sim.issue(SimCommand.vehicle_column(P, convoy, true))
	sim.issue(SimCommand.move(P, convoy, Vector2i(31, 101)))
	_run(func() -> bool: return _still(level.trucks), 200.0)
	_say("convoy on the island")
	_run(func() -> bool: return level.looked() if look else _still(_squad_units()), 200.0)
	_say("squads at the bridge, looked at: %s" % level.looked())
	sim.issue(SimCommand.move(P, convoy, Vector2i(36, 90)))
	_run(func() -> bool: return level.phase == CrossingLevel.Phase.CROSS, 60.0)
	_say("bridge broke; vehicles lost %d" % sim.soldier_world.vehicles.filter(func(v: CombatVehicle) -> bool: return v.dead).size())


func _repair() -> void:
	var squads: PackedInt32Array = _squads()
	sim.issue(SimCommand.move(P, squads, Vector2i(33, 98)))
	_run(func() -> bool: return _still(_squad_units()), 60.0)
	sim.issue(SimCommand.field_job(P, squads))
	sim.step()
	_say("repairing: %s" % [sim.squad_works.repairing(level.bridge)])
	_run(func() -> bool: return sim.bridges.open_to_walkers(level.bridge), 200.0)
	_say("people can cross")
	sim.issue(SimCommand.move(P, [squads[1]], Vector2i(35, 88), false, true))
	_run(func() -> bool: return not sim.bridges.broken[level.bridge], 300.0)
	_say("bridge repaired; men left %s, enemies %s" % [_men(P), _men(1)])
	sim.issue(SimCommand.move(P, _ids(level.trucks), Vector2i(36, 90)))


func _ford(trucks: Array[CombatVehicle]) -> void:
	sim.issue(SimCommand.move(P, [_car().id], Vector2i(42, 136), false, true))
	sim.issue(SimCommand.vehicle_column(P, _ids(trucks), true))
	sim.issue(SimCommand.move(P, _ids(trucks), Vector2i(41, 136)))
	_run(func() -> bool: return _still(trucks), 300.0)
	_say("trucks at the ford; car alive %s, enemies %s" % [_has_car(), _men(1)])
	sim.issue(SimCommand.unload(P, _ids(trucks)))
	sim.step()
	var people: PackedInt32Array = []
	for t: CombatVehicle in trucks:
		people.append(level.villagers[level.trucks.find(t)].id)
	sim.issue(SimCommand.move(P, people, Vector2i(50, 136)))


func _mixed() -> void:
	var squads: PackedInt32Array = _squads()
	sim.issue(SimCommand.move(P, squads, Vector2i(33, 98)))
	_run(func() -> bool: return _still(_squad_units()), 60.0)
	sim.issue(SimCommand.field_job(P, squads))
	sim.issue(SimCommand.unload(P, [level.trucks[0].id]))
	var two: Array[CombatVehicle] = [level.trucks[1], level.trucks[2]]
	sim.issue(SimCommand.move(P, [_car().id], Vector2i(42, 136), false, true))
	sim.issue(SimCommand.vehicle_column(P, _ids(two), true))
	sim.issue(SimCommand.move(P, _ids(two), Vector2i(41, 136)))
	_run(func() -> bool: return sim.bridges.open_to_walkers(level.bridge), 200.0)
	_say("people can cross")
	sim.issue(SimCommand.move(P, [level.villagers[0].id], Vector2i(36, 90)))
	_run(func() -> bool: return _still(two), 300.0)
	_say("trucks at the ford; car alive %s, enemies %s" % [_has_car(), _men(1)])
	sim.issue(SimCommand.unload(P, _ids(two)))
	sim.step()
	sim.issue(SimCommand.move(P, [level.villagers[1].id, level.villagers[2].id], Vector2i(50, 136)))


func _run(done: Callable, limit: float) -> void:
	for k: int in roundi(limit * Simulation.TICK_RATE):
		if sim.winner != Simulation.NO_WINNER:
			return
		sim.step()
		level.update()
		if k > 30 and done.call():
			return
	if limit < 390.0:
		_say("gave up waiting; trucks %s" % [level.trucks.map(func(t: CombatVehicle) -> String: return "%s moving %s" % [sim.world_cells(t), t.moving])])


func _say(text: String) -> void:
	print("  %s  %s" % [_time(), text])


func _time() -> String:
	return "%.0f s (%.0f s after the break)" % [sim.tick * Simulation.TICK_SEC, level.flood_ticks * Simulation.TICK_SEC]


func _still(of: Array) -> bool:
	return of.all(func(e: GroupUnit) -> bool: return not e.get(&"moving") and not e.get(&"needs_path"))


func _ids(of: Array) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for e: GroupUnit in of:
		out.append(e.id)
	return out


func _squad_units() -> Array[Squad]:
	return sim.squads_of(P).filter(func(s: Squad) -> bool: return s.type.id != UnitType.VILLAGERS)


func _squads() -> PackedInt32Array:
	return _ids(_squad_units())


func _car() -> CombatVehicle:
	return sim.vehicles_of(P).filter(func(v: CombatVehicle) -> bool: return v.type.id != UnitType.TRUCK)[0]


func _has_car() -> bool:
	return sim.vehicles_of(P).any(func(v: CombatVehicle) -> bool: return v.type.id != UnitType.TRUCK)


func _men(side: int) -> Array:
	return sim.squads_of(side).filter(func(s: Squad) -> bool: return s.type.id != UnitType.VILLAGERS).map(func(s: Squad) -> int:
		return s.soldiers.filter(func(m: Soldier) -> bool: return m.is_ok()).size())
