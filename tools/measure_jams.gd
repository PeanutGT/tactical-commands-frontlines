extends SceneTree
## Friendly traffic through a village: how many vehicles get where they were
## sent, how long they stand still on the way, and how much they stand in
## each other as drawn (UnitModels at Soldiers3D.CAR_SCALE):
##   godot --headless --path . --script res://tools/measure_jams.gd -- [res://maps/hegu] [scene]
## Scenes: `one_spot` (12 vehicles and 6 squads, each ordered to one cell
## in the village), `through` (two columns cross it in opposite directions),
## `parked` (a column passes a parked one), `group` (18 selected units, one order).
## `gaps` and `gaps_wreck`: at one-cell openings between houses (near the cell
## given after the scene, or the village) two squads go in while two come out
## and a tank follows, the second time past a wreck lying across the opening:
##   ... -- res://maps/heyi gaps 129 201

const SCENES: Array[String] = ["one_spot", "through", "parked", "group"]
const LIMIT_SEC: float = 180.0
const CARDS: Array[StringName] = [&"heavy_tank", &"tank", &"apc"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var village: Vector2 = Vector2.ZERO
	if args.size() > 1 and args[1].begins_with("gaps"):
		var spot: Vector2i = Vector2i(int(args[2]), int(args[3])) if args.size() > 3 else Vector2i(-1, -1)
		_gaps(dir, spot, args[1] == "gaps_wreck")
		quit()
		return
	for name: String in SCENES:
		if args.size() > 1 and args[1] != name:
			continue
		var map: GameMap = MapLoader.load_map(dir)
		var sim: Simulation = Simulation.new(map, 5)
		if village == Vector2.ZERO:
			village = _village(map)
		_run(sim, name, village)
	quit()


## The middle of the 12 x 12 cells with the most building cells.
func _village(map: GameMap) -> Vector2:
	var best: int = -1
	var at: Vector2i = Vector2i.ZERO
	for y: int in range(20, map.height - 20, 4):
		for x: int in range(20, map.width - 20, 4):
			var n: int = 0
			for dy: int in range(-6, 6):
				for dx: int in range(-6, 6):
					n += 1 if map.terrain_at(Vector2i(x + dx, y + dy)) == Terrain.Type.BUILDING else 0
			if n > best:
				best = n
				at = Vector2i(x, y)
	print("village at cell %s: %d building cells of 144" % [at, best])
	return (Vector2(at) + Vector2(0.5, 0.5)) * map.config.meters_per_cell


func _run(sim: Simulation, name: String, village: Vector2) -> void:
	var w: SoldierWorld = sim.squad_world()
	var cars: Array[CombatVehicle] = []
	var goals: Array[Vector2] = []
	match name:
		"one_spot":
			for i: int in 12:
				_car(w, cars, goals, village + Vector2(-260.0 - 40.0 * (i / 4), -60.0 + 40.0 * (i % 4)), village, i)
			for i: int in 6:
				var sq: Squad = w.add_squad(0, _free(w, village + Vector2(-200.0, -100.0 + 40.0 * i), false))
				w.order_move(sq, _free(w, village, false))
		"through":
			for i: int in 8:
				var off: Vector2 = Vector2(-200.0 - 40.0 * (i / 2), -10.0 + 40.0 * (i % 2))
				_car(w, cars, goals, village + off, village + Vector2(240.0 + 40.0 * (i / 2), off.y), i)
				_car(w, cars, goals, village - off, village - Vector2(240.0 + 40.0 * (i / 2), off.y), i)
		"parked":
			for i: int in 6:
				_car(w, cars, goals, village + Vector2(-60.0 + 24.0 * i, 0.0), Vector2.INF, i)
			for i: int in 8:
				var off: Vector2 = Vector2(-200.0 - 40.0 * (i / 2), -10.0 + 40.0 * (i % 2))
				_car(w, cars, goals, village + off, village + Vector2(240.0 + 40.0 * (i / 2), off.y), i)
		"group":
			var ids: PackedInt32Array = PackedInt32Array()
			for i: int in 12:
				_car(w, cars, goals, village + Vector2(-260.0 - 40.0 * (i / 4), -60.0 + 40.0 * (i % 4)), Vector2.INF, i)
				ids.append(cars[i].id)
				goals[i] = village
			for i: int in 6:
				ids.append(w.add_squad(0, _free(w, village + Vector2(-200.0, -100.0 + 40.0 * i), false)).id)
			sim.issue(SimCommand.move(0, ids, sim.map.cell_of_m(village)))
	var still: PackedFloat64Array = PackedFloat64Array()
	var arrived: PackedFloat64Array = PackedFloat64Array()
	still.resize(cars.size())
	arrived.resize(cars.size())
	arrived.fill(-1.0)
	var inside: float = 0.0
	var spent: int = 0
	var worst: int = 0
	for t: int in roundi(LIMIT_SEC * SoldierRules.TICK_RATE):
		var was: Array[Vector2] = []
		for v: CombatVehicle in cars:
			was.append(v.ground_pos())
		var t0: int = Time.get_ticks_usec()
		sim.step()
		var dt: int = Time.get_ticks_usec() - t0
		spent += dt
		worst = maxi(worst, dt)
		for i: int in cars.size():
			var v: CombatVehicle = cars[i]
			if v.moving:
				if v.ground_pos().distance_to(was[i]) < 0.05:
					still[i] += SoldierRules.TICK_SEC
				if OS.get_environment("JAMS_VERBOSE") == "2" and t % 20 == 0:
					print("    %d s: #%d at %s, way %s (%d of %d), steer %s, faces %s, pace %.1f, slips until %d, strayed %s" % [t / 20, v.id, v.ground_pos().round(),
						v.path[v.path_index].round(), v.path_index, v.path.size(), v.steer.snapped(Vector2(0.01, 0.01)), v.facing.snapped(Vector2(0.01, 0.01)), v.pace, v.slip_until / 20, v.strayed])
				arrived[i] = -1.0
			elif not v.needs_path and arrived[i] < 0.0:
				arrived[i] = w.tick * SoldierRules.TICK_SEC
		if t % 20 == 0:
			inside += _overlaps(cars)
			if OS.get_environment("JAMS_VERBOSE") == "3":
				for i: int in cars.size():
					for j: int in i:
						if cars[i].ground_pos().distance_squared_to(cars[j].ground_pos()) < 1600.0 and _hulls_meet(cars[i], cars[j]):
							print("  %d s: %s" % [t / 20, [cars[i], cars[j]].map(func(v: CombatVehicle) -> String:
								return "#%d %s at %s faces %s%s%s%s pace %.1f" % [v.id, v.type.id, v.ground_pos().round(), v.facing.snapped(Vector2(0.1, 0.1)),
									" moving" if v.moving else "", " slips" if w.tick < v.slip_until else "", " aside" if v.back_to != Vector2.INF else "", v.pace])])
	var late: int = 0
	var far: int = 0
	var last: float = 0.0
	for i: int in cars.size():
		if arrived[i] < 0.0:
			late += 1
		last = maxf(last, arrived[i])
		if goals[i] != Vector2.INF and cars[i].ground_pos().distance_to(goals[i]) > 120.0 and name != "group":
			far += 1
	if OS.get_environment("JAMS_VERBOSE") != "":
		for i: int in cars.size():
			var v: CombatVehicle = cars[i]
			print("  #%d %s at %s, sent to %s, spot %s, in at %.0f, stood %.0f s, slips %d%s" % [v.id, v.type.id, v.ground_pos().round(), goals[i].round() if goals[i] != Vector2.INF else "-",
				v.target.round(), arrived[i], still[i], v.slip_until, (", moving" if v.moving else "") + (" aside, back to %s" % v.back_to.round() if v.back_to != Vector2.INF else "")])
			for j: int in i:
				if cars[j].ground_pos().distance_squared_to(v.ground_pos()) < 1600.0 and _hulls_meet(v, cars[j]):
					print("    in #%d; %s faces %s, %s faces %s" % [cars[j].id, v.ground_pos().round(), v.facing.snapped(Vector2(0.01, 0.01)), cars[j].ground_pos().round(), cars[j].facing.snapped(Vector2(0.01, 0.01))])
	var still_sum: float = 0.0
	for s: float in still:
		still_sum += s
	print("%-9s %2d vehicles: %d still under way after %.0f s, %d ended over 120 m off, last in at %.0f s, stood %.0f s in all, overlapping %.0f pair-seconds, %d pairs at the end; tick %.2f ms, worst %.1f" % [
		name, cars.size(), late, LIMIT_SEC, far, last, still_sum, inside, _overlaps(cars), spent / 1000.0 / LIMIT_SEC / SoldierRules.TICK_RATE, worst / 1000.0])
	sim.dispose()


func _gaps(dir: String, spot: Vector2i, wreck: bool) -> void:
	var map: GameMap = MapLoader.load_map(dir)
	var sim: Simulation = Simulation.new(map, 5)
	var w: SoldierWorld = sim.squad_world()
	if spot.x < 0:
		spot = map.cell_of_m(_village(map))
	var found: Array[Array] = []
	for off: Vector2i in Simulation.slot_offsets(5000):
		var c: Vector2i = spot + off
		if found.size() >= 8:
			break
		if not map.in_bounds(c) or not Movement.passable(map, c, true) or found.any(func(g: Array) -> bool: return Vector2(g[0]).distance_to(c) < 7.0):
			continue
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var side: Vector2i = Vector2i(d.y, d.x)
			if map.terrain_at(c + side) == Terrain.Type.BUILDING and map.terrain_at(c - side) == Terrain.Type.BUILDING \
					and Movement.passable(map, c + d, true) and Movement.passable(map, c - d, true):
				var a: Vector2i = c + d
				var b: Vector2i = c - d
				while Movement.passable(map, a + d, true) and absi(a.x - c.x) + absi(a.y - c.y) < 4:
					a += d
				while Movement.passable(map, b - d, true) and absi(b.x - c.x) + absi(b.y - c.y) < 4:
					b -= d
				found.append([c, a, b, d])
				break
	var goes: Array[Array] = []
	var tanks: Array[Array] = []
	for g: Array in found:
		for k: int in 4:
			var from: Vector2i = g[1] if k % 2 == 0 else g[2]
			var to: Vector2i = g[2] if k % 2 == 0 else g[1]
			var sq: Squad = w.add_squad(0, (Vector2(from) + Vector2(0.5, 0.3 + 0.4 * (k / 2))) * 20.0)
			w.order_move(sq, (Vector2(to) + Vector2(0.5, 0.5)) * 20.0)
			goes.append([sq, (Vector2(to) + Vector2(0.5, 0.5)) * 20.0, -1.0])
		if wreck:
			var x: CombatVehicle = w.add_vehicle(1, (Vector2(g[0]) + Vector2(0.5, 0.5)) * 20.0, &"apc")
			x.facing = Vector2(g[3]).orthogonal()
			w.damage_vehicle(x, 1.0e6)
		var v: CombatVehicle = w.add_vehicle(0, (Vector2(g[1]) + Vector2(0.5, 0.5)) * 20.0, &"tank")
		w.order_vehicle_move(v, (Vector2(g[2]) + Vector2(0.5, 0.5)) * 20.0)
		tanks.append([v, (Vector2(g[2]) + Vector2(0.5, 0.5)) * 20.0, -1.0])
	var in_hull: int = 0
	for t: int in 120 * SoldierRules.TICK_RATE:
		w.step()
		for g: Array in goes:
			if g[2] < 0.0 and (g[0] as Squad).center.distance_to(g[1]) < 45.0 and not (g[0] as Squad).moving:
				g[2] = t * SoldierRules.TICK_SEC
		for g: Array in tanks:
			if g[2] < 0.0 and (g[0] as CombatVehicle).ground_pos().distance_to(g[1]) < 45.0:
				g[2] = t * SoldierRules.TICK_SEC
		if t % 20 == 0:
			for g: Array in goes:
				for s: Soldier in (g[0] as Squad).soldiers:
					for v: CombatVehicle in w.vehicles:
						var d: Vector2 = s.ground_pos() - v.ground_pos()
						in_hull += 1 if not v.flat and absf(d.dot(v.facing)) < v.half.x - 1.0 and absf(d.cross(v.facing)) < v.half.y - 1.0 else 0
	var far: int = 0
	var men: int = 0
	for g: Array in goes:
		for s: Soldier in (g[0] as Squad).soldiers:
			men += 1
			far += 1 if s.ground_pos().distance_to(g[1]) > 60.0 else 0
	var times: Array = goes.map(func(g: Array) -> float: return g[2])
	var car_times: Array = tanks.map(func(g: Array) -> float: return snappedf(g[2], 0.1))
	print("%d openings %s: %d of %d squads through, the last after %.0f s; %d of %d men more than 60 m off; tanks through after %s s; men in hulls %.2f a second" % [
		found.size(), found.map(func(g: Array) -> Vector2i: return g[0]), times.filter(func(x: float) -> bool: return x >= 0.0).size(), goes.size(),
		times.max(), far, men, car_times, in_hull / 120.0])
	sim.dispose()


func _car(w: SoldierWorld, cars: Array[CombatVehicle], goals: Array[Vector2], at: Vector2, to: Vector2, i: int) -> void:
	var v: CombatVehicle = w.add_vehicle(0, _free(w, at, true), CARDS[i % CARDS.size()])
	v.armor = v.type.armor
	cars.append(v)
	if to != Vector2.INF:
		to = _free(w, to, true)
		w.order_vehicle_move(v, to)
	goals.append(to)


func _free(w: SoldierWorld, at: Vector2, vehicle: bool) -> Vector2:
	return SquadLeader._spot_near(w, at, vehicle, {})


## Pairs whose drawn hulls overlap by more than a metre.
func _overlaps(cars: Array[CombatVehicle]) -> int:
	var n: int = 0
	for i: int in cars.size():
		for j: int in i:
			if cars[i].ground_pos().distance_squared_to(cars[j].ground_pos()) < 1600.0 and _hulls_meet(cars[i], cars[j]):
				n += 1
	return n


static func half_size(v: CombatVehicle) -> Vector2:
	var box: AABB = UnitModels.car(v.type.id).hull.get_aabb()
	return Vector2(box.size.z, box.size.x) * 0.5 * Soldiers3D.CAR_SCALE


static func _hulls_meet(a: CombatVehicle, b: CombatVehicle) -> bool:
	var d: Vector2 = b.ground_pos() - a.ground_pos()
	var ha: Vector2 = half_size(a)
	var hb: Vector2 = half_size(b)
	for axis: Vector2 in [a.facing, a.facing.orthogonal(), b.facing, b.facing.orthogonal()]:
		var reach: float = 0.0
		for p: Array in [[a.facing, ha], [b.facing, hb]]:
			var f: Vector2 = p[0]
			var h: Vector2 = p[1]
			reach += absf(f.dot(axis)) * h.x + absf(f.orthogonal().dot(axis)) * h.y
		if absf(d.dot(axis)) > reach - 1.0:
			return false
	return true
