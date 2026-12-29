extends SceneTree
## Can the ground at the edge of the map always be brought clear of the
## panels? Stages a match with units picked, looks at the four edges and four
## corners from every side and height in both views, and lists each spot that
## a panel still covers. Saves a few shots (not headless):
##   godot --path . --resolution 1920x1080 --script res://tools/shot_edges.gd -- --map=hegu288 --out=<folder>

const P: int = GameMap.Side.PLAYER
const YAWS: int = 8

var _main: Node
var _out: String = "user://shots"
var _frame: int = 0
var _spots: Array[Vector2] = []
var _shots: Array[Array] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 10:
		_stage()
	elif _frame == 30:
		_check()
	elif _frame > 30 and _frame % 15 == 0:
		if _frame > 45:
			var path: String = _out.path_join("%s.png" % _shots.pop_front()[0])
			root.get_texture().get_image().save_png(path)
			print("saved %s" % path)
		if _shots.is_empty():
			return true
		var cam: CameraRig3D = _main._battle3d.camera
		cam.set_yaw(cam.home_yaw)
		cam.zoom_at(_shots[0][2], cam._view() * 0.5)
		cam.center_on(_shots[0][1])
	return false


func _stage() -> void:
	_main._formation.visible = false
	_main._start_menu.visible = false
	_main._show_screen(null)
	_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	_main._end_setup()
	var map: GameMap = _main.map
	var box: Rect2 = map.play_bounds_cells(0.0)
	for way: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)] as Array[Vector2]:
		var want: Vector2 = box.get_center() + way * box.size * 0.5
		_spots.append(Vector2(map.nearest_playable(Vector2i(want.floor()))) + Vector2(0.5, 0.5))
	var ids: PackedInt32Array = PackedInt32Array()
	for i: int in _spots.size():
		var e: GroupUnit = _main.sim.field_card(&"infantry" if i % 2 == 0 else &"tank", P, Vector2i(_spots[i].floor()))
		if e != null:
			ids.append_array(_main._selection._card_ids(e))
	_main.sim.step()
	_main._units.capture_tick()
	_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()
	_main._hud.set_battle(_main.sim)
	_main._selection.select_ids(ids)
	var cam: CameraRig3D = _main._battle3d.camera
	# The real mouse may lie at the edge of the window and scroll the view.
	cam.set_process(false)
	var side: Vector2 = ViewMath3D.screen_to_ground(Vector2.DOWN, cam.home_yaw)
	var low: int = 0
	for i: int in _spots.size():
		if (_spots[i] - box.get_center()).dot(side) > (_spots[low] - box.get_center()).dot(side):
			low = i
	_shots = [["edge_far", _spots[low], cam.min_px_per_cell()], ["edge_mid", _spots[low], 24.0], ["edge_near", _spots[low], 64.0]]


## Looks at every spot the way a player gets there: pushing the view until it
## stops, then as near the middle as it goes.
func _check() -> void:
	var panels: Array[Control] = []
	_panels(_main._hud, panels)
	for p: Control in panels:
		print("panel %s %s" % [p.name, p.get_global_rect()])
	var px: float = float(_main.style.cell_px)
	var cam3: CameraRig3D = _main._battle3d.camera
	var cam2: CameraController = _main._camera
	var tried: int = 0
	var bad: int = 0
	for z: float in [0.0, 0.25, 0.5, 0.75, 1.0] as Array[float]:
		for turn: int in YAWS:
			cam3.set_yaw(TAU * turn / YAWS)
			cam3.zoom_at(cam3.min_px_per_cell() * pow(cam3.max_px_per_cell / cam3.min_px_per_cell(), z), cam3._view() * 0.5)
			for s: Vector2 in _spots:
				cam3.center_on(s)
				tried += 1
				bad += _covered(panels, cam3.unproject_position(Vector3(s.x, _main._battle3d.terrain.field.stand_at(s), s.y)), "3D zoom %.2f turn %d spot %s" % [z, turn * 45, s])
		cam2.zoom_at(cam2.min_zoom() * pow(CameraController.MAX_ZOOM / cam2.min_zoom(), z), cam2._view() * 0.5)
		for s: Vector2 in _spots:
			cam2.center_on(s * px)
			tried += 1
			bad += _covered(panels, cam2._view() * 0.5 + ((s * px - cam2.position) * cam2.zoom.x).rotated(cam2.turn), "2D zoom %.2f spot %s" % [z, s])
	print("%d looks, %d covered" % [tried, bad])
	# And zooming all the way out from a corner shows the whole map again.
	cam3.set_yaw(cam3.home_yaw)
	cam3.fit()
	var home: Vector2 = cam3.target
	cam3.zoom_at(64.0, cam3._view() * 0.5)
	cam3.center_on(_spots[7])
	for i: int in 60:
		cam3.zoom_at(cam3.px_per_cell / CameraRig3D.WHEEL_STEP, Vector2(300, 700))
	print("zoomed out: %.2f cells off the middle" % cam3.target.distance_to(home))


func _covered(panels: Array[Control], at: Vector2, what: String) -> int:
	var view: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
	if not view.has_point(at):
		print("OFF SCREEN %s at %s" % [what, at])
		return 1
	for p: Control in panels:
		if p.get_global_rect().grow(20.0).has_point(at):
			print("COVERED by %s: %s at %s" % [p.name, what, at])
			return 1
	return 0


## What shows and takes the mouse, topmost of each branch.
func _panels(n: Node, out: Array[Control]) -> void:
	for c: Node in n.get_children():
		var box: Control = c as Control
		if box != null and not box.visible:
			continue
		if box != null and box.mouse_filter == Control.MOUSE_FILTER_STOP and box.size.x > 0.0:
			out.append(box)
		else:
			_panels(c, out)
