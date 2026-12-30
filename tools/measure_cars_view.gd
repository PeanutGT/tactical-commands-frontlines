extends SceneTree
## Frame time of a crowd of one vehicle in the 3D view with the detailed
## models and with the ordinary ones (not headless):
##   godot --path . --resolution 1920x1080 --disable-vsync --script res://tools/measure_cars_view.gd -- [vehicle] [how many] [cells wide]
## `mix` for the vehicle: some of every type.

const SETTLE: int = 90
const COUNT: int = 150
## Detailed and ordinary in turn, so that neither gets the slower start.
const PHASES: int = 6
const MIX: Array[StringName] = [&"light_tank", &"tank", &"heavy_tank", &"breakthrough_tank", &"tank_destroyer", &"apc", &"ifv", &"scout_car", &"spg", &"mortar", &"mrl", &"recovery_vehicle"]

var _main: Node
var _frames: int = 0
var _args: PackedStringArray
var _mid: Vector2
var _sum: Array[float] = [0.0, 0.0]
var _last: int = 0


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR
	_main.sim_seed = 3
	root.add_child(_main)
	root.gui_disable_input = true


func _begin() -> void:
	var map: GameMap = _main.map
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	(_main._hud as CanvasLayer).process_mode = Node.PROCESS_MODE_DISABLED
	var mpc: float = map.config.meters_per_cell
	var n: int = int(_args[1]) if _args.size() > 1 else 40
	var card: StringName = StringName(_args[0]) if _args.size() > 0 else &"tank"
	_mid = Vector2(CombatLab.X0, 0.0) + Vector2(36.0, 62.0)
	for i: int in n:
		_main.sim.squad_world().add_vehicle(GameMap.Side.PLAYER, (_mid + Vector2((i % 10) * 2.2 - 10.0, (i / 10) * 2.6 - 5.0)) * mpc, MIX[i % MIX.size()] if card == &"mix" else card)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	if _frames <= 4:
		return false
	_main._battle3d._soldiers.shown = Callable()
	var phase: int = (_frames - 5) / (SETTLE + COUNT)
	if phase >= PHASES:
		print("MEASURE detailed %.2f ms, ordinary %.2f ms a frame" % [_sum[0] / COUNT / PHASES * 2.0, _sum[1] / COUNT / PHASES * 2.0])
		return true
	_main._battle3d.camera.frame(_mid, float(_args[2]) if _args.size() > 2 else 26.0)
	Soldiers3D.plain_cars = phase % 2 == 1
	var now: int = Time.get_ticks_usec()
	if (_frames - 5) % (SETTLE + COUNT) >= SETTLE:
		_sum[phase % 2] += (now - _last) / 1000.0
	_last = now
	return false
