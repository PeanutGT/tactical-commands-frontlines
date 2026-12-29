extends SceneTree
## Vehicles over every bridge of a map, both ways at once, on their own ground
## speeds: how many get across, how long it takes, how far they slid sideways
## and how long they needed help (Driving):
##   godot --headless --path . --script res://tools/measure_driving.gd -- [res://maps/heyi] [seconds]

const CARDS: Array[StringName] = [&"scout_car", &"tank", &"apc", &"mrl"]
const AWAY_M: float = 170.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var map: GameMap = MapLoader.load_map(args[0] if args.size() > 0 else "res://maps/heyi")
	var limit: float = float(args[1]) if args.size() > 1 else 120.0
	var sim: Simulation = Simulation.new(map, 5)
	var w: SoldierWorld = sim.squad_world()
	var cars: Array[CombatVehicle] = []
	var bridge_of: PackedInt32Array = PackedInt32Array()
	var mpc: float = map.config.meters_per_cell
	for b: int in map.bridges.size():
		var mid: Vector2 = Vector2.ZERO
		for c: Vector2i in map.bridges[b].cells:
			mid += (Vector2(c) + Vector2(0.5, 0.5)) * mpc
		mid /= map.bridges[b].cells.size()
		var along: Vector2 = Bridges3D.heading(map, map.bridges[b]).normalized()
		for i: int in CARDS.size() * 2:
			var from: float = -1.0 if i % 2 == 0 else 1.0
			var row: Vector2 = along.orthogonal() * (18.0 if i % 4 < 2 else -18.0)
			var v: CombatVehicle = w.add_vehicle(0, SquadLeader._spot_near(w, mid + along * from * (AWAY_M + 40.0 * (i / 4)) + row, true, {}), CARDS[i / 2])
			v.speed_mps = v.type.field_mps()
			w.order_vehicle_move(v, SquadLeader._spot_near(w, mid - along * from * (AWAY_M + 40.0 * (i / 4)) + row, true, {}))
			cars.append(v)
			bridge_of.append(b)
	var rolled: float = 0.0
	var aside: float = 0.0
	var helped: int = 0
	var by_card: Dictionary[StringName, Vector2] = {}
	var took: PackedFloat64Array = PackedFloat64Array()
	took.resize(cars.size())
	for t: int in roundi(limit * SoldierRules.TICK_RATE):
		var was: PackedVector2Array = PackedVector2Array()
		for v: CombatVehicle in cars:
			was.append(v.ground_pos() - v.facing * axle(v))
		w.step()
		for i: int in cars.size():
			var v: CombatVehicle = cars[i]
			var d: Vector2 = v.ground_pos() - v.facing * axle(v) - was[i]
			rolled += absf(d.dot(v.facing))
			aside += absf(d.cross(v.facing))
			var kind: Vector2 = by_card.get(v.type.id, Vector2.ZERO)
			by_card[v.type.id] = kind + Vector2(absf(d.dot(v.facing)), absf(d.cross(v.facing)))
			if v.get(&"assist_until") != null and int(v.get(&"assist_until")) > w.tick:
				helped += 1
			if v.moving or v.needs_path:
				took[i] = t * SoldierRules.TICK_SEC
	var late: PackedStringArray = PackedStringArray()
	var sum: float = 0.0
	for i: int in cars.size():
		sum += took[i]
		if cars[i].moving or cars[i].needs_path:
			late.append("%s on bridge %d at %s" % [cars[i].type.id, bridge_of[i], cars[i].ground_pos().round()])
	print("%s: %d vehicles over %d bridges, %d late %s, %.0f s each, %.1f km rolled, %.1f %% sideways, helped %.1f s in all" % [
		args[0] if args.size() > 0 else "heyi", cars.size(), map.bridges.size(), late.size(), late, sum / maxi(1, cars.size()), rolled / 1000.0, 100.0 * aside / maxf(1.0, rolled), helped * SoldierRules.TICK_SEC])
	for c: StringName in by_card:
		print("  %s: %.1f %% sideways" % [c, 100.0 * by_card[c].y / maxf(1.0, by_card[c].x)])
	sim.dispose()
	quit()


## The point that should only ever roll along the hull: the rear axles.
static func axle(v: CombatVehicle) -> float:
	return (v.get(&"wheels") as Vector2).y if v.get(&"wheels") != null else 0.0
