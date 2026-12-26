extends SceneTree
## How much units stand in each other in an AI match, and what that costs:
##   godot --headless --path . --script res://tools/measure_overlap.gd -- res://maps/hegu 11 10
## Arguments: map, seed, minutes. Looks once a second; prints per look: pairs
## of men closer than 3 m (and those of one squad), men inside a hull by more
## than a metre (driving, parked, wreck), pairs of hulls overlapping by more
## than a metre (living, with a wreck). Then men and vehicles under way that
## got nowhere for 10 s, how far units came, and the time per tick.

const NEAR_M: float = 3.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var seed_value: int = int(args[1]) if args.size() > 1 else 11
	var minutes: float = float(args[2]) if args.size() > 2 else 10.0
	var sim: Simulation = Simulation.new(MapLoader.load_map(dir), seed_value)
	var ai: Array[AiPlayer] = []
	for side: int in 2:
		AiPlayer.setup(sim, side, seed_value + side * 100)
	for side: int in 2:
		ai.append(AiPlayer.new(sim, side, AiPlayer.Difficulty.NORMAL, seed_value + side * 100))
	var w: SoldierWorld = sim.squad_world()
	w.profile = true
	var n: PackedFloat64Array = PackedFloat64Array()
	n.resize(12)
	var spent: int = 0
	var looks: int = 0
	var was: Dictionary[int, Vector2] = {}
	while sim.tick < minutes * 1200.0 and sim.winner == Simulation.NO_WINNER:
		var t0: int = Time.get_ticks_usec()
		sim.step()
		spent += Time.get_ticks_usec() - t0
		for a: AiPlayer in ai:
			a.update()
		if sim.tick % 20 == 0:
			looks += 1
			_look(w, n)
		if sim.tick % 200 == 0:
			for e: GroupUnit in w.group_units():
				var at: Vector2 = SquadLeader.pos_of(e)
				var sq: Squad = e as Squad
				if sq != null:
					at = sq.center
				var goes: bool = sq.moving and sq.riding == null and not sq.overwatch if sq != null else (e as CombatVehicle).under_way()
				if goes and was.has(e.id):
					var d: float = at.distance_to(was[e.id])
					n[8 if sq != null else 9] += 1.0 if d < 5.0 else 0.0
					if d < 5.0 and sq == null and OS.get_environment("OVERLAP_VERBOSE") != "":
						_tell(w, e as CombatVehicle)
					n[10 if sq != null else 11] += d
				if goes:
					was[e.id] = at
				else:
					was.erase(e.id)
	var k: float = 1.0 / maxi(1, looks)
	print("%s seed %d, %.1f min, winner %d: men close %.1f (one squad %.1f); men in hulls: driving %.2f, parked %.2f, wreck %.2f; hulls in hulls: living %.2f, wreck %.2f" % [
		dir.get_file(), seed_value, sim.tick / 1200.0, sim.winner, n[0] * k, n[1] * k, n[2] * k, n[3] * k, n[4] * k, n[5] * k, n[6] * k])
	print("  stood 10 s on the way: squads %d, vehicles %d; came %.1f and %.1f km; tick %.2f ms; phases %s; %d men, %d vehicles; hash %d" % [
		n[8], n[9], n[10] / 1000.0, n[11] / 1000.0, spent / 1000.0 / sim.tick, Array(w.phase_us).map(func(u: int) -> float: return snappedf(u / 1000.0 / sim.tick, 0.01)),
		w.soldiers.size(), w.vehicles.size(), w.state_hash()])
	sim.dispose()
	quit()


func _tell(w: SoldierWorld, v: CombatVehicle) -> void:
	var by: Array = []
	for o: CombatVehicle in w.vehicles:
		if o != v and not o.flat and o.pos.distance_to(v.pos) < 45.0:
			by.append("%s%s %s" % ["wreck " if o.dead else ("friend " if o.side == v.side else "enemy "), (o.ground_pos() - v.ground_pos()).round(), "goes" if o.under_way() else "stands"])
	print("  %.0f s: %s at %s, way %s (%d of %d), pace %.1f, tries %d, contact %s%s; near: %s" % [w.tick * 0.05, v.type.id, v.ground_pos().round(),
		(v.path[v.path_index] - v.ground_pos()).round() if v.path_index < v.path.size() else "-", v.path_index, v.path.size(), v.pace, v.tries, v.in_contact,
		", aside" if v.back_to != Vector2.INF else "", by])


func _look(w: SoldierWorld, n: PackedFloat64Array) -> void:
	var grid: Dictionary[Vector2i, Array] = {}
	for s: Soldier in w.soldiers:
		if not s.is_ok() or s.mounted or s.squad.housed != null:
			continue
		var c: Vector2i = Vector2i(s.ground_pos() / NEAR_M)
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				for o: Soldier in grid.get(c + Vector2i(dx, dy), []):
					if o.ground_pos().distance_to(s.ground_pos()) < NEAR_M:
						n[0] += 1.0
						n[1] += 1.0 if o.squad == s.squad else 0.0
		if not grid.has(c):
			grid[c] = []
		grid[c].append(s)
		for v: CombatVehicle in w.vehicles:
			var d: Vector2 = s.ground_pos() - v.ground_pos()
			if d.length_squared() > 500.0 or v.get(&"flat") == true:
				continue
			if absf(d.dot(v.facing)) < v.half.x - 1.0 and absf(d.cross(v.facing)) < v.half.y - 1.0:
				n[4 if v.dead else (2 if v.under_way() else 3)] += 1.0
	for i: int in w.vehicles.size():
		var a: CombatVehicle = w.vehicles[i]
		for j: int in i:
			var b: CombatVehicle = w.vehicles[j]
			if (a.dead and b.dead) or a.pos.distance_squared_to(b.pos) > 1600.0 or a.get(&"flat") == true or b.get(&"flat") == true:
				continue
			if _hulls_meet(a, b):
				n[6 if a.dead or b.dead else 5] += 1.0


static func _hulls_meet(a: CombatVehicle, b: CombatVehicle) -> bool:
	var d: Vector2 = b.ground_pos() - a.ground_pos()
	for axis: Vector2 in [a.facing, a.facing.orthogonal(), b.facing, b.facing.orthogonal()]:
		var reach: float = 0.0
		for v: CombatVehicle in [a, b]:
			reach += absf(v.facing.dot(axis)) * v.half.x + absf(v.facing.orthogonal().dot(axis)) * v.half.y
		if absf(d.dot(axis)) > reach - 1.0:
			return false
	return true
