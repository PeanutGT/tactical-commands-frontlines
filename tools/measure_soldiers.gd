extends SceneTree
## Individual-soldier tick cost (docs/soldiers_supply.md, task 0):
##   godot --headless --path . --script res://tools/measure_soldiers.gd -- res://maps/hegu 200 180
## Arguments: map folder, entities per side (soldiers + vehicles), seconds of
## simulated time. Each side gets squads of 9 and one vehicle per 20
## entities, lined up between its spawn and the middle of the map, then
## ordered across so the two sides meet and fight. Prints the step time
## (average, 99th percentile, worst), the share spent on path searches, the
## memory the world added and how the battle went. A fourth argument
## `groups` also gives both sides five generals and spreads every squad and
## vehicle over their groups (the map's weight cap raised to fit them all),
## so the group bonus refresh is measured too. `orders` does the same and
## then has the generals lead: every enemy group attacks the middle, the
## player's groups take turns attacking, defending, screening, flanking and
## standing by there, so the generals' placing, regrouping and reports
## (SquadLeader) are measured as well.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var per_side: int = int(args[1]) if args.size() > 1 else 200
	var seconds: float = float(args[2]) if args.size() > 2 else 180.0
	var map: GameMap = MapLoader.load_map(dir)
	var mem0: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var t_setup: int = Time.get_ticks_usec()
	var w: SoldierWorld = SoldierBattle.make(map, per_side, 7)
	if args.size() > 3 and (args[3] == "groups" or args[3] == "orders"):
		_make_groups(w)
	if args.size() > 3 and args[3] == "orders":
		_give_orders(w)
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
	if w.armies[0] != null:
		print("reports: player %d, enemy %d; falling back now %d" % [w.armies[0].reports.size(), w.armies[1].reports.size(),
			w.armies[0].falling_back.size() + w.armies[1].falling_back.size()])
	w.dispose()
	quit()


func _give_orders(w: SoldierWorld) -> void:
	var middle: Vector2i = w.map.cell_of_m(w.home_m(GameMap.Side.PLAYER).lerp(w.home_m(GameMap.Side.ENEMY), 0.5))
	var kinds: Array[GroupOrder.Kind] = [GroupOrder.Kind.ATTACK, GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN,
		GroupOrder.Kind.FLANK, GroupOrder.Kind.STANDBY]
	for g: int in w.armies[GameMap.Side.ENEMY].group_count():
		w.group_order(GameMap.Side.ENEMY, g, GroupOrder.Kind.ATTACK, middle)
		w.group_order(GameMap.Side.PLAYER, g, kinds[g], middle)
	print("orders: enemy attacks %s, player groups %s" % [middle, kinds.map(func(k: GroupOrder.Kind) -> String: return GroupOrder.NAMES[k])])


## Five default generals per side; squads and vehicles dealt round-robin
## over the groups, with caps big enough to take them all.
func _make_groups(w: SoldierWorld) -> void:
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	var lineup: Array[StringName] = Army.default_lineup(catalog)
	var heaviest: int = maxi(w.field_weight(GameMap.Side.PLAYER), w.field_weight(GameMap.Side.ENEMY))
	# Room for every member plus each general's extra weight per member.
	var cap: int = heaviest * 2
	w.map.config.weight_cap = cap * lineup.size()
	for side: int in [GameMap.Side.PLAYER, GameMap.Side.ENEMY]:
		w.setup_army(side, lineup, Army.even_caps(w.map.config.weight_cap, lineup.size()), catalog)
		var g: int = 0
		for e: GroupUnit in w.group_units():
			if e.side == side:
				w.assign(side, e.id, g % lineup.size())
				g += 1
	print("groups: %d members in groups" % (w.armies[0].group_of.size() + w.armies[1].group_of.size()))
