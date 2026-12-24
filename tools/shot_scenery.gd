extends SceneTree
## Screenshots of the map's models for judging them (not headless), HUD and
## fog out of the way:
##   godot --path . --resolution 1600x900 --script res://tools/shot_scenery.gd -- --map=hegu --out=<folder> [--at=97,69,40;140,62,24,90] [--shell]
## --at lists views as x,y,pixels per cell and, if turned, degrees (default: the first point of the
## map near and far, and the whole map). --shell then shells the middle of the
## first view and saves it while things fall and once they lie.

var _main: Node
var _out: String = "user://shots"
var _views: Array[Vector4] = []
var _shell: bool = false
var _frame: int = 0
var _next: int = 0
var _shelled_at: int = -1


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--at="):
			for v: String in arg.trim_prefix("--at=").split(";"):
				var n: PackedStringArray = v.split(",")
				_views.append(Vector4(float(n[0]), float(n[1]), float(n[2]), float(n[3]) if n.size() > 3 else 0.0))
		elif arg == "--shell":
			_shell = true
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
		return false
	if _next < _views.size():
		if _frame % 6 == 0:
			_save("view_%d" % _next)
			_next += 1
			if _next < _views.size():
				_look(_views[_next])
		return false
	if not _shell:
		return true
	if _shelled_at < 0:
		_look(_views[0])
		if _frame % 6 == 0:
			_shelled_at = Time.get_ticks_msec()
			var sim: Simulation = _main.sim
			sim.damage_scenery_near(Vector2(_views[0].x, _views[0].y), 4.0, 150.0)
			sim.damage_scenery_near(Vector2(_views[0].x + 1.0, _views[0].y), 3.0, 900.0)
			sim.step()
			_main._battle3d.refresh_ground()
		return false
	var since: int = Time.get_ticks_msec() - _shelled_at
	if _next == _views.size() and since > 700:
		_save("shell_falling")
		_next += 1
	elif since > 3500:
		_save("shell_after")
		return true
	return false


func _begin() -> void:
	var map: GameMap = _main.map
	if _views.is_empty():
		var p: Vector2 = map.pois[0].center
		_views = [Vector4(p.x, p.y, 58.0, 0.0), Vector4(p.x, p.y, 26.0, 0.0), Vector4(map.width * 0.5, map.height * 0.5, 1.0, 0.0)]
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	_main._end_setup()
	(_main._hud as CanvasLayer).visible = false
	_main._battle3d.overlay.visible = false
	_main._battle3d.terrain.set_fog(null, _main.style)
	_main._battle3d.scenery.set_fog(null, _main.style)
	_look(_views[0])


func _look(v: Vector4) -> void:
	_main._battle3d.camera.set_yaw(deg_to_rad(v.w))
	_main._battle3d.camera.zoom_at(v.z, root.get_visible_rect().size * 0.5)
	_main._battle3d.camera.center_on(Vector2(v.x, v.y))


func _save(name: String) -> void:
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("saved ", name)
