extends SceneTree
## Cost of the battle score and outcome (docs/core_redesign.md sections 2-3):
##   godot --headless --path . --script res://tools/measure_battle.gd -- res://maps/hegu 15 7 [objects|generals]
## Plays AI against AI (map, minutes, seed) and times, once a second, a
## second Battle fed the same match (what the simulation runs every second)
## and the supply link check on its own with its cache cleared (the flood
## fill runs once per supply pass, about every 2 s, in the real game). Prints the whole step's cost, how
## the match ended, and the score. With `objects`,
## each side starts with one of every object card built in its spawn zone
## (the AI does not play object cards yet), to time what objects add. With
## `generals`, both sides start from the AI's own 編成 (AiPlayer.setup:
## generals, deck with object cards, skill cards) instead of the
## old AI deck with no generals; the AI's own think is timed too.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var minutes: float = float(args[1]) if args.size() > 1 else 15.0
	var seed_value: int = int(args[2]) if args.size() > 2 else 7
	var map: GameMap = MapLoader.load_map(dir)
	var sim: Simulation = Simulation.new(map, seed_value)
	var mode: String = args[3] if args.size() > 3 else ""
	if mode == "generals":
		print("AI 編成 refused: %s" % str(AiPlayer.setup(sim, GameMap.Side.PLAYER, seed_value)
			+ AiPlayer.setup(sim, GameMap.Side.ENEMY, seed_value + 100)))
	else:
		sim.setup_side(GameMap.Side.PLAYER, DeckStore.ai_deck(map.config.deck_size))
		sim.setup_side(GameMap.Side.ENEMY, DeckStore.ai_deck(map.config.deck_size))
	if mode == "objects":
		print("objects placed: %d" % _place_objects(sim))
	var a: AiPlayer = AiPlayer.new(sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, seed_value)
	var b: AiPlayer = AiPlayer.new(sim, GameMap.Side.ENEMY, AiPlayer.Difficulty.HARD, seed_value + 100)
	var shadow: Battle = Battle.new(map)
	sim.profile = true
	var step_total: int = 0
	var step_worst: int = 0
	var battle_total: int = 0
	var battle_worst: int = 0
	var link_total: int = 0
	var link_worst: int = 0
	var ai_total: int = 0
	var ai_worst: int = 0
	var seconds: int = 0
	var forced_floods: int = 0
	var peak_men: int = 0
	var peak_cars: int = 0
	var ticks: int = int(minutes * 60.0 * Simulation.TICK_RATE)
	while sim.tick < ticks and sim.winner == Simulation.NO_WINNER:
		if sim.soldier_world != null and not sim.soldier_world.profile:
			sim.soldier_world.profile = true
		var t0: int = Time.get_ticks_usec()
		sim.step()
		var t1: int = Time.get_ticks_usec()
		a.update()
		b.update()
		var dt: int = Time.get_ticks_usec() - t0
		ai_total += Time.get_ticks_usec() - t1
		ai_worst = maxi(ai_worst, Time.get_ticks_usec() - t1)
		step_total += dt
		step_worst = maxi(step_worst, dt)
		if sim.tick % Simulation.TICK_RATE != 0:
			continue
		seconds += 1
		t0 = Time.get_ticks_usec()
		shadow.update(sim)
		dt = Time.get_ticks_usec() - t0
		battle_total += dt
		battle_worst = maxi(battle_worst, dt)
		# Forget the cached flood so this times the full work, not a cache hit.
		var floods_before: int = sim.supply.rear_floods
		sim.supply._rear_rev = [-1, -1]
		t0 = Time.get_ticks_usec()
		for side: int in 2:
			var held: Array[Vector2i] = []
			for i: int in sim.map.pois.size():
				if sim.poi_owner[i] == side:
					held.append(Vector2i(sim.map.pois[i].center.floor()))
			sim.supply.linked_to_rear(side, sim.rear_cells(side), held)
		dt = Time.get_ticks_usec() - t0
		forced_floods += sim.supply.rear_floods - floods_before
		link_total += dt
		link_worst = maxi(link_worst, dt)
		if sim.soldier_world != null:
			var men: int = 0
			for so: Soldier in sim.soldier_world.soldiers:
				if so.state != Soldier.State.DEAD:
					men += 1
			peak_men = maxi(peak_men, men)
			peak_cars = maxi(peak_cars, sim.vehicles_of(0).size() + sim.vehicles_of(1).size())
	var n: float = maxf(1.0, float(sim.tick))
	var s: float = maxf(1.0, float(seconds))
	var score: VictoryScore = sim.battle.score
	print("map %s seed %d: %.1f min, winner %d, end %s" % [dir, seed_value, sim.tick / 1200.0, sim.winner,
		Simulation.End.keys()[sim.end_reason]])
	print("points %.0f%%/%.0f%%, held %d/%d s, morale %.0f/%.0f" % [score.share[0] * 100.0, score.share[1] * 100.0,
		score.hold_ticks[0] / Simulation.TICK_RATE, score.hold_ticks[1] / Simulation.TICK_RATE, score.morale[0], score.morale[1]])
	for part: StringName in sim.profile_us:
		print("  match %s: avg %.3f ms, worst %.3f ms" % [part, sim.profile_us[part] / n / 1000.0, sim.profile_worst_us[part] / 1000.0])
	if sim.soldier_world != null:
		var names: Array[String] = ["paths", "move", "think", "hash", "soldiers", "vehicle fire", "leaders"]
		for p: int in names.size():
			print("  world %s: avg %.3f ms, worst %.3f ms" % [names[p], sim.soldier_world.phase_us[p] / n / 1000.0,
				sim.soldier_world.phase_worst_us[p] / 1000.0])
	print("soldiers alive at most %d, vehicles at most %d" % [peak_men, peak_cars])
	print("whole step + AI: avg %.3f ms, worst %.3f ms" % [step_total / n / 1000.0, step_worst / 1000.0])
	print("AI think only (both sides): avg %.3f ms, worst %.3f ms" % [ai_total / n / 1000.0, ai_worst / 1000.0])
	var counts: Dictionary = {}
	for c: SimCommand in sim.command_log:
		var k: String = "%s/%d" % [SimCommand.Kind.keys()[c.kind], c.side]
		counts[k] = counts.get(k, 0) + 1
	print("commands: %s" % str(counts))
	var objs: Array[int] = [0, 0]
	for u: SimUnit in sim.units:
		if u.type.is_object() and not u.is_blueprint():
			objs[u.side] += 1
	print("objects standing: %s, field weight %d / %d" % [str(objs), sim.field_weight(0), sim.field_weight(1)])
	print("battle update (once a second): avg %.3f ms, worst %.3f ms" % [battle_total / s / 1000.0, battle_worst / 1000.0])
	print("supply link flood, both sides, uncached: avg %.3f ms, worst %.3f ms" % [link_total / s / 1000.0, link_worst / 1000.0])
	print("floods the match itself ran: %d over %d supply passes" % [sim.supply.rear_floods - forced_floods, sim.supply.rebuilds])
	quit()


## One of every object card for each side, built, on free spawn-zone cells.
func _place_objects(sim: Simulation) -> int:
	var placed: int = 0
	for side: int in 2:
		var zone: CellGroup = sim.map.player_spawn if side == GameMap.Side.PLAYER else sim.map.enemy_spawn
		if zone == null:
			continue
		var cards: Array[StringName] = FieldObject.ids()
		for c: Vector2i in zone.cells:
			if cards.is_empty():
				break
			if ObjectWorks.can_place(sim, side, cards[0], c):
				ObjectWorks.finish(sim, ObjectWorks.place(sim, side, cards.pop_front(), c))
				placed += 1
	return placed
