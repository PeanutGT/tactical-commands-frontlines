extends SceneTree
## Screenshots of ground and water from any direction (not headless), HUD, map
## marks and fog out of the way:
##   godot --path . --resolution 1600x900 --script res://tools/shot_terrain.gd -- --map=hegu --out=<folder> [--at=148,62,26,0,75;...] [--tag=before] [--fog] [--break] [--plain] [--time]
## --at lists views as x,y,pixels per cell,turn,tilt (degrees; tilt 90 looks
## straight down). The camera is placed here, not through CameraRig3D, so the
## pictures do not depend on what the game's camera allows. --break blows up
## every bridge first. --plain leaves the points' flags, names and borders out. --time prints how long the ground takes to build, then
## draws each view for 200 frames without vsync and prints the frame times.

const TIME_FRAMES: int = 200
const SETTLE: int = 6

var _main: Node
var _out: String = "user://shots"
var _tag: String = ""
var _views: Array[PackedFloat64Array] = []
var _time: bool = false
var _fog: bool = false
var _break: bool = false
var _plain: bool = false
var _frame: int = 0
var _next: int = 0
var _since: int = 0
var _last_us: int = 0
var _spans: Array[float] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--tag="):
			_tag = arg.trim_prefix("--tag=") + "_"
		elif arg.begins_with("--at="):
			for v: String in arg.trim_prefix("--at=").split(";"):
				_views.append(v.split_floats(","))
		elif arg == "--time":
			_time = true
		elif arg == "--fog":
			_fog = true
		elif arg == "--plain":
			_plain = true
		elif arg == "--break":
			_break = true
	if _time:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 8:
		return false
	if _frame == 8:
		_begin()
		_look(_views[0])
		return false
	_since += 1
	if _since == SETTLE:
		var name: String = "%s%s_%d" % [_tag, _main.map.config.id, _next]
		root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
		print("saved ", name)
	if _since < SETTLE + (TIME_FRAMES if _time else 0):
		var now: int = Time.get_ticks_usec()
		if _since > SETTLE + 20:
			_spans.append((now - _last_us) / 1000.0)
		_last_us = now
		return false
	if _time:
		_spans.sort()
		print("view %d: median %.2f ms, p95 %.2f" % [_next, _spans[_spans.size() / 2], _spans[int(_spans.size() * 0.95)]])
		_spans.clear()
	_next += 1
	_since = 0
	if _next >= _views.size():
		return true
	_look(_views[_next])
	return false


func _begin() -> void:
	var map: GameMap = _main.map
	if _views.is_empty():
		var p: Vector2 = map.pois[0].center
		_views = [PackedFloat64Array([p.x, p.y, 30.0, 0.0, 75.0]), PackedFloat64Array([map.width * 0.5, map.height * 0.5, 4.2, 0.0, 75.0])]
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	_main._end_setup()
	(_main._hud as CanvasLayer).visible = false
	_main._battle3d.overlay.visible = false
	_main._battle3d.camera.set_process(false)
	if _plain:
		_main._battle3d.set_process(false)
		_main._battle3d.point_signs.visible = false
		for part: String in ["fill", "lines", "marks"]:
			_main._battle3d.point_signs._mat.set_shader_parameter(part, 0.0)
	if _break:
		for b: int in map.bridges.size():
			_main.sim.damage_bridge(b, 1.0e9)
		_main._battle3d.refresh_ground()
	if _time:
		var t0: int = Time.get_ticks_usec()
		_main._battle3d.terrain.build(map, _main.style)
		print("ground built in %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	if not _fog:
		_main._battle3d.terrain.set_fog(null, _main.style)
		_main._battle3d.scenery.set_fog(null, _main.style)


func _look(v: PackedFloat64Array) -> void:
	var cam: Camera3D = _main._battle3d.camera
	cam.px_per_cell = v[2]
	cam.size = root.get_visible_rect().size.y / v[2]
	cam.rotation_degrees = Vector3(-v[4], v[3], 0.0)
	cam.position = Vector3(v[0], 1.0, v[1]) + cam.basis.z * 150.0
	cam.far = 400.0
