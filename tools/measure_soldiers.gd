extends SceneTree
## Individual-soldier tick cost (docs/soldiers_supply.md, task 0):
##   godot --headless --path . --script res://tools/measure_soldiers.gd -- res://maps/hegu 200 180
## Arguments: map folder, entities per side (soldiers + vehicles), seconds of
## simulated time. Each side gets squads of 9 and one vehicle per 20
## entities, lined up between its spawn and the middle of the map, then
## ordered across so the two sides meet and fight. Prints the step time
## (average, 99th percentile, worst), the share spent on path searches, the
## memory the world added and how the battle went.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var per_side: int = int(args[1]) if args.size() > 1 else 200
	var seconds: float = float(args[2]) if args.size() > 2 else 180.0
	var map: GameMap = MapLoader.load_map(dir)
	var mem0: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var t_setup: int = Time.get_ticks_usec()
	var w: SoldierWorld = SoldierBattle.make(map, per_side, 7)
	var setup_ms: float = (Time.get_ticks_usec() - t_setup) / 1000.0
	var mem1: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	w.profile = true

	var ticks: int = roundi(seconds * SoldierRules.TICK_RATE)
	var times: PackedInt32Array = PackedInt32Array()
	times.resize(ticks)
	var total: int = 0
	for i: int in ticks:
		var t0: int = Time.get_ticks_usec()
		w.step()
		var dt: int = Time.get_ticks_usec() - t0
		times[i] = dt
		total += dt
	var mem2: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var sorted: PackedInt32Array = times.duplicate()
	sorted.sort()
	var worst: int = sorted[ticks - 1]
	var p99: int = sorted[mini(ticks - 1, int(ticks * 0.99))]
	var worst_at: int = times.find(worst)

	var counts: Array[String] = []
	for side: int in [GameMap.Side.PLAYER, GameMap.Side.ENEMY]:
		var ok: int = 0
		var wounded: int = 0
		var dead: int = 0
		for s: Soldier in w.soldiers:
			if s.side != side:
				continue
			match s.state:
				Soldier.State.OK:
					ok += 1
				Soldier.State.WOUNDED:
					wounded += 1
				Soldier.State.DEAD:
					dead += 1
		var vehicles: int = 0
		for v: CombatVehicle in w.vehicles:
			if v.side == side and not v.dead:
				vehicles += 1
		counts.append("%d ok / %d wounded / %d dead, %d vehicles" % [ok, wounded, dead, vehicles])

	print("map %s (%dx%d, %.0f m/cell), %d entities per side (%d soldiers, %d vehicles in all), %.0f s simulated" % [
		map.config.id, map.width, map.height, map.config.meters_per_cell, per_side,
		w.soldiers.size(), w.vehicles.size(), seconds])
	print("step: avg %.2f ms, p99 %.2f ms, worst %.2f ms (tick %d)" % [
		total / 1000.0 / ticks, p99 / 1000.0, worst / 1000.0, worst_at])
	var phases: Array[String] = []
	for i: int in SoldierWorld.PHASES.size():
		phases.append("%s %.2f/%.1f" % [SoldierWorld.PHASES[i], w.phase_us[i] / 1000.0 / ticks, w.phase_worst_us[i] / 1000.0])
	print("per phase (avg/worst ms): " + ", ".join(phases))
	print("setup %.0f ms; memory +%.1f MB after setup, +%.1f MB after the run" % [
		setup_ms, (mem1 - mem0) / 1048576.0, (mem2 - mem0) / 1048576.0])
	print("shots %d, hits %d; player %s; enemy %s" % [w.shots_fired, w.hits, counts[0], counts[1]])
	w.dispose()
	quit()
