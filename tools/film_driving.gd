extends SceneTree
## Films how vehicles drive (Driving, VehicleRide), with the match's own rules:
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_driving.gd -- <scene> [seconds]
## Scenes: `turn` (wheels and tracks sent to a place behind them), `street`
## (turning round between houses), `slope` (up and down a hillside).

var _main: Node
var _frames: int = 0
var _scene: String = "turn"
var _seconds: float = 14.0
var _cars: Array[CombatVehicle] = []
var _back: Array[Vector2] = []
var _wide_m: float = 200.0
var _look: Vector2 = Vector2.INF


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_scene = args[0] if args.size() > 0 else _scene
	_seconds = float(args[1]) if args.size() > 1 else _seconds
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR if _scene == "turn" else "res://maps/heyi" if _scene == "street" else "res://maps/hegu288"
	_main.sim_seed = 3
	_main.style.fog_unexplored = 0.0
	_main.style.fog_explored = 0.0
	root.add_child(_main)
	root.gui_disable_input = true


func _begin() -> void:
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	(_main._hud as CanvasLayer).process_mode = Node.PROCESS_MODE_DISABLED
	_main._order_marks.visible = false
	var mpc: float = map.config.meters_per_cell
	# Closer than a player can go, to see wheels and tracks.
	_main._battle3d.camera.max_px_per_cell = 400.0
	match _scene:
		"turn":
			var mid: Vector2 = Vector2(CombatLab.X0 + 90.0, 54.0) * mpc
			var cards: Array[StringName] = [&"scout_car", &"apc", &"tank", &"mrl"]
			for i: int in cards.size():
				_add(cards[i], mid + Vector2(40.0, -63.0 + 42.0 * i), Vector2.RIGHT, mid + Vector2(-110.0, -63.0 + 42.0 * i))
			_wide_m = 230.0
		"street":
			var at: Vector2i = _street(map)
			var p: Vector2 = (Vector2(at) + Vector2(0.5, 0.5)) * mpc
			print("FILM street at ", at)
			_add(&"apc", p, Vector2.RIGHT, p + Vector2(-5.0 * mpc, 0.0))
			_wide_m = 150.0
		"slope":
			var line: PackedVector2Array = _hillside(map)
			print("FILM slope ", line)
			var d: Vector2 = (line[1] - line[0]).normalized()
			var cards: Array[StringName] = [&"tank", &"scout_car"]
			for i: int in 2:
				var off: Vector2 = d.orthogonal() * (22.0 * (i * 2 - 1))
				_add(cards[i], line[0] + off, d, line[1] + off)
			_wide_m = 170.0
			# From the side, to see them tilt.
			_main._battle3d.camera.set_yaw(atan2(d.x, d.y) + PI * 0.5)


func _add(card: StringName, at: Vector2, way: Vector2, to: Vector2) -> void:
	var v: CombatVehicle = _main.sim.squad_world().add_vehicle(GameMap.Side.PLAYER, at, card)
	v.speed_mps = v.type.field_mps()
	v.facing = way
	v.turret = way
	v.mg_way = way
	_cars.append(v)
	_back.append(to)


## An open cell where a wheeled vehicle looking east has no room to swing
## round either way, but the way west is open.
func _street(map: GameMap) -> Vector2i:
	var mpc: float = map.config.meters_per_cell
	for y: int in range(10, map.height - 10):
		for x: int in range(10, map.width - 10):
			var p: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * mpc
			if not Traffic.wide_ok(map, p + Vector2(1.5 * mpc, 0.0), p - Vector2(5.0 * mpc, 0.0)):
				continue
			if not Traffic.line_ok(map, p, p + Vector2(0.0, -1.5 * mpc), true) and not Traffic.line_ok(map, p, p + Vector2(0.0, 1.5 * mpc), true) \
					and map.terrain_at(Vector2i(x, y - 1)) == Terrain.Type.BUILDING:
				return Vector2i(x, y)
	return Vector2i(map.width / 2, map.height / 2)


## The two ends of a straight drive with the most up and down on open ground.
func _hillside(map: GameMap) -> PackedVector2Array:
	var field: HeightField = _main._battle3d.terrain.field
	var mpc: float = map.config.meters_per_cell
	var best: float = 0.0
	var out: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ONE])
	for y: int in range(20, map.height - 20, 5):
		for x: int in range(20, map.width - 20, 5):
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)] as Array[Vector2i]:
				var climb: float = 0.0
				var ok: bool = true
				var last: float = INF
				for k: int in 15:
					for side: int in [-2, -1, 0, 1, 2] as Array[int]:
						var c: Vector2i = Vector2i(x, y) + d * k + Vector2i(d.y, d.x) * side
						ok = ok and map.terrain_at(c) == Terrain.Type.PLAIN and (k == 0 or Movement.can_step(map, c - d, c, true))
					if not ok:
						break
					var h: float = field.stand_at(Vector2(x, y) + Vector2(d) * k + Vector2(0.5, 0.5))
					climb += absf(h - last) if last != INF else 0.0
					last = h
				if ok and climb > best:
					best = climb
					out = PackedVector2Array([(Vector2(x, y) + Vector2(0.5, 0.5)) * mpc, (Vector2(x, y) + Vector2(d) * 14.0 + Vector2(0.5, 0.5)) * mpc])
	print("FILM climbs %.2f cells" % best)
	return out


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 12:
		_begin()
	if _frames <= 12 or _cars.is_empty():
		return false
	if _frames == 40:
		for i: int in _cars.size():
			_main.sim.squad_world().order_vehicle_move(_cars[i], _back[i])
	_main._battle3d._soldiers.shown = Callable()
	var mid: Vector2 = Vector2.ZERO
	for v: CombatVehicle in _cars:
		mid += v.ground_pos() / _cars.size()
	if _scene == "slope":
		# The hill lifts them up the screen.
		mid += ViewMath3D.screen_to_ground(Vector2(0.0, -48.0), _main._battle3d.camera.yaw)
	_look = mid if _look == Vector2.INF else _look.lerp(mid, 0.06)
	_main.view.frame(_look / _main.map.config.meters_per_cell * _main.style.cell_px, _wide_m / _main.map.config.meters_per_cell * _main.style.cell_px)
	return _frames > _seconds * 30.0
