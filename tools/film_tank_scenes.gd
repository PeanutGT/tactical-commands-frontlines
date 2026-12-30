extends SceneTree
## Films a detailed vehicle (the main battle tank by default) in short scenes of a match (see also
## film_tank.gd):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_tank_scenes.gd -- <scene> [vehicle]
## Scenes: drive (a winding way, close to the tracks), hatch (the commander
## goes in when an enemy comes and out again after), gun (the main gun close
## up), battle (tanks of both sides), zoom (from far away to close up).

const FROM: Vector2 = Vector2(24.0, 62.0)
const SECONDS: Dictionary[String, float] = {"drive": 13.0, "hatch": 17.0, "gun": 10.0, "battle": 15.0, "zoom": 10.0}

var _main: Node
var _frames: int = 0
var _time: float = 0.0
var _scene: String = "drive"
var _card: StringName = &"tank"
var _cars: Array[CombatVehicle] = []
var _foes: Array[CombatVehicle] = []
var _way: Array[Vector2] = []
var _look: Vector2 = Vector2.INF
var _mpc: float = 20.0
var _world: SoldierWorld


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_scene = args[0]
	if args.size() > 1:
		_card = StringName(args[1])
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR
	_main.sim_seed = 3
	_main.style.fog_unexplored = 0.0
	_main.style.fog_explored = 0.0
	root.add_child(_main)
	root.gui_disable_input = true


## A lone tank of `side` at `at` (cells), looking along `way`.
func _tank(side: int, at: Vector2, way: Vector2) -> CombatVehicle:
	var section: Array[CombatVehicle] = _world.add_section(side, at * _mpc, _card)
	for i: int in range(1, section.size()):
		_world.vehicles.erase(section[i])
	var v: CombatVehicle = section[0]
	v.facing = way.normalized()
	v.turret = v.facing
	v.mg_way = v.facing
	return v


func _begin() -> void:
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	(_main._hud as CanvasLayer).process_mode = Node.PROCESS_MODE_DISABLED
	_main._order_marks.visible = false
	_mpc = map.config.meters_per_cell
	_world = _main.sim.squad_world()
	var at: Vector2 = Vector2(CombatLab.X0, 0.0) + FROM
	match _scene:
		"drive":
			_cars.append(_tank(GameMap.Side.PLAYER, at, Vector2.RIGHT))
			_way = [at + Vector2(3.0, 0.0), at + Vector2(5.0, -2.5), at + Vector2(8.0, -2.0), at + Vector2(9.5, 1.0)]
		"battle":
			for i: int in 5:
				_cars.append(_tank(GameMap.Side.PLAYER, at + Vector2(-2.0 - 0.8 * (i % 2), -4.0 + 2.1 * i), Vector2.RIGHT))
				_world.order_vehicle_move(_cars[i], (at + Vector2(1.5 - 0.8 * (i % 2), -4.0 + 2.1 * i)) * _mpc)
			for i: int in 4:
				var foe: CombatVehicle = _tank(GameMap.Side.ENEMY, at + Vector2(9.5 + 0.7 * (i % 2), -3.0 + 2.1 * i), Vector2.DOWN if i % 2 else Vector2.UP)
				foe.hp *= 0.4
				_foes.append(foe)
		_:
			_cars.append(_tank(GameMap.Side.PLAYER, at, Vector2.RIGHT))
			if _scene == "gun":
				_add_foe(Vector2(110.0, 20.0))


## A carrier that takes any number of hits and does not shoot back.
func _add_foe(off: Vector2) -> void:
	var foe: CombatVehicle = _world.add_vehicle(GameMap.Side.ENEMY, _cars[0].ground_pos() + off, &"apc")
	foe.hp = 100000.0
	foe.weapon = null
	foe.facing = Vector2.UP
	_foes.append(foe)


func _act() -> void:
	if _scene == "drive" and not _way.is_empty() and (_frames == 5 or _cars[0].ground_pos().distance_to(_way[0] * _mpc) < 14.0):
		if _frames != 5:
			_way.pop_front()
		if not _way.is_empty():
			_world.order_vehicle_move(_cars[0], _way[0] * _mpc)
	if _scene == "hatch":
		if _foes.is_empty() and _time > 3.0:
			_add_foe(Vector2(100.0, 70.0))
		elif _time > 7.5 and _foes.size() == 1 and _world.vehicles.has(_foes[0]):
			_world.remove_vehicle(_foes[0])


func _process(delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	if _frames <= 4:
		return false
	_time += delta
	_act()
	_main._battle3d._soldiers.shown = Callable()
	_main._battle3d._rounds.shown = Callable()
	var mid: Vector2 = Vector2.ZERO
	for v: CombatVehicle in _cars:
		mid += v.ground_pos() / _mpc / _cars.size()
	var wide: float = 3.2
	var yaw: float = 0.75
	var up: float = 0.3
	match _scene:
		"drive":
			wide = 2.7
			yaw = 0.35
		"hatch":
			wide = 1.7
			yaw = 0.5
			up = 0.25
		"gun":
			wide = 2.3
			yaw = -0.35
			mid += Vector2(0.45, 0.0)
		"battle":
			wide = 14.0
			yaw = 0.0
			up = 0.05
			mid = (Vector2(CombatLab.X0, 0.0) + FROM) + Vector2(4.3, 0.3)
		"zoom":
			var f: float = smoothstep(1.0, 8.0, _time)
			wide = 60.0 * pow(3.0 / 60.0, f)
			up = 0.3 * f
	_look = mid if _look == Vector2.INF else _look.lerp(mid, 1.0 - exp(-4.0 * delta))
	var rig: CameraRig3D = _main._battle3d.camera
	rig.max_px_per_cell = 900.0
	rig.set_yaw(yaw)
	rig.frame(_look + ViewMath3D.screen_to_ground(Vector2(0.0, wide * up), yaw), wide)
	return _time > SECONDS[_scene]
