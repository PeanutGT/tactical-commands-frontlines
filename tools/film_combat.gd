extends SceneTree
## Films a research ground (CombatLab), for judging how the fighting looks:
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_combat.gd -- <ground> [start s] [length s] [cells wide] [x] [y] [extra]
## The match runs unseen up to `start`; x and y (cells, as in CombatLab)
## move the picture. `extra` "guns" adds a battery of howitzers to the west;
## a support card's id (artillery, barrage) plays that card on x and y.

var _main: Node
var _frames: int = 0
var _args: PackedStringArray
var _at: Vector2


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


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	elif _frames > 4:
		_main._battle3d._soldiers.shown = Callable()
		_main._battle3d._rounds.shown = Callable()
		# A mouse resting at the window's edge would scroll the view.
		_look()
	return _frames > 4 + _arg(2, 12.0) * 30.0


func _begin() -> void:
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	var g: CombatLab.Ground = CombatLab.ground(StringName(_args[0]))
	CombatLab.place(_main.sim, g)
	if _args.size() > 6 and _args[6] == "guns":
		_main.sim.field_card(&"spg", GameMap.Side.PLAYER, Vector2i(g.at) + Vector2i(-24, 0))
	_main._after_setup_change()
	for i: int in roundi(_arg(1, 0.0) * Simulation.TICK_RATE):
		_main.sim.step()
	(_main._hud as CanvasLayer).visible = false
	_main._order_marks.visible = false
	_at = g.at
	if _args.size() > 5:
		_at = Vector2(CombatLab.X0 + _arg(4, 0.0), _arg(5, 0.0))
	if _args.size() > 6 and _args[6] != "guns":
		_main.sim.effects.append(Support.play(_main.sim, GameMap.Side.PLAYER, StringName(_args[6]), Vector2i(_at)))
	_look()
	_main._battle3d._refresh_soldiers(0.0)


func _look() -> void:
	var px: float = _main.style.cell_px
	# Closer than a player can go, when the picture asked for is that small.
	var rig: CameraRig3D = _main._battle3d.camera
	rig.max_px_per_cell = maxf(rig.max_px_per_cell, root.size.x / _arg(3, 30.0))
	_main.view.frame(_at * px, _arg(3, 30.0) * px)
