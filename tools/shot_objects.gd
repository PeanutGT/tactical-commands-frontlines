extends SceneTree
## Screenshots of the built field objects of both sides on open ground
## (not headless), no fog, HUD hidden:
##   godot --path . --resolution 1600x900 --script res://tools/shot_objects.gd -- --map=hegu --out=<folder> [--ppc=150,60] [--at=x,y] [--yaw=0]
## Each side's objects stand in one row round `at` (cells; free ground).

const SETTLE: int = 14
const STEP: int = 2
const ROW: int = 3

var _main: Node
var _out: String = "user://shots"
var _ppcs: PackedStringArray = ["150", "60"]
var _at: Vector2 = Vector2(-1, -1)
var _yaw: float = 0.0
var _frame: int = 0
var _next: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--ppc="):
			_ppcs = arg.trim_prefix("--ppc=").split(",")
		elif arg.begins_with("--yaw="):
			_yaw = deg_to_rad(float(arg.trim_prefix("--yaw=")))
		elif arg.begins_with("--at="):
			var p: PackedStringArray = arg.trim_prefix("--at=").split(",")
			_at = Vector2(float(p[0]), float(p[1]))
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
	var cam: CameraRig3D = _main._battle3d.camera
	cam.set_yaw(_yaw)
	cam.zoom_at(float(_ppcs[_next]), root.get_visible_rect().size * 0.5)
	cam.center_on(_at)
	if (_frame - 8) % SETTLE != SETTLE - 1:
		return false
	var file: String = "objects_ppc%s.png" % _ppcs[_next]
	root.get_texture().get_image().save_png(_out.path_join(file))
	print("saved ", file)
	_next += 1
	return _next >= _ppcs.size()


func _begin() -> void:
	var map: GameMap = _main.map
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	_main._end_setup()
	(_main._hud as CanvasLayer).visible = false
	var b: Battle3D = _main._battle3d
	for part: Node in [b.terrain, b.scenery, b.hq, b.objects]:
		part.call("set_fog", null, _main.style)
	var sim: Simulation = _main.sim
	var ids: Array[StringName] = [&"obj_camp", &"obj_at_gun", &"obj_hospital", &"obj_comm", &"obj_mg", &"obj_obs_post"]
	if _at.x < 0.0:
		_at = _free_ground(map, ids.size() * STEP + 1, 7)
	for side: int in 2:
		for k: int in ids.size():
			var c: Vector2i = Vector2i(_at) + Vector2i(k * STEP - ids.size() * STEP / 2 + 1, 2 - side * ROW)
			sim.sides[side].supply = 100.0
			ObjectWorks.finish(sim, ObjectWorks.place(sim, side, ids[k], c))
	# Everything placed is shown, whoever sees it.
	b.set_process(false)
	b.works.show_objects(sim, func(_u: SimUnit) -> bool: return true)
	b.objects.refresh(sim, func(_u: SimUnit) -> bool: return true)
	b.scenery.set_zoom(float(_ppcs[0]))
	print("objects at ", _at)


## Middle of a w × h patch of plain ground nearest the middle of the map.
func _free_ground(map: GameMap, w: int, h: int) -> Vector2:
	var mid: Vector2 = Vector2(map.width, map.height) * 0.5
	var best: Vector2 = mid
	var best_d: float = INF
	for y: int in range(h, map.height - h):
		for x: int in range(w, map.width - w):
			var d: float = Vector2(x, y).distance_to(mid)
			if d < best_d and _plain(map, Rect2i(x - w / 2, y - h / 2, w, h)):
				best = Vector2(x, y)
				best_d = d
	return best


func _plain(map: GameMap, r: Rect2i) -> bool:
	var m: float = map.config.meters_per_cell
	if not map.cover_index().within(Rect2(Vector2(r.position) * m, Vector2(r.size) * m)).is_empty():
		return false
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			if map.terrain_at(Vector2i(x, y)) != Terrain.Type.PLAIN:
				return false
	return true
