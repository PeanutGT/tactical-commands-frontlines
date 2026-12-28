extends SceneTree
## Balance pass: AI against AI, both sides on the AI's own 編成 (generals,
## deck, skill cards) at the same difficulty, over several seeds and
## maps. Prints one line per match and a summary per map:
##   godot --headless --path . --script res://tools/balance_pass.gd -- res://maps/hegu,res://maps/hecheng 4 20 1
## Arguments: map dirs (comma list), matches per map, minutes cap per match,
## difficulty (0 簡單, 1 普通, 2 困難). A match still going at the cap counts
## as "open" with the score at that moment. A fifth argument picks the ways
## to win, added up (1 據點戰線, 2 雙方士氣, 4 摧毀總部; 5 unless given).


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dirs: PackedStringArray = (args[0] if args.size() > 0 else "res://maps/hegu").split(",")
	var matches: int = int(args[1]) if args.size() > 1 else 4
	var minutes: float = float(args[2]) if args.size() > 2 else 20.0
	var level: AiPlayer.Difficulty = (int(args[3]) if args.size() > 3 else 1) as AiPlayer.Difficulty
	var goals: int = VictoryScore.valid_goals(int(args[4]) if args.size() > 4 else VictoryScore.DEFAULT_GOALS)
	for dir: String in dirs:
		_run_map(dir, matches, minutes, level, goals)
	quit()


func _run_map(dir: String, matches: int, minutes: float, level: AiPlayer.Difficulty, goals: int) -> void:
	var map: GameMap = MapLoader.load_map(dir)
	var wins: Array[int] = [0, 0, 0, 0]
	var ends: Dictionary = {}
	var length: float = 0.0
	var step_worst: int = 0
	var step_sum: int = 0
	var ticks_sum: int = 0
	for m: int in matches:
		var seed_value: int = 11 + m * 7
		var sim: Simulation = Simulation.new(map, seed_value)
		sim.battle.score.goals = goals
		AiPlayer.setup(sim, GameMap.Side.PLAYER, seed_value)
		AiPlayer.setup(sim, GameMap.Side.ENEMY, seed_value + 100)
		var a: AiPlayer = AiPlayer.new(sim, GameMap.Side.PLAYER, level, seed_value)
		var b: AiPlayer = AiPlayer.new(sim, GameMap.Side.ENEMY, level, seed_value + 100)
		var cap: int = int(minutes * 60.0 * Simulation.TICK_RATE)
		while sim.tick < cap and sim.winner == Simulation.NO_WINNER:
			var t0: int = Time.get_ticks_usec()
			sim.step()
			a.update()
			b.update()
			var dt: int = Time.get_ticks_usec() - t0
			step_sum += dt
			step_worst = maxi(step_worst, dt)
		ticks_sum += sim.tick
		var score: VictoryScore = sim.battle.score
		var end: String = Simulation.End.keys()[sim.end_reason] if sim.winner != Simulation.NO_WINNER else "OPEN"
		ends[end] = ends.get(end, 0) + 1
		var w: int = sim.winner if sim.winner >= 0 and sim.winner <= 2 else 3
		wins[w] += 1
		length += sim.tick / 1200.0
		print("%s seed %d: %.1f min, winner %s, end %s, points %.0f%%/%.0f%%, held %d/%d s, morale %.0f/%.0f, HQ %d/%d, kills %d/%d, lost %d/%d, objects lost %d" % [
			map.config.name, seed_value, sim.tick / 1200.0, str(sim.winner), end, score.share[0] * 100.0, score.share[1] * 100.0,
			score.hold_ticks[0] / Simulation.TICK_RATE, score.hold_ticks[1] / Simulation.TICK_RATE, score.morale[0], score.morale[1], roundi(sim.hq_hp(0)), roundi(sim.hq_hp(1)),
			sim.stats[0].kills, sim.stats[1].kills, sim.stats[0].lost, sim.stats[1].lost,
			sim.battle.timeline.events.filter(func(e: BattleEvent) -> bool: return e.kind == BattleEvent.Kind.OBJECT_LOST).size()])
	var n: float = maxf(1.0, float(matches))
	print("== %s: west %d, east %d, draw %d, open %d; ends %s; avg %.1f min; tick avg %.2f ms worst %.1f ms" % [
		map.config.name, wins[0], wins[1], wins[2], wins[3], str(ends), length / n,
		step_sum / maxf(1.0, float(ticks_sum)) / 1000.0, step_worst / 1000.0])
