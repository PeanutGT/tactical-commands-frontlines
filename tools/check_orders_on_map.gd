extends SceneTree
## Retreats and the infantrys' bridge job on a real map, without a view:
##   godot --headless --path . --script res://tools/check_orders_on_map.gd -- --map=hegu [--only=retreat|bridges]

const P: int = GameMap.Side.PLAYER


func _initialize() -> void:
	var name: String = "hegu"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			name = a.trim_prefix("--map=")
	if not OS.get_cmdline_user_args().has("--only=bridges"):
		_retreat(MapLoader.load_map("res://maps/" + name))
	if not OS.get_cmdline_user_args().has("--only=retreat"):
		_bridges(MapLoader.load_map("res://maps/" + name))
	quit()


## Points further from home than this (cells) are left out: too long a walk.
const FAR_CELLS: float = 110.0


## Infantry and a tank section placed at the nearer points go home.
func _retreat(map: GameMap) -> void:
	var sim: Simulation = Simulation.new(map, 5)
	var from: Dictionary[int, Vector2] = {}
	for poi: CellGroup in map.pois:
		if poi.center.distance_to(map.player_spawn.center) > FAR_CELLS or from.size() >= 12:
			continue
		for card: StringName in [&"infantry", &"tank"]:
			var c: Vector2i = _stand(map, Vector2i(poi.center.floor()), card == &"tank")
			from[sim.field_card(card, P, c).id] = Vector2(c)
	var ids: PackedInt32Array = PackedInt32Array()
	for e: GroupUnit in sim.soldier_world.group_units():
		ids.append(e.id)
	var all: int = ids.size()
	print("CHECK home at %s, %d squads and vehicles sent back" % [map.player_spawn.center, all])
	sim.issue(SimCommand.retreat(P, ids))
	for sec: int in range(1, 1201):
		for i: int in Simulation.TICK_RATE:
			sim.step()
		var left: int = sim.squads_of(P).size() + sim.vehicles_of(P).size()
		if sec % 120 == 0 or left == 0:
			print("CHECK %d s: %d left" % [sec, left])
		if left == 0 or sim.winner != Simulation.NO_WINNER:
			break
	for e: GroupUnit in sim.soldier_world.group_units():
		if e.is_alive():
			print("CHECK stuck: %s %s from %s at %s idle %s" % [e.type.id, e.id, from.get(e.id), SquadLeader.pos_of(e) / map.config.meters_per_cell, SquadLeader.idle(e)])


## Every bridge: walk to its end, plant (the squad walks off by itself), rebuild.
func _bridges(map: GameMap) -> void:
	for b: int in map.bridges.size():
		var sim: Simulation = Simulation.new(map, 5)
		if sim.bridges.broken[b]:
			continue
		var mid: Vector2i = Vector2i(map.bridges[b].center.floor())
		var near: Vector2i = mid
		for off: Vector2i in Simulation.slot_offsets(600):
			var c: Vector2i = mid + off
			if map.in_bounds(c) and sim.bridges.at(c) < 0 and Movement.passable(map, c, false) and _touches(sim, c, b):
				near = c
				break
		var eng: Squad = sim.field_card(&"infantry", P, near) as Squad
		var ids: PackedInt32Array = PackedInt32Array([eng.id])
		sim.step()
		var site: SquadWorks.Site = sim.squad_works.site_of(eng)
		sim.issue(SimCommand.field_job(P, ids))
		_run(sim, 34)
		var blown: bool = sim.bridges.broken[b]
		var alive: float = eng.strength()
		sim.issue(SimCommand.move(P, ids, near))
		_run(sim, 40)
		sim.sides[P].supply = 10.0
		var again: SquadWorks.Site = sim.squad_works.site_of(eng)
		sim.issue(SimCommand.field_job(P, ids))
		_run(sim, 21)
		print("CHECK bridge %d (%d cells) from %s: site %d, blown %s, squad %.2f, then site %d, rebuilt %s" % [
			b, map.bridges[b].cells.size(), near, site, blown, alive, again, not sim.bridges.broken[b]])
		# Terrain is shared with the next round: put the bridge back.
		if sim.bridges.broken[b]:
			sim.bridges.rebuild(b)


func _run(sim: Simulation, sec: int) -> void:
	for i: int in sec * Simulation.TICK_RATE:
		sim.step()


func _touches(sim: Simulation, c: Vector2i, b: int) -> bool:
	for off: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if sim.bridges.at(c + off) == b:
			return true
	return false


func _stand(map: GameMap, at: Vector2i, vehicle: bool) -> Vector2i:
	for off: Vector2i in Simulation.slot_offsets(60):
		if map.in_bounds(at + off) and Movement.passable(map, at + off, vehicle):
			return at + off
	return at
