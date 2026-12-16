extends SceneTree
## Influence map cost (docs/core_redesign.md section 4):
##   godot --headless --path . --script res://tools/measure_influence.gd -- res://maps/hegu 6
## Plays AI against AI for the given minutes and times, every tick, what the
## simulation does for the influence map (gather sources at the start of each
## 10-tick period, refresh one band of 2x2 samples), and for comparison a copy
## refreshed whole every tick at 2x2 and at full resolution.

const SETTINGS: Array = [
	["2x2, 10 bands (shipped)", 2, 10],
	["2x2, whole map each tick", 2, 1],
	["1x1, whole map each tick", 1, 1],
]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var minutes: float = float(args[1]) if args.size() > 1 else 6.0
	var map: GameMap = MapLoader.load_map(dir)
	var sim: Simulation = Simulation.new(map, 7)
	sim.setup_side(GameMap.Side.PLAYER, DeckStore.ai_deck(map.config.deck_size))
	sim.setup_side(GameMap.Side.ENEMY, DeckStore.ai_deck(map.config.deck_size))
	var a: AiPlayer = AiPlayer.new(sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, 7)
	var b: AiPlayer = AiPlayer.new(sim, GameMap.Side.ENEMY, AiPlayer.Difficulty.HARD, 107)
	var maps: Array[InfluenceMap] = []
	var total_us: Array[int] = []
	var worst_us: Array[int] = []
	for s: Array in SETTINGS:
		var m: InfluenceMap = InfluenceMap.new(map.width, map.height, map.config.meters_per_cell, s[1], s[2])
		m.set_cell_values(InfluenceFeed.cell_values(map))
		maps.append(m)
		total_us.append(0)
		worst_us.append(0)
	var feed: InfluenceFeed = InfluenceFeed.new()
	var feed_total: int = 0
	var feed_worst: int = 0
	var feed_calls: int = 0
	var path_total: int = 0
	var path_worst: int = 0
	var sources: Array[InfluenceSource] = []
	var query_total: int = 0
	var query_worst: int = 0
	var sim_total: int = 0
	var sim_worst: int = 0
	var most_units: int = 0
	var most_sources: int = 0
	var ticks: int = int(minutes * 60.0 * Simulation.TICK_RATE)
	while sim.tick < ticks and sim.winner == Simulation.NO_WINNER:
		var t0: int = Time.get_ticks_usec()
		sim.step()
		a.update()
		b.update()
		var dt: int = Time.get_ticks_usec() - t0
		sim_total += dt
		sim_worst = maxi(sim_worst, dt)
		var path_us: int = 0
		if maps[0].starts_cycle():
			t0 = Time.get_ticks_usec()
			sources = feed.sources(sim)
			dt = Time.get_ticks_usec() - t0
			feed_total += dt
			feed_calls += 1
			feed_worst = maxi(feed_worst, dt)
			path_us += dt
		most_units = maxi(most_units, sim.units.size())
		most_sources = maxi(most_sources, sources.size())
		for k: int in maps.size():
			t0 = Time.get_ticks_usec()
			maps[k].update(sources)
			dt = Time.get_ticks_usec() - t0
			total_us[k] += dt
			worst_us[k] = maxi(worst_us[k], dt)
			if k == 0:
				path_us += dt
		path_total += path_us
		path_worst = maxi(path_worst, path_us)
		if sim.tick % Simulation.TICK_RATE == 0:
			t0 = Time.get_ticks_usec()
			maps[0].controlled_value(GameMap.Side.PLAYER)
			maps[0].controlled_cells(GameMap.Side.ENEMY)
			dt = Time.get_ticks_usec() - t0
			query_total += dt
			query_worst = maxi(query_worst, dt)
	var n: int = maxi(1, sim.tick)
	print("%s %dx%d, %.1f min played, up to %d units / %d sources" % [dir, map.width, map.height,
		sim.tick / float(Simulation.TICK_RATE) / 60.0, most_units, most_sources])
	print("  whole tick (sim + both AIs, includes the shipped update): mean %.2f ms, worst %.1f ms" % [
		sim_total / 1000.0 / n, sim_worst / 1000.0])
	print("  influence as the sim runs it (sources once per 10 ticks + one band): mean %.3f ms/tick, worst %.2f ms" % [
		path_total / 1000.0 / n, path_worst / 1000.0])
	print("  gathering sources: mean %.3f ms per call, worst %.2f ms" % [
		feed_total / 1000.0 / maxi(1, feed_calls), feed_worst / 1000.0])
	for k: int in maps.size():
		print("  update %s: mean %.3f ms, worst %.2f ms" % [SETTINGS[k][0], total_us[k] / 1000.0 / n, worst_us[k] / 1000.0])
	print("  control totals once a second: mean %.3f ms, worst %.2f ms" % [
		query_total / 1000.0 / maxi(1, n / Simulation.TICK_RATE), query_worst / 1000.0])
	print("  player controls %d cells (value %.0f), enemy %d cells (value %.0f)" % [
		maps[0].controlled_cells(0), maps[0].controlled_value(0), maps[0].controlled_cells(1), maps[0].controlled_value(1)])
	quit()
