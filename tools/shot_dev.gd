extends SceneTree
## Drives the settings and the debug panel with real clicks and saves pictures
## (not headless). Uses settings of its own and never the saved 編成:
##   godot --path . --resolution 1600x900 --script res://tools/shot_dev.gd -- --map=hegu288 --out=<folder>

const SETTLE: int = 14
const E: int = GameMap.Side.ENEMY

var _main: Node
var _out: String = "user://shots"
var _frame: int = 0
var _step: int = 0
var _at: Vector2


func _initialize() -> void:
	DirAccess.remove_absolute("user://shot_settings.cfg")
	GameSettings.path = "user://shot_settings.cfg"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# Keeps the player's saved 編成 as it is.
	_main.practice = true
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 10 or _frame % SETTLE != 0:
		return false
	_step += 1
	var d: DebugPanel = _main._debug
	match _step:
		1:
			_main.open_settings()
		2:
			_save("1_settings")
			_main._settings.close()
			_main._start_menu.visible = false
			_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
			_main._end_setup()
			_main._battle3d.camera.zoom_at(46.0, root.get_visible_rect().size * 0.5)
			_main._battle3d.camera.center_on(Vector2(_open_ground()))
			_main.toggle_debug()
			print("panel without developer mode: ", _main._debug != null)
			GameSettings.put(&"show_fps", true)
			GameSettings.put(&"edge_scroll", false)
			GameSettings.put(&"dev_mode", true)
			_main._on_setting_changed(&"dev_mode")
			_key(KEY_F12)
		3:
			print("F12 opened: ", d != null and d.visible)
			d._see_all.button_pressed = true
		8:
			_save("2_perf")
			print("\n".join(d.perf_lines()))
			d._side = E
			d._shelf = DebugPanel.Shelf.VEHICLES
			d.show_tab(DebugPanel.Tab.PLACE)
			d._item = &"tank"
			d.show_tab(DebugPanel.Tab.PLACE)
			_at = Vector2(900, 450)
			_click(_at)
		9:
			print("tanks of the enemy: ", _main.sim.vehicles_of(E).size(), " ", d._note.text)
			d._shelf = DebugPanel.Shelf.INFANTRY
			d._item = &"infantry"
			_click(_at + Vector2(-150, 60))
		10:
			d._shelf = DebugPanel.Shelf.OBJECTS
			d._item = FieldObject.ids()[0]
			d.show_tab(DebugPanel.Tab.PLACE)
			_click(_at + Vector2(180, 60))
		11:
			print("note: ", d._note.text)
			_save("3_place")
			_key(KEY_ESCAPE)
		12:
			print("Esc disarmed: ", not d.armed(), ", menu open: ", _main._menu.visible)
			d.show_tab(DebugPanel.Tab.ADJUST)
			var v: CombatVehicle = _main.sim.vehicles_of(E).back()
			_click(_main.view.world_to_screen(_main.sim.world_cells(v) * _main.style.cell_px))
		13:
			print("picked by click: ", d._target)
			if d._strength != null:
				d._strength.value = 40
		14:
			_save("4_adjust")
			_main.paused = true
			d._moving = true
			_click(Vector2(700, 600))
			print("moving now: ", d._moving)
		15:
			print("still to be moved: ", d._moving, " ", d._note.text)
			_save("6_moved")
			_key(KEY_F12)
		16:
			print("F12 closed: ", not d.visible)
			GameSettings.put(&"dev_mode", false)
			_main._on_setting_changed(&"dev_mode")
			print("fog back: ", _main._units.view_side == GameMap.Side.PLAYER)
			_main._on_escape()
		17:
			_save("5_menu")
			quit()
	return false


## The middle of open cells near the map centre.
func _open_ground() -> Vector2i:
	var map: GameMap = _main.map
	var mid: Vector2i = Vector2i(map.width / 2, map.height / 2)
	for r: int in range(0, mid.x - 12, 3):
		for a: int in 16:
			var c: Vector2i = mid + Vector2i(Vector2.from_angle(TAU * a / 16.0) * r)
			if _open(map, c):
				return c
	return mid


func _open(map: GameMap, c: Vector2i) -> bool:
	for y: int in range(-7, 8):
		for x: int in range(-7, 10):
			if not map.is_playable(c + Vector2i(x, y)) or map.terrain_at(c + Vector2i(x, y)) != Terrain.Type.PLAIN:
				return false
	return true


func _key(k: Key) -> void:
	for down: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)


func _click(at: Vector2) -> void:
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	for down: bool in [true, false]:
		var ev: InputEventMouseButton = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)


func _save(name: String) -> void:
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
