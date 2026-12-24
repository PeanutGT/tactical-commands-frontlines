extends SceneTree
## How long units take to cross a map with no enemy about:
##   godot --headless --path . --script res://tools/measure_walk.gd -- [res://maps/hegu] [infantry] [5]
## Sends one unit of the card from the player's HQ to each of the nearest
## points (5 unless given; the enemy HQ counts as one), all in one world, and prints for each the straight distance, the
## way covered, the time and the average speed.

const LIMIT_SEC: float = 1800.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var card: StringName = StringName(args[1]) if args.size() > 1 else &"infantry"
	var map: GameMap = MapLoader.load_map(dir)
	var mpc: float = map.config.meters_per_cell
	var sim: Simulation = Simulation.new(map, 1)
	var from: Vector2 = sim.home_centre(GameMap.Side.PLAYER) * mpc
	var goals: Array[Vector2] = [sim.home_centre(GameMap.Side.ENEMY) * mpc]
	for g: CellGroup in map.pois:
		goals.append(g.center * mpc)
	goals.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(from) < b.distance_to(from))
	goals = goals.slice(0, int(args[2]) if args.size() > 2 else 5)
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	var units: Array[GroupUnit] = []
	for to: Vector2 in goals:
		if Simulation.is_squad_card(card):
			var sq: Squad = w.add_squad(GameMap.Side.PLAYER, from)
			w.order_move(sq, to)
			units.append(sq)
		else:
			var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, from, card)
			w.order_vehicle_move(v, to)
			units.append(v)
	var covered: PackedFloat64Array = PackedFloat64Array()
	covered.resize(units.size())
	var done: PackedFloat64Array = PackedFloat64Array()
	done.resize(units.size())
	var left: int = units.size()
	while left > 0 and w.tick < roundi(LIMIT_SEC * SoldierRules.TICK_RATE):
		var was: Array[Vector2] = []
		for u: GroupUnit in units:
			was.append(_at(u))
		w.step()
		for i: int in units.size():
			covered[i] += was[i].distance_to(_at(units[i]))
			if done[i] == 0.0 and not units[i].get(&"moving") and not units[i].get(&"needs_path"):
				done[i] = w.tick * SoldierRules.TICK_SEC
				left -= 1
	print("%s on %s (%d x %d cells of %.0f m)" % [card, dir, map.width, map.height, mpc])
	for i: int in units.size():
		var sec: float = done[i] if done[i] > 0.0 else LIMIT_SEC
		print("  %5.0f m straight, %5.0f m covered: %4.0f s, %.2f m/s, %.0f m off" % [from.distance_to(goals[i]), covered[i], sec,
			covered[i] / sec, _at(units[i]).distance_to(goals[i])])
	quit()


func _at(u: GroupUnit) -> Vector2:
	return (u as Squad).anchor if u is Squad else (u as CombatVehicle).ground_pos()
