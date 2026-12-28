extends SceneTree
## Campaign level 1: how long three trucks take over the one-lane bridge at
## the dam, sent off spread out and in a column (VehicleColumn).
##   godot --headless --path . --script res://tools/measure_crossing.gd
## With `-- wide` also over the bridge of the match map, two cells wide.

const TO: Vector2i = Vector2i(31, 99)
## North of this row (cells) a truck is over the bridge.
const OVER_Y: float = 104.0
const LIMIT_SEC: int = 120
const STARTS: Dictionary[String, Array] = {
	"at the village edge": [Vector2i(29, 113), Vector2i(28, 115), Vector2i(27, 117)],
	"side by side before the bridge": [Vector2i(29, 108), Vector2i(31, 108), Vector2i(33, 108)],
	"from three sides": [Vector2i(27, 106), Vector2i(31, 111), Vector2i(35, 109)],
}


func _initialize() -> void:
	print("truck half size ", UnitModels.car(UnitType.TRUCK).hull.get_aabb().size * 0.5 * Soldiers3D.CAR_SCALE)
	for lane: String in ["hegu288_crossing", "hegu288"]:
		if lane != "hegu288_crossing" and not OS.get_cmdline_user_args().has("wide"):
			continue
		for start: String in STARTS:
			_run(lane, start, 1, false)
			_run(lane, start, 3, false)
			_run(lane, start, 3, true)
	quit()


func _run(dir: String, start: String, n: int, column: bool) -> void:
	var map: GameMap = MapLoader.load_map("res://maps/" + dir)
	var sim: Simulation = Simulation.new(map, 1)
	var mpc: float = map.config.meters_per_cell
	var cars: Array[CombatVehicle] = []
	var ids: PackedInt32Array = PackedInt32Array()
	for i: int in n:
		var v: CombatVehicle = sim.spawn_section(UnitType.of(UnitType.TRUCK), GameMap.Side.PLAYER, STARTS[start][i])[0]
		v.facing = Vector2.UP
		cars.append(v)
		ids.append(v.id)
	if column:
		sim.issue(SimCommand.vehicle_column(GameMap.Side.PLAYER, ids, true))
	sim.issue(SimCommand.move(GameMap.Side.PLAYER, ids, TO))
	var over: Array[float] = []
	var stood: Array[float] = []
	var done: Array[float] = []
	for i: int in n:
		over.append(-1.0)
		stood.append(0.0)
		done.append(-1.0)
	var slips: int = 0
	for t: int in LIMIT_SEC * Simulation.TICK_RATE:
		var was: Array[Vector2] = []
		for v: CombatVehicle in cars:
			was.append(v.ground_pos())
		sim.step()
		var going: int = 0
		for i: int in n:
			var v: CombatVehicle = cars[i]
			var now: float = float(t + 1) / Simulation.TICK_RATE
			slips += int(v.slip_until == v.gain_tick + roundi(Traffic.SLIP_SEC * Simulation.TICK_RATE) and v.gain_tick == sim.tick)
			if over[i] < 0.0 and v.ground_pos().y / mpc < OVER_Y:
				over[i] = now
			if v.moving or v.needs_path or v.back_to != Vector2.INF:
				going += 1
				done[i] = now
				if over[i] < 0.0 and v.ground_pos().distance_to(was[i]) < 0.05:
					stood[i] += Simulation.TICK_SEC
		if going == 0 and t > 20:
			break
	print("%s | %s | %d %s | over %s | stood before the bridge %s | stopped %s | slipped through %d" % [
		dir, start, n, "column" if column else "spread", over, stood.map(func(x: float) -> float: return snappedf(x, 0.1)), done, slips])
	sim.dispose()
