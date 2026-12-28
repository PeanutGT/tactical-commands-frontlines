extends SceneTree
## Shows what the camera does (not headless): zooming in from the whole map to
## the closest, a full turn there, and back out, over a battle under way.
##   godot --path . --resolution 1600x900 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_camera.gd -- [--map=hegu]
##   godot --path . --resolution 1600x900 --script res://tools/film_camera.gd -- --shots=<folder> [--map=hegu]
##   godot --path . --resolution 1600x900 --script res://tools/film_camera.gd -- --time [--map=hegu]
## --shots saves pictures at several zooms and turns instead, --time prints
## frame times there. --at=x,y;x,y looks at those cells close up instead (from
## home, and turned half round), without a battle. --seconds: how long the battle has gone on at the start.

## Screen pixels per standard cell.
const ZOOMS: Array[float] = [0.0, 14.0, 24.0, 40.0, 64.0]
const TURNS: Array[float] = [0.0, 90.0, 180.0, 270.0]
const TIME_FRAMES: int = 150
const WAIT_FRAMES: int = 12
const IN_SEC: float = 6.0
const TURN_SEC: float = 6.0
const OUT_SEC: float = 3.0

var _main: Node
var _frames: int = 0
var _seconds: float = 60.0
var _shots: String = ""
var _time: bool = false
var _focus: Vector2
var _spots: Array[Vector2] = []
var _home: float = 0.0
var _at: int = 0
var _wait: int = 0
var _spans: Array[float] = []
var _last_us: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(_shots)
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--at="):
			for spot: String in arg.trim_prefix("--at=").split(";"):
				var xy: PackedFloat64Array = spot.split_floats(",")
				_spots.append(Vector2(xy[0], xy[1]))
			_seconds = 0.0
		elif arg == "--time":
			_time = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.sim_seed = 3
	root.add_child(_main)
	root.gui_disable_input = true


func _begin() -> void:
	var map: GameMap = _main.map
	_main._show_screen(null)
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
	_main._end_setup()
	_main._after_setup_change()
	var sim: Simulation = _main.sim
	var me: AiPlayer = AiPlayer.new(sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, 7)
	for i: int in roundi(_seconds * Simulation.TICK_RATE):
		sim.step()
		me.update()
		_main.ai.update()
	_main._battle3d.refresh_ground()
	_main._battle3d.camera.set_process(false)
	var best: Squad = null
	for sq: Squad in sim.squads_of(GameMap.Side.PLAYER):
		if best == null or (sq.in_contact and not best.in_contact):
			best = sq
	_focus = best.center / map.config.meters_per_cell
	_main._selection.select_ids(PackedInt32Array([best.id]))
	_home = _main._battle3d.camera.home_yaw
	if _time:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _look(ppc: float, turned: float) -> void:
	var cam: CameraRig3D = _main._battle3d.camera
	cam.set_yaw(_home + deg_to_rad(turned))
	cam.zoom_at(ppc, root.get_visible_rect().size * 0.5)
	cam.center_on(_focus)


func _process(delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	if _frames <= 10:
		return false
	if not _spots.is_empty():
		return _next_spot()
	if _shots != "" or _time:
		return _next_stop()
	return _film((_frames - 10) / 30.0)


func _film(t: float) -> bool:
	var cam: CameraRig3D = _main._battle3d.camera
	var far: float = cam.min_px_per_cell()
	var near: float = 1.0
	if t < IN_SEC:
		near = smoothstep(0.5, IN_SEC, t)
	elif t > IN_SEC + TURN_SEC:
		near = 1.0 - smoothstep(0.0, OUT_SEC, t - IN_SEC - TURN_SEC)
	var turned: float = smoothstep(0.0, TURN_SEC, t - IN_SEC) * 360.0
	_look(far * pow(cam.max_px_per_cell / far, near), turned)
	return t > IN_SEC + TURN_SEC + OUT_SEC + 0.5


## Close and middling zoom at each of _spots, both ways round.
func _next_spot() -> bool:
	_focus = _spots[_at / 4]
	var cam: CameraRig3D = _main._battle3d.camera
	var turned: float = 180.0 * (_at / 2 % 2)
	_look(cam.max_px_per_cell * (1.0 if _at % 2 == 0 else 0.45), turned)
	_wait += 1
	if _wait >= WAIT_FRAMES:
		root.get_texture().get_image().save_png(_shots.path_join("spot%d_%s_tilt%d_turn%d.png" % [_at / 4, "ab"[_at % 2], roundi(cam.tilt), roundi(turned)]))
		_wait = 0
		_at += 1
	return _at >= _spots.size() * 4


## Pictures or frame times at each zoom, and at the closest all the way round.
func _next_stop() -> bool:
	var stops: int = ZOOMS.size() + TURNS.size() - 1
	var turned: float = TURNS[maxi(0, _at - ZOOMS.size() + 1)]
	_look(ZOOMS[mini(_at, ZOOMS.size() - 1)] * _main._battle3d.camera.max_px_per_cell / CameraRig3D.MAX_PX_PER_CELL, turned)
	_wait += 1
	if _wait < WAIT_FRAMES:
		_last_us = Time.get_ticks_usec()
		return false
	var cam: CameraRig3D = _main._battle3d.camera
	var title: String = "%d_ppc%d_tilt%d_turn%d" % [_at, roundi(cam.px_per_cell), roundi(cam.tilt), roundi(turned)]
	if _time:
		var now: int = Time.get_ticks_usec()
		_spans.append((now - _last_us) / 1000.0)
		_last_us = now
		if _spans.size() < TIME_FRAMES:
			return false
		_spans.sort()
		print("TIME %s: median %.2f ms, p95 %.2f" % [title, _spans[_spans.size() / 2], _spans[int(_spans.size() * 0.95)]])
		_spans.clear()
	else:
		root.get_texture().get_image().save_png(_shots.path_join(title + ".png"))
	_wait = 0
	_at += 1
	return _at >= stops
