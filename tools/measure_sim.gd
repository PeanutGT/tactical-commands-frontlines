extends SceneTree
## Cost of the simulation alone (no view) in the same fight as measure_full.gd,
## part by part, with a state hash every few seconds to show that a speed-up
## left the match as it was:
##   godot --headless --path . --script res://tools/measure_sim.gd -- --map=heyi --weight=200 [--seconds=15]
## Add -d --profiling before --script for the time of every script function.

const Fight: GDScript = preload("res://tools/measure_full.gd")
const HASH_EVERY: int = 5 * Simulation.TICK_RATE


func _initialize() -> void:
	var dir: String = "res://maps/heyi"
	var weight: int = 200
	var seconds: float = 15.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			dir = "res://maps".path_join(arg.trim_prefix("--map="))
		elif arg.begins_with("--weight="):
			weight = int(arg.trim_prefix("--weight="))
		elif arg.begins_with("--seconds="):
			seconds = float(arg.trim_prefix("--seconds="))
	var map: GameMap = MapLoader.load_map(dir)
	map.config.weight_cap = maxi(map.config.weight_cap, weight + 20)
	var sim: Simulation = Simulation.new(map, 1)
	sim.squad_world()
	Loadout.starter(map.config.deck_size, GeneralCatalog.shared()).start_side(sim, GameMap.Side.PLAYER)
	AiPlayer.setup(sim, GameMap.Side.ENEMY, 1)
	sim.soldier_world.soldiers.clear()
	sim.soldier_world.squads.clear()
	sim.soldier_world.vehicles.clear()
	var next: int = 0
	var steps: Array[float] = []
	while sim.tick < seconds * Simulation.TICK_RATE and sim.winner == Simulation.NO_WINNER:
		if sim.tick >= next:
			next = sim.tick + Fight.TOP_UP
			Fight.top_up(sim, weight)
		if sim.tick == Fight.WARM_UP:
			sim.profile = true
			sim.soldier_world.profile = true
		var t0: int = Time.get_ticks_usec()
		sim.step()
		if sim.tick > Fight.WARM_UP:
			steps.append((Time.get_ticks_usec() - t0) / 1000.0)
		if sim.tick % HASH_EVERY == 0:
			print("tick %d hash %d" % [sim.tick, sim.state_hash()])
	Fight._report("tick", steps)
	var parts: PackedStringArray = []
	for p: StringName in sim.profile_us:
		parts.append("%s %.1f (worst %.0f)" % [p, sim.profile_us[p] / 1000.0 / steps.size(), sim.profile_worst_us[p] / 1000.0])
	print("of a tick, avg ms: " + ", ".join(parts))
	parts.clear()
	for i: int in SoldierWorld.PHASES.size():
		parts.append("%s %.1f (worst %.0f)" % [SoldierWorld.PHASES[i], sim.soldier_world.phase_us[i] / 1000.0 / steps.size(), sim.soldier_world.phase_worst_us[i] / 1000.0])
	print("of the soldier world: " + ", ".join(parts))
	quit()
