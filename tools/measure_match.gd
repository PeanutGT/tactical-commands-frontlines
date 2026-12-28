extends SceneTree
## One whole AI match, for comparing versions of the fighting rules:
##   godot --headless --path . --script res://tools/measure_match.gd -- res://maps/hegu 11 15
## Arguments: map, seed, minutes at most. Prints how long it took, who won,
## how (End), what each side lost, the time per tick, when the HQs lost their
## shield and how often a point changed hands.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var seed_value: int = int(args[1]) if args.size() > 1 else 11
	var minutes: float = float(args[2]) if args.size() > 2 else 15.0
	var sim: Simulation = Simulation.new(MapLoader.load_map(dir), seed_value)
	var ai: Array[AiPlayer] = []
	for side: int in 2:
		AiPlayer.setup(sim, side, seed_value + side * 100)
	for side: int in 2:
		ai.append(AiPlayer.new(sim, side, AiPlayer.Difficulty.NORMAL, seed_value + side * 100))
	var times: PackedInt32Array = PackedInt32Array()
	var men: Array[int] = [0, 0]
	var cars: Array[int] = [0, 0]
	var open_at: float = -1.0
	var owner: Array[int] = sim.points.owner.duplicate()
	var flips: int = 0
	var flips_late: int = 0
	while sim.tick < minutes * 60.0 * Simulation.TICK_RATE and sim.winner == Simulation.NO_WINNER:
		var t0: int = Time.get_ticks_usec()
		sim.step()
		times.append(Time.get_ticks_usec() - t0)
		if open_at < 0.0 and not sim.hq_shielded():
			open_at = sim.tick / 1200.0
		for a: AiPlayer in ai:
			a.update()
		for i: int in owner.size():
			if sim.points.owner[i] != owner[i]:
				owner[i] = sim.points.owner[i]
				flips += 1
				flips_late += 1 if sim.tick > 6 * 1200 else 0
	var w: SoldierWorld = sim.soldier_world
	var all_men: Array[int] = [0, 0]
	var all_cars: Array[int] = [0, 0]
	for s: Soldier in w.soldiers:
		all_men[s.side] += 1
		men[s.side] += 0 if s.is_ok() else 1
	for v: CombatVehicle in w.vehicles:
		all_cars[v.side] += 1
		cars[v.side] += 1 if v.dead else 0
	var sum: int = 0
	var over: int = 0
	for t: int in times:
		sum += t
		over += 1 if t > 16000 else 0
	times.sort()
	print("%s seed %d: %.1f min, winner %d, men lost %d/%d and %d/%d, vehicles lost %d/%d and %d/%d, shots %d, hits %d; tick avg %.2f ms, p99 %.1f, %.1f %% over 16" % [
		dir.get_file(), seed_value, sim.tick / 1200.0, sim.winner, men[0], all_men[0], men[1], all_men[1],
		cars[0], all_cars[0], cars[1], all_cars[1], w.shots_fired, w.hits, sum / 1000.0 / times.size(),
		times[int(times.size() * 0.99)] / 1000.0, 100.0 * over / times.size()])
	print("ended by %s; HQ shields down at %.1f min, HQ health %.0f and %.0f; points changed hands %d times, %d after minute 6; lead %.2f" % [
		Simulation.End.keys()[sim.end_reason], open_at, sim.hq_hp(0), sim.hq_hp(1), flips, flips_late, sim.battle.score.lead(0)])
	sim.dispose()
	quit()
