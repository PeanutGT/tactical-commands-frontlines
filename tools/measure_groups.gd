extends SceneTree
## Tick cost with many units under generals (caution note for PRs #16 and #19):
##   godot --headless --path . --script res://tools/measure_groups.gd -- res://maps/hegu 45 3
## Puts `per_side` units on each side near its spawn (the weight cap lifted so
## they all fit), splits the player's over five groups and gives every group
## a general's order every 20 s (attack, flank, defend, screen in turn, all
## at once), while the AI plays the other side. Times each tick (simulation,
## influence map, generals and the AI) and the ticks the generals think on.

const TYPES: Array[StringName] = [&"infantry", &"infantry", &"tank", &"apc", &"mortar", &"scout_car", &"engineer", &"ifv", &"javelin"]
const ORDERS: Array[GroupOrder.Kind] = [GroupOrder.Kind.ATTACK, GroupOrder.Kind.FLANK, GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN]
const ORDER_EVERY_SEC: int = 20


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var per_side: int = int(args[1]) if args.size() > 1 else 45
	var minutes: float = float(args[2]) if args.size() > 2 else 3.0
	var map: GameMap = MapLoader.load_map(dir)
	map.config.weight_cap = 10000
	var sim: Simulation = Simulation.new(map, 7)
	var lineup: Array[StringName] = Army.default_lineup(GeneralCatalog.shared())
	sim.setup_army(GameMap.Side.PLAYER, lineup, Army.even_caps(map.config.weight_cap, lineup.size()))
	sim.setup_side(GameMap.Side.PLAYER, DeckStore.ai_deck(map.config.deck_size))
	sim.setup_side(GameMap.Side.ENEMY, DeckStore.ai_deck(map.config.deck_size))
	var ai: AiPlayer = AiPlayer.new(sim, GameMap.Side.ENEMY, AiPlayer.Difficulty.HARD, 107)
	var army: Army = sim.armies[GameMap.Side.PLAYER]
	for side: int in 2:
		var centre: Vector2i = Vector2i(sim.home_centre(side).round())
		var placed: int = 0
		for off: Vector2i in Simulation.slot_offsets(per_side * 6):
			if placed >= per_side:
				break
			var type: UnitType = UnitType.of(TYPES[placed % TYPES.size()])
			var c: Vector2i = centre + off * 2
			if not Movement.passable(map, c, type.vehicle):
				continue
			var u: SimUnit = sim.spawn(type, side, c)
			if side == GameMap.Side.PLAYER:
				army.assign(u, placed % army.group_count(), 0, sim.units)
			placed += 1
	var target: Vector2i = Vector2i(sim.home_centre(GameMap.Side.ENEMY).round())
	var mid: Vector2i = Vector2i(((sim.home_centre(0) + sim.home_centre(1)) * 0.5).round())
	var ticks: int = int(minutes * 60.0 * Simulation.TICK_RATE)
	var times: PackedInt32Array = PackedInt32Array()
	var leader_times: PackedInt32Array = PackedInt32Array()
	var order_times: PackedInt32Array = PackedInt32Array()
	var most: int = 0
	while sim.tick < ticks and sim.winner == Simulation.NO_WINNER:
		var ordering: bool = sim.tick % (ORDER_EVERY_SEC * Simulation.TICK_RATE) == 0
		if ordering:
			var kind: GroupOrder.Kind = ORDERS[(sim.tick / (ORDER_EVERY_SEC * Simulation.TICK_RATE)) % ORDERS.size()]
			for g: int in army.group_count():
				sim.issue(SimCommand.group_order(GameMap.Side.PLAYER, g, kind, mid if kind == GroupOrder.Kind.DEFEND else target))
		var t0: int = Time.get_ticks_usec()
		sim.step()
		ai.update()
		var dt: int = Time.get_ticks_usec() - t0
		times.append(dt)
		if (sim.tick - 1) % (ORDER_EVERY_SEC * Simulation.TICK_RATE) == 0:
			order_times.append(dt)
			if OS.get_environment("MEASURE_VERBOSE") != "":
				print("    order at %.0f s: %.0f ms" % [sim.tick / float(Simulation.TICK_RATE), dt / 1000.0])
		elif sim.tick % GeneralRules.LEADER_TICKS == GeneralRules.LEADER_PHASE:
			leader_times.append(dt)
		var alive: int = 0
		for u: SimUnit in sim.units:
			if u.is_alive():
				alive += 1
		most = maxi(most, alive)
	print("%s %dx%d, %d units a side at start, up to %d alive, %.1f min played" % [dir, map.width, map.height,
		per_side, most, sim.tick / float(Simulation.TICK_RATE) / 60.0])
	_report("every tick (sim + influence + generals + AI)", times)
	_report("ticks the generals think on", leader_times)
	_report("ticks all five groups got a new order", order_times)
	quit()


static func _report(label: String, us: PackedInt32Array) -> void:
	if us.is_empty():
		return
	var sorted: PackedInt32Array = us.duplicate()
	sorted.sort()
	var total: int = 0
	for v: int in us:
		total += v
	print("  %s: mean %.2f ms, p95 %.1f ms, p99 %.1f ms, worst %.1f ms (%d ticks)" % [label, total / 1000.0 / us.size(),
		sorted[int(sorted.size() * 0.95)] / 1000.0, sorted[int(sorted.size() * 0.99)] / 1000.0, sorted[-1] / 1000.0, us.size()])
