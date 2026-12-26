extends SceneTree
## Films men and vehicles keeping out of each other: two squads crossing a
## column of tanks, and a tank going through wrecks (Crowd, Traffic, Wrecks).
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_crowd.gd -- [seconds] [cells wide]

var _main: Node
var _frames: int = 0
var _args: PackedStringArray
var _old: CombatVehicle
var _at: Vector2 = Vector2(CombatLab.X0 + 90.0, 54.0)


func _arg(i: int, or_else: float) -> float:
	return float(_args[i]) if _args.size() > i else or_else


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR
	_main.sim_seed = 3
	_main.style.fog_unexplored = 0.0
	_main.style.fog_explored = 0.0
	root.add_child(_main)
	root.gui_disable_input = true


func _begin() -> void:
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	_main._order_marks.visible = false
	var w: SoldierWorld = _main.sim.squad_world()
	var mid: Vector2 = _at * map.config.meters_per_cell
	for k: int in 3:
		var sq: Squad = w.add_squad(GameMap.Side.PLAYER, mid + Vector2(-50.0 + 45.0 * k, -70.0 if k % 2 == 0 else 70.0))
		w.order_move(sq, mid + Vector2(-50.0 + 45.0 * k, 75.0 if k % 2 == 0 else -75.0))
	w.add_squad(GameMap.Side.PLAYER, mid + Vector2(-60.0, 0.0))
	for k: int in 3:
		var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, mid + Vector2(-150.0 - 42.0 * k, 0.0), &"tank")
		w.order_vehicle_move(v, mid + Vector2(150.0 - 42.0 * k, 0.0))
	# Two wrecks in the tanks' way: one falls to pieces after ten seconds.
	for k: int in 2:
		var x: CombatVehicle = w.add_vehicle(GameMap.Side.ENEMY, mid + Vector2(50.0 + 30.0 * k, -26.0 + 40.0 * k), &"apc" if k == 0 else &"tank")
		x.facing = Vector2.from_angle(1.3 + 0.5 * k)
		w.damage_vehicle(x, 1.0e6)
		if k == 1:
			_old = x


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	elif _frames > 4:
		if _frames == 300:
			Wrecks.wear(_old, _old.max_hp)
		_main._battle3d._soldiers.shown = Callable()
		_main._battle3d._rounds.shown = Callable()
		_main.view.frame(_at * _main.style.cell_px, _arg(1, 16.0) * _main.style.cell_px)
	return _frames > 4 + _arg(0, 30.0) * 30.0
