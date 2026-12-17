extends SceneTree
## Supply spread cost (docs/core_redesign.md section 11):
##   godot --headless --path . --script res://tools/measure_supply.gd -- res://maps/hegu 6
## Plays AI against AI for the given minutes and times, every tick, the whole
## simulation step and, on a second SupplyNet fed the same sources and
## control, what the shipped spread does each tick (a pass started every 2 s
## or on a change, spread over ticks). Every 2 s it also times a whole pass
## run at once on a third net, for comparison.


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
	var spread: SupplyNet = SupplyNet.new(map)
	var whole: SupplyNet = SupplyNet.new(map)
	var gather: Callable = sim.supply_sources
	var sim_total: int = 0
	var sim_worst: int = 0
	var spread_total: int = 0
	var spread_worst: int = 0
	var whole_total: int = 0
	var whole_worst: int = 0
	var whole_runs: int = 0
	var gather_total: int = 0
	var gather_worst: int = 0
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
		most_units = maxi(most_units, sim.units.size())
		t0 = Time.get_ticks_usec()
		spread.update(gather, sim.influence)
		dt = Time.get_ticks_usec() - t0
		spread_total += dt
		spread_worst = maxi(spread_worst, dt)
		if sim.tick % SupplyRules.PERIOD_TICKS == 0:
			t0 = Time.get_ticks_usec()
			var sources: Array[SupplySource] = sim.supply_sources()
			dt = Time.get_ticks_usec() - t0
			gather_total += dt
			gather_worst = maxi(gather_worst, dt)
			most_sources = maxi(most_sources, sources.size())
			t0 = Time.get_ticks_usec()
			whole.mark_dirty()
			whole.update(func() -> Array[SupplySource]: return sources, sim.influence)
			whole.finish()
			dt = Time.get_ticks_usec() - t0
			whole_total += dt
			whole_worst = maxi(whole_worst, dt)
			whole_runs += 1
	var n: float = maxf(1.0, float(sim.tick))
	var runs: float = maxf(1.0, float(whole_runs))
	print("map %s: %dx%d cells @ %.0f m, coarse %dx%d @ %.0f m" % [dir, map.width, map.height,
		map.config.meters_per_cell, spread.costs.cols, spread.costs.rows, spread.costs.coarse_m])
	print("%d ticks (%.1f min), up to %d units, up to %d supply sources" % [sim.tick, sim.tick / 1200.0,
		most_units, most_sources])
	print("whole sim step + AI: avg %.3f ms, worst %.3f ms" % [sim_total / n / 1000.0, sim_worst / 1000.0])
	print("supply spread (shipped, every tick): avg %.3f ms, worst %.3f ms, %d passes" % [
		spread_total / n / 1000.0, spread_worst / 1000.0, spread.rebuilds])
	print("gather sources: avg %.3f ms, worst %.3f ms" % [gather_total / runs / 1000.0, gather_worst / 1000.0])
	print("whole pass at once: avg %.3f ms, worst %.3f ms over %d passes" % [
		whole_total / runs / 1000.0, whole_worst / 1000.0, whole_runs])
	quit()
