extends SceneTree
## Screenshots of both headquarters for judging them (not headless), HUD out
## of the way and no fog:
##   godot --path . --resolution 1600x900 --script res://tools/shot_hq.gd -- --map=hegu --out=<folder> [--ppc=52,20] [--yaw=0] [--hp=1,0.5,0] [--lost] [--time]
## For each side, each zoom (screen pixels per cell) and each share of health
## left. --lost: the HUD stays, and each side has lost the point nearest to its
## HQ, to see that the HQ's own district still reads as its own. --time saves nothing and prints the frame time looking at each HQ, with
## its model shown and hidden by turns, so other load on the computer hits both.

const SETTLE: int = 12
## How long a burning HQ gets to build up its smoke.
const SMOKE_MSEC: int = 4000
## Frames timed in one turn, and turns (even: shown, odd: hidden).
const TURN_FRAMES: int = 60
const TURNS: int = 20

var _main: Node
var _out: String = "user://shots"
var _ppcs: PackedStringArray = ["52", "20"]
var _hps: PackedStringArray = ["1"]
var _yaw: float = 0.0
var _time: bool = false
var _lost: bool = false
var _frame: int = 0
var _wait: int = 0
var _ready_at: int = 0
var _next: int = -1
## [side, ppc, health share] of each picture.
var _shots: Array[Array] = []
## Frame times with the model shown, and hidden.
var _spans: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _timed_frames: int = 0
var _last_us: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--ppc="):
			_ppcs = arg.trim_prefix("--ppc=").split(",")
		elif arg.begins_with("--hp="):
			_hps = arg.trim_prefix("--hp=").split(",")
		elif arg.begins_with("--yaw="):
			_yaw = deg_to_rad(float(arg.trim_prefix("--yaw=")))
		elif arg == "--lost":
			_lost = true
		elif arg == "--time":
			_time = true
	DirAccess.make_dir_recursive_absolute(_out)
	for hp: String in _hps:
		for side: int in 2:
			for ppc: String in _ppcs:
				_shots.append([side, float(ppc), float(hp)])
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 8:
		return false
	if _frame == 8:
		_begin()
	if _wait > 0 or Time.get_ticks_msec() < _ready_at:
		_wait -= 1
		# The real pointer may lie on the window's edge and pan the camera.
		_main._battle3d.camera.center_on(Vector2(_main.sim.hq[_shots[_next][0]].pos) / Simulation.SUBCELL)
		return false
	if _next >= 0:
		if _time:
			if not _timed():
				return false
		else:
			_save()
	_next += 1
	if _next >= _shots.size():
		return true
	_show(_shots[_next])
	return false


func _begin() -> void:
	var map: GameMap = _main.map
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	_main._end_setup()
	(_main._hud as CanvasLayer).visible = _lost
	if _lost:
		_lose_near_points()
	_main._battle3d.terrain.set_fog(null, _main.style)
	_main._battle3d.scenery.set_fog(null, _main.style)
	_main._battle3d.objects.set_fog(null, _main.style)
	if _main._battle3d.hq.has_method("set_fog"):
		_main._battle3d.hq.set_fog(null, _main.style)
	if _time:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


## The point nearest to each HQ goes to the other side.
func _lose_near_points() -> void:
	var map: GameMap = _main.map
	for hq: CellGroup in map.hqs:
		var near: int = 0
		for i: int in map.pois.size():
			if map.pois[i].center.distance_to(hq.center) < map.pois[near].center.distance_to(hq.center):
				near = i
		_main.sim.points.owner[near] = 1 - hq.owner
	_main._hud.set_battle(_main.sim)


func _show(shot: Array) -> void:
	var h: SimUnit = _main.sim.hq[shot[0]]
	h.hp = h.max_hp() * float(shot[2])
	var cam: CameraRig3D = _main._battle3d.camera
	cam.set_yaw(_yaw)
	cam.zoom_at(shot[1], root.get_visible_rect().size * 0.5)
	cam.center_on(Vector2(h.pos) / Simulation.SUBCELL)
	_wait = SETTLE
	_ready_at = Time.get_ticks_msec() + (0 if float(shot[2]) >= 1.0 else SMOKE_MSEC)
	_last_us = 0
	_spans = [PackedFloat32Array(), PackedFloat32Array()]
	_timed_frames = 0


func _save() -> void:
	var s: Array = _shots[_next]
	var file: String = "hq%d_ppc%d_hp%d.png" % [s[0], roundi(s[1]), roundi(float(s[2]) * 100.0)]
	root.get_texture().get_image().save_png(_out.path_join(file))
	print("saved ", file)


## One frame of the --time run; true when this view is done.
func _timed() -> bool:
	var now: int = Time.get_ticks_usec()
	var turn: int = _timed_frames / TURN_FRAMES
	# The first frames after a change still show the one before.
	if _last_us != 0 and _timed_frames % TURN_FRAMES > 3:
		_spans[turn % 2].append((now - _last_us) / 1000.0)
	_last_us = now
	_timed_frames += 1
	turn = _timed_frames / TURN_FRAMES
	(_main._battle3d.hq as Node3D).visible = turn % 2 == 0
	if turn < TURNS:
		return false
	var line: String = "side %d ppc %d hp %.2f:" % [_shots[_next][0], roundi(_shots[_next][1]), _shots[_next][2]]
	for k: int in 2:
		_spans[k].sort()
		line += "  %s median %.2f ms, p95 %.2f" % [["shown", "hidden"][k], _spans[k][_spans[k].size() / 2], _spans[k][int(_spans[k].size() * 0.95)]]
	print(line)
	return true
