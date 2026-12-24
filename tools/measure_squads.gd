extends SceneTree
## Cost of squads and vehicles in a real match (逐兵班接進正式對局, perf gate:
## 400 soldiers under 16 ms a tick):
##   godot --headless --path . --script res://tools/measure_squads.gd -- res://maps/hegu 22 6 60 [tactics]
## Fields `squads` rifle squads and `sections` tank sections per side facing
## each other across the map's middle, orders both sides at each other and
## times every tick for `seconds`, with the soldier world's own phases and
## the cross fire with card units broken out. `tactics` 0 turns Tactics off
## for both sides, to compare.

const PHASES: Array[String] = ["paths", "move", "think", "hash", "soldiers", "vehicle fire", "leaders"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var squads: int = int(args[1]) if args.size() > 1 else 22
	var sections: int = int(args[2]) if args.size() > 2 else 6
	var seconds: float = float(args[3]) if args.size() > 3 else 60.0
	var map: GameMap = MapLoader.load_map(dir)
	map.config.weight_cap = 100000
	var sim: Simulation = Simulation.new(map, 11)
	for side: int in 2:
		sim.setup_side(side, DeckStore.ai_deck(map.config.deck_size))
	var mid: Vector2 = (sim.home_centre(0) + sim.home_centre(1)) * 0.5
	for side: int in 2:
		var from: Vector2 = sim.home_centre(side).lerp(mid, 0.95)
		var ids: PackedInt32Array = PackedInt32Array()
		var n: int = 0
		for off: Vector2i in Simulation.slot_offsets(400):
			if n >= squads + sections:
				break
			var c: Vector2i = Vector2i(from.floor()) + off * 2
			var card: StringName = &"infantry" if n < squads else &"tank"
			if not map.in_bounds(c) or not Movement.passable(map, c, card == &"tank"):
				continue
			var e: GroupUnit = sim.field_card(card, side, c)
			if e != null:
				ids.append(e.id)
				n += 1
		sim.issue(SimCommand.move(side, ids, Vector2i(mid.floor())))
	var w: SoldierWorld = sim.soldier_world
	if args.size() > 4 and args[4] == "0":
		w.tactics = [false, false]
	w.profile = true
	sim.profile = true
	print("soldiers %d, vehicles %d" % [w.soldiers.size(), w.vehicles.size()])
	var total: int = 0
	var worst: int = 0
	var worst_tick: int = 0
	var cross: int = 0
	var cross_worst: int = 0
	var over: int = 0
	var ticks: int = roundi(seconds * Simulation.TICK_RATE)
	for i: int in ticks:
		var t0: int = Time.get_ticks_usec()
		sim.step()
		var dt: int = Time.get_ticks_usec() - t0
		total += dt
		if dt > worst:
			worst = dt
			worst_tick = sim.tick
		if dt > 16000:
			over += 1
		var c0: int = Time.get_ticks_usec()
		sim.cross_fire.update()
		var cd: int = Time.get_ticks_usec() - c0
		cross += cd
		cross_worst = maxi(cross_worst, cd)
	var alive: int = 0
	for s: Soldier in w.soldiers:
		if s.state != Soldier.State.DEAD:
			alive += 1
	print("after %.0f s: %d soldiers alive, %d shots, %d hits" % [seconds, alive, w.shots_fired, w.hits])
	print("whole step: avg %.2f ms, worst %.2f ms (tick %d), %d ticks over 16 ms" % [
		total / float(ticks) / 1000.0, worst / 1000.0, worst_tick, over])
	print("cross fire (timed again): avg %.3f ms, worst %.3f ms" % [cross / float(ticks) / 1000.0, cross_worst / 1000.0])
	for p: int in PHASES.size():
		print("  %s: avg %.3f ms, worst %.3f ms" % [PHASES[p], w.phase_us[p] / float(ticks) / 1000.0, w.phase_worst_us[p] / 1000.0])
	for part: StringName in sim.profile_us:
		print("  match %s: avg %.3f ms, worst %.3f ms" % [part, sim.profile_us[part] / float(ticks) / 1000.0, sim.profile_worst_us[part] / 1000.0])
	sim.dispose()
	quit()
