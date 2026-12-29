extends SceneTree
## What it costs to draw many soldiers at once (Soldiers3D), all of them on
## the screen, half of them running and half aiming (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/measure_men_view.gd -- [--squads=70] [--far] [--frames=400] [--falls]
## Prints the frame, the script's part of it (refresh) and the graphics card's.

var _squads: int = 70
var _frames: int = 400
var _far: bool = false
## As many falling at once as there may be (Soldiers3D.FALLING_MOST).
var _falls: bool = false
var _view: Soldiers3D
var _world: SoldierWorld
var _frame: int = 0
var _last: int = 0
var _frame_ms: PackedFloat64Array = PackedFloat64Array()
var _refresh_ms: PackedFloat64Array = PackedFloat64Array()
var _gpu_ms: PackedFloat64Array = PackedFloat64Array()


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		match arg.get_slice("=", 0):
			"--squads": _squads = int(arg.get_slice("=", 1))
			"--frames": _frames = int(arg.get_slice("=", 1))
			"--far": _far = true
			"--falls": _falls = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var map: GameMap = preload("res://tests/test_squads.gd").open_map()
	_world = SoldierWorld.new(map, 1)
	var size: Vector2 = Vector2(map.width, map.height) * map.config.meters_per_cell
	var cols: int = ceili(sqrt(_squads))
	for i: int in _squads:
		var at: Vector2 = Vector2(i % cols + 1.0, i / cols + 1.0) * size / (cols + 1.0)
		var sq: Squad = _world.add_squad(i % 2, at)
		for s: Soldier in sq.soldiers:
			s.pos.x = clampf(s.pos.x, 1.0, size.x - 1.0)
			s.pos.y = clampf(s.pos.y, 1.0, size.y - 1.0)
			s.moving = i % 4 < 2
			s.aim = Vector2.RIGHT
	_view = Soldiers3D.new()
	root.add_child(_view)
	_view.setup(_world, HeightField.new(map))
	_view.set_zoom(20.0 if _far else 64.0)
	root.add_child(UnitPreview.make_environment(Color(0.42, 0.48, 0.32)))
	root.add_child(UnitPreview.make_sun())
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(map.height, map.width * 0.6)
	cam.rotation_degrees.x = -60.0
	cam.position = Vector3(map.width * 0.5, 0.0, map.height * 0.5) + cam.basis.z * 200.0
	cam.far = 500.0
	root.add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)


func _process(delta: float) -> bool:
	_frame += 1
	var now: int = Time.get_ticks_usec()
	if _frame > 40:
		_frame_ms.append((now - _last) / 1000.0)
		_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	_last = now
	# A shot now and then, as in a fight.
	for s: Soldier in _world.soldiers:
		if not s.moving and (s.id + _frame) % 90 == 0:
			s.fired_tick = _frame
	if _falls and _view._falling.size() < Soldiers3D.FALLING_MOST:
		for s: Soldier in _world.soldiers:
			if s.is_ok() and ManModels.has(UnitModels.man_of(s)):
				s.struck = Vector3(1.0, 0.0, float(s.id % 2))
				_world.kill(s)
				break
	var t0: int = Time.get_ticks_usec()
	_view.refresh(delta)
	if _frame > 40:
		_refresh_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	if _frame_ms.size() < _frames:
		return false
	print("%d figures: frame %.2f ms, refresh %.2f ms, graphics card %.2f ms, %d draw calls, %d primitives" % [_view.drawn(),
		_middle(_frame_ms), _middle(_refresh_ms), _middle(_gpu_ms),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	_world.dispose()
	return true


func _middle(of: PackedFloat64Array) -> float:
	of.sort()
	return of[of.size() / 2]
