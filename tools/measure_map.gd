extends SceneTree
## Map performance and pacing numbers (P1 of docs/map_3d_plan.md):
##   godot --headless --path . --script res://tools/measure_map.gd -- res://maps/hecheng192 3
## Prints the pathfinding table build time, the slowest of many long paths,
## and AI-vs-AI (normal vs hard) match lengths with the sim cost per tick.

const MAX_TICKS: int = 20 * 60 * Simulation.TICK_RATE


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hecheng192"
	var matches: int = int(args[1]) if args.size() > 1 else 3
	var t0: int = Time.get_ticks_usec()
	var map: GameMap = MapLoader.load_map(dir)
	print("%s %dx%d, %d points, load %.0f ms" % [dir, map.width, map.height, map.pois.size(), (Time.get_ticks_usec() - t0) / 1000.0])

	var pf: Pathfinder = Pathfinder.new(map)
	t0 = Time.get_ticks_usec()
	pf.prepare()
	print("pathfinding tables: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	_paths(map, pf)

	var lengths: Array[float] = []
	for k: int in matches:
		lengths.append(_match(dir, k + 1))
	lengths.sort()
	print("match minutes: %s" % str(lengths))
	quit()


## Every spawn / HQ / point to every other, both movement classes.
func _paths(map: GameMap, pf: Pathfinder) -> void:
	var spots: Array[Vector2] = []
	for g: CellGroup in map.pois + map.hqs:
		spots.append(g.center)
	spots.append(map.player_spawn.center)
	spots.append(map.enemy_spawn.center)
	var worst: float = 0.0
	var worst_what: String = ""
	var total: float = 0.0
	var count: int = 0
	for vehicle: bool in [false, true]:
		for a: Vector2 in spots:
			for b: Vector2 in spots:
				if a == b:
					continue
				var from: Vector2i = TestCase.passable_near(map, Vector2i(a.floor()), vehicle)
				var to: Vector2i = TestCase.passable_near(map, Vector2i(b.floor()), vehicle)
				var t0: int = Time.get_ticks_usec()
				var path: Array[Vector2i] = pf.find_path(from, to, vehicle)
				var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
				total += ms
				count += 1
				if ms > worst:
					worst = ms
					worst_what = "%s -> %s vehicle=%s (%d cells)" % [from, to, vehicle, path.size()]
	print("paths: %d, mean %.1f ms, worst %.1f ms: %s" % [count, total / count, worst, worst_what])


func _match(dir: String, seed_value: int) -> float:
	var map: GameMap = MapLoader.load_map(dir)
	var sim: Simulation = Simulation.new(map, seed_value)
	sim.setup_side(GameMap.Side.PLAYER, DeckStore.starter(map.config.deck_size))
	sim.setup_side(GameMap.Side.ENEMY, DeckStore.starter(map.config.deck_size))
	var a: AiPlayer = AiPlayer.new(sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, seed_value)
	var b: AiPlayer = AiPlayer.new(sim, GameMap.Side.ENEMY, AiPlayer.Difficulty.HARD, seed_value + 100)
	var t0: int = Time.get_ticks_usec()
	var worst_us: int = 0
	while sim.winner == Simulation.NO_WINNER and sim.tick < MAX_TICKS:
		var s: int = Time.get_ticks_usec()
		sim.step()
		a.update()
		b.update()
		worst_us = maxi(worst_us, Time.get_ticks_usec() - s)
	var minutes: float = sim.tick / float(Simulation.TICK_RATE) / 60.0
	var ms_tick: float = (Time.get_ticks_usec() - t0) / 1000.0 / maxi(1, sim.tick)
	print("seed %d: %.1f min, winner %d by %s, lead %.2f, points %d-%d, sim+AI %.2f ms/tick (worst %.1f ms)" % [
		seed_value, minutes, sim.winner, Simulation.End.keys()[sim.end_reason], sim.battle.score.lead(0),
		sim.points_held(0), sim.points_held(1), ms_tick, worst_us / 1000.0])
	return snappedf(minutes, 0.1)
