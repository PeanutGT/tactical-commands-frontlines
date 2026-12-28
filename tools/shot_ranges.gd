extends SceneTree
## Screenshots of the L overlay (supply range, control zone border, legend)
## and of the build menu (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_ranges.gd -- --map=hegu --out=<folder> [--seconds=40]
## Views: near, default, all (whole map), flat (2D), build (B pressed).

const VIEWS: Array[String] = ["near", "default", "all", "flat", "build"]
const SETTLE: int = 8

var _main: Node
var _out: String = "user://shots"
var _seconds: float = 40.0
var _frame: int = 0
var _shot: int = -1


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 8:
		_begin()
	if _frame < 24 or _frame % SETTLE != 0:
		return false
	if _shot >= 0:
		root.get_texture().get_image().save_png(_out.path_join(VIEWS[_shot] + ".png"))
		print("saved ", VIEWS[_shot])
	_shot += 1
	if _shot >= VIEWS.size():
		return true
	_look(VIEWS[_shot])
	return false


## Sets both sides up and lets time pass without orders, so that the ground
## round the squads becomes controlled.
func _begin() -> void:
	var map: GameMap = _main.map
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
	_main._after_setup_change()
	_main._end_setup()
	for i: int in roundi(_seconds * Simulation.TICK_RATE):
		_main.sim.step()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()
	_main._hud.set_battle(_main.sim)
	_main.supply_shown = true
	_main._show_supply()
	var img: ZoneImage = ZoneImage.new()
	img.draw(_main.sim, GameMap.Side.PLAYER)
	var t0: int = Time.get_ticks_usec()
	for i: int in 10:
		img.draw(_main.sim, GameMap.Side.PLAYER)
	print("zone image: %.1f ms" % ((Time.get_ticks_usec() - t0) / 10000.0))


## The own squad nearest the enemy's HQ.
func _front() -> Squad:
	var best: Squad = null
	var hq: Vector2 = _main.map.hq_sites[1].center * _main.map.config.meters_per_cell
	for sq: Squad in _main.sim.squads_of(GameMap.Side.PLAYER):
		if best == null or sq.center.distance_to(hq) < best.center.distance_to(hq):
			best = sq
	return best


func _look(view: String) -> void:
	var cam: CameraRig3D = _main._battle3d.camera
	var sq: Squad = _front()
	var at: Vector2 = sq.center / _main.map.config.meters_per_cell
	match view:
		"near":
			cam._apply(30.0, at)
		"default":
			cam._apply(12.0, at)
		"all":
			cam.fit()
		"flat":
			_main.set_view_3d(false)
			_main.view.fit()
		"build":
			_main.set_view_3d(true)
			cam._apply(18.0, at)
			root.gui_disable_input = false
			_main._selection.select_ids(PackedInt32Array([sq.id]))
			var key: InputEventKey = InputEventKey.new()
			key.keycode = KEY_B
			key.physical_keycode = KEY_B
			key.pressed = true
			root.push_input(key)
