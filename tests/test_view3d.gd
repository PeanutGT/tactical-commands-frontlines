extends TestCase
## Pure helpers of the 3D view (scripts/view3d): chunk maths, which chunks a
## ground change dirties, cell <-> world, heights and ray picking.


func test_chunk_count_rounds_up() -> void:
	check_eq(ViewMath3D.chunk_count(192, 192), Vector2i(6, 6), "192")
	check_eq(ViewMath3D.chunk_count(128, 100), Vector2i(4, 4), "128x100")
	check_eq(ViewMath3D.chunk_count(33, 32), Vector2i(2, 1), "one over")


func test_chunk_of_and_index() -> void:
	check_eq(ViewMath3D.chunk_of(Vector2i(0, 0)), Vector2i(0, 0), "origin")
	check_eq(ViewMath3D.chunk_of(Vector2i(31, 32)), Vector2i(0, 1), "edges")
	check_eq(ViewMath3D.chunk_of(Vector2i(191, 64)), Vector2i(5, 2), "far")
	check_eq(ViewMath3D.chunk_index(Vector2i(5, 2), Vector2i(6, 6)), 17, "row-major")


func test_chunk_rect_clipped_to_map() -> void:
	check_eq(ViewMath3D.chunk_rect(Vector2i(1, 0), 40, 20), Rect2i(32, 0, 8, 20), "partial chunk")
	check_eq(ViewMath3D.chunk_rect(Vector2i(0, 0), 40, 20), Rect2i(0, 0, 32, 20), "first")


func test_dirty_chunks_inside_one_chunk() -> void:
	var cells: Array[Vector2i] = [Vector2i(10, 10), Vector2i(11, 10)]
	check_eq(ViewMath3D.dirty_chunks(cells, 192, 192), [Vector2i(0, 0)] as Array[Vector2i], "one chunk")


func test_dirty_chunks_border_cell_touches_neighbours() -> void:
	var cells: Array[Vector2i] = [Vector2i(31, 32)]
	var want: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	check_eq(ViewMath3D.dirty_chunks(cells, 192, 192), want, "corner of four chunks")


func test_dirty_chunks_ignores_off_map_and_empty() -> void:
	var none: Array[Vector2i] = []
	check_eq(ViewMath3D.dirty_chunks(none, 64, 64), none, "nothing changed")
	var edge: Array[Vector2i] = [Vector2i(0, 0)]
	check_eq(ViewMath3D.dirty_chunks(edge, 64, 64), [Vector2i(0, 0)] as Array[Vector2i], "map corner")


func test_changed_cells_finds_differences() -> void:
	var a: PackedByteArray = PackedByteArray([0, 0, 0, 0, 0, 0])
	var b: PackedByteArray = PackedByteArray([0, 3, 0, 0, 0, 9])
	check_eq(ViewMath3D.changed_cells(a, b, 3), [Vector2i(1, 0), Vector2i(2, 1)] as Array[Vector2i], "two cells")


func test_cell_world_round_trip() -> void:
	var w: Vector3 = ViewMath3D.cell_to_world(Vector2i(7, 3), 1.2)
	check_eq(w, Vector3(7.5, 1.2, 3.5), "centre")
	check_eq(ViewMath3D.world_to_cell(w), Vector2i(7, 3), "back")
	check_eq(ViewMath3D.world_to_cell(Vector3(-0.1, 0, 2.0)), Vector2i(-1, 2), "floors negatives")
	check_eq(ViewMath3D.px_to_cells(Vector2(48, 16), 16), Vector2(3, 1), "px to cells")
	check_eq(ViewMath3D.cells_to_px(Vector2(3, 1), 16), Vector2(48, 16), "cells to px")


func test_ramp_is_a_slope_and_cliff_a_step() -> void:
	var rows: Array[String] = ["....", "....", "...."]
	var heights: Array[String] = ["0120", "0120", "0120"]
	var f: HeightField = HeightField.new(TestCase.map_from_rows(rows, heights))
	var l: float = ViewMath3D.LEVEL_H
	# Between level 0 and 1 (a ramp) both cells share the edge at half way.
	check(is_equal_approx(f.corner(Vector2i(0, 1), 1), l * 0.5), "ramp corner on low side")
	check(is_equal_approx(f.corner(Vector2i(1, 1), 0), l * 0.5), "ramp corner on high side")
	# Between level 2 and 0 (a cliff) each side keeps its own height.
	check(is_equal_approx(f.corner(Vector2i(2, 1), 1), l * 2.0), "cliff top stays level")
	check(is_equal_approx(f.corner(Vector2i(2, 1), 0), l * 1.5), "ramp side of the same cell")
	check(is_equal_approx(f.corner(Vector2i(3, 1), 0), 0.0), "cliff foot")
	check(is_equal_approx(f.ground_at(Vector2(1.0, 1.5)), l * 0.5), "ground on the ramp edge")


func test_buildings_and_bridges_stand_above_ground() -> void:
	var rows: Array[String] = [".#b"]
	var f: HeightField = HeightField.new(TestCase.map_from_rows(rows))
	check(is_equal_approx(f.surface_at(Vector2(1.5, 0.5)), ViewMath3D.BUILDING_H), "roof is what the mouse hits")
	check(is_equal_approx(f.stand_at(Vector2(2.5, 0.5)), ViewMath3D.DECK_H), "units stand on the deck")
	check(is_equal_approx(f.stand_at(Vector2(0.5, 0.5)), 0.0), "plain ground")


func test_ray_ground_hits_flat_ground() -> void:
	var flat: Callable = func(_p: Vector2) -> float: return 0.5
	var hit: Vector3 = ViewMath3D.ray_ground(Vector3(4, 10, 2), Vector3(0, -1, 1).normalized(), flat, 3.0)
	check(hit.is_equal_approx(Vector3(4, 0.5, 11.5)), "hit at height 0.5: %s" % hit)


func test_ray_ground_hits_wall_before_the_ground_behind() -> void:
	# A 2-high block from x = 5 on; a ray coming down towards +x meets its face.
	var block: Callable = func(p: Vector2) -> float: return 2.0 if p.x >= 5.0 else 0.0
	var hit: Vector3 = ViewMath3D.ray_ground(Vector3(0, 6, 0), Vector3(1, -1, 0).normalized(), block, 3.0)
	check(absf(hit.x - 5.0) < 0.01 and hit.y > 0.9 and hit.y < 1.1, "face of the block: %s" % hit)
	var up: Vector3 = ViewMath3D.ray_ground(Vector3(0, 6, 0), Vector3(0, 1, 0), block, 3.0)
	check_eq(up, ViewMath3D.NO_HIT, "ray going up misses")


func test_ray_picks_cell_through_height_field() -> void:
	var rows: Array[String] = ["......", "......", "......", "......"]
	var heights: Array[String] = ["000000", "000000", "000222", "000222"]
	var f: HeightField = HeightField.new(TestCase.map_from_rows(rows, heights))
	var dir: Vector3 = Basis(Vector3.RIGHT, deg_to_rad(-CameraRig3D.TILT_NEAR)) * Vector3.FORWARD
	# Aim at the middle of cell (4, 3) on the plateau from far away.
	var target: Vector3 = Vector3(4.5, f.ground_at(Vector2(4.5, 3.5)), 3.5)
	var hit: Vector3 = ViewMath3D.ray_ground(target - dir * 50.0, dir, f.surface_at, f.max_height())
	check_eq(ViewMath3D.world_to_cell(hit), Vector2i(4, 3), "picked cell")


func test_clamp_target_keeps_view_on_map() -> void:
	check_eq(ViewMath3D.clamp_target(Vector2(0, 0), Vector2(40, 20), Vector2(192, 192)), Vector2(20, 10), "top-left corner")
	check_eq(ViewMath3D.clamp_target(Vector2(500, 100), Vector2(40, 20), Vector2(192, 192)), Vector2(172, 100), "right edge")
	check_eq(ViewMath3D.clamp_target(Vector2(3, 3), Vector2(300, 20), Vector2(192, 192)), Vector2(96, 10), "wider than map")


func test_fit_size_shows_whole_map() -> void:
	var view: Vector2 = Vector2(1600, 900)
	var size: float = ViewMath3D.fit_size(view, Vector2(192, 192), CameraRig3D.TILT_FAR)
	var fp: Vector2 = ViewMath3D.footprint(view, size, CameraRig3D.TILT_FAR)
	check(fp.x >= 192.0 - 0.001 and fp.y >= 192.0 - 0.001, "footprint %s covers the map" % fp)
	check(is_equal_approx(fp.y, 192.0) or is_equal_approx(fp.x, 192.0), "and just fits")


func test_figure_transform_matches_2d_heading() -> void:
	# A picture facing up (-y) turned to face +x in 2D must face +x on the ground.
	var xf: Transform2D = Transform2D(PI * 0.5, Vector2(3, 4))
	var t: Transform3D = ViewMath3D.figure_transform(xf, 2.0, 0.7)
	check(t.origin.is_equal_approx(Vector3(3, 0.7, 4)), "origin on the ground")
	var nose: Vector3 = t.basis * Vector3(0, 0, -0.5)
	check(nose.is_equal_approx(Vector3(1, 0, 0)), "picture top points +x: %s" % nose)


func test_terrain_mesher_is_fine_only_where_needed() -> void:
	var rows: Array[String] = ["........", "........"]
	var flat: HeightField = HeightField.new(TestCase.map_from_rows(rows))
	# Four corners per plain cell and six vertices per skirt: every cell of the
	# two rows has one long outer edge, the four end cells a second.
	var plain: PackedVector3Array = TerrainMesher.build(flat, Rect2i(0, 0, 8, 2))[Mesh.ARRAY_VERTEX]
	check_eq(plain.size(), 16 * 4 + (16 + 4) * 6, "flat: tops + map-edge skirts")
	var cliff: HeightField = HeightField.new(TestCase.map_from_rows(rows, ["00000222", "00000222"] as Array[String]))
	check(not cliff.is_fine(Vector2i(2, 0)), "plain away from the cliff")
	check(cliff.is_fine(Vector2i(4, 0)) and cliff.is_fine(Vector2i(5, 0)), "fine on both sides of it")
	check(is_equal_approx(cliff.ground_at(Vector2(2.5, 1.0)), 0.0), "level below")
	check(is_equal_approx(cliff.ground_at(Vector2(7.5, 1.0)), 2.0 * ViewMath3D.LEVEL_H), "level above")
	check(cliff.ground_at(Vector2(4.4, 1.0)) < 0.35, "the foot stays by the low cell")
	check(cliff.ground_at(Vector2(5.6, 1.0)) > 2.0 * ViewMath3D.LEVEL_H - 0.35, "the top by the high one")


func test_ground_has_no_gaps() -> void:
	# Hills, a cliff, a ramp and a river with a ford and a bridge: neighbours
	# agree about the height along the edge they share.
	var rows: Array[String] = ["....~~...", "....~~...", "...bbbb..", "....oo...", "....~~..."]
	var heights: Array[String] = ["120000002", "120000002", "110000012", "100000012", "100000012"]
	var f: HeightField = HeightField.new(TestCase.map_from_rows(rows, heights))
	var worst: float = 0.0
	for y: int in f.height:
		for x: int in f.width:
			for n: int in 5:
				if x + 1 < f.width:
					worst = maxf(worst, absf(f.height_in(Vector2i(x, y), 1.0, n * 0.25) - f.height_in(Vector2i(x + 1, y), 0.0, n * 0.25)))
				if y + 1 < f.height:
					worst = maxf(worst, absf(f.height_in(Vector2i(x, y), n * 0.25, 1.0) - f.height_in(Vector2i(x, y + 1), n * 0.25, 0.0)))
	check(worst < 0.0001, "edges meet: %f" % worst)


func _works_map(cells: Array[Vector2i], kind: int) -> GameMap:
	var map: GameMap = map_from_rows(["......", "......", "......", "......"])
	for c: Vector2i in cells:
		map.works[map.index_of(c)] = kind
	return map


func test_trench_groove_parts() -> void:
	var lone: HeightField = HeightField.new(_works_map([Vector2i(2, 1)] as Array[Vector2i], Works.Type.TRENCH))
	check(TerrainMesher.dug(lone, Vector2i(2, 1), 1, 1), "a lone trench is dug in the middle")
	check(not TerrainMesher.dug(lone, Vector2i(2, 1), 2, 1), "but not towards plain ground")
	check(not TerrainMesher.dug(lone, Vector2i(3, 1), 1, 1), "plain cells are never dug")
	var run: HeightField = HeightField.new(_works_map([Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i], Works.Type.TRENCH))
	check(TerrainMesher.dug(run, Vector2i(1, 1), 2, 1), "the groove runs on to the next trench cell")
	check(TerrainMesher.dug(run, Vector2i(2, 1), 0, 1), "and meets it from the other side")
	var diag: HeightField = HeightField.new(_works_map([Vector2i(1, 1), Vector2i(2, 2)] as Array[Vector2i], Works.Type.TRENCH))
	check(TerrainMesher.dug(diag, Vector2i(1, 1), 2, 2), "diagonal: corner part dug")
	check(TerrainMesher.dug(diag, Vector2i(1, 1), 2, 1), "diagonal: the edge parts join it to the middle")
	check(not TerrainMesher.dug(diag, Vector2i(1, 1), 0, 0), "the far corner stays")


func test_trench_cell_mesh_has_groove_faces() -> void:
	var field: HeightField = HeightField.new(_works_map([Vector2i(2, 1)] as Array[Vector2i], Works.Type.TRENCH))
	var arrays: Array = TerrainMesher.build(field, Rect2i(2, 1, 1, 1))
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var lowest: float = INF
	var trench_faces: int = 0
	for i: int in verts.size():
		if roundi(colors[i].r * 255.0) == TerrainMesher.Kind.TRENCH:
			trench_faces += 1
			lowest = minf(lowest, verts[i].y)
	# Floor (6) plus four walls (6 each) around the lone middle part.
	check_eq(trench_faces, 30, "groove floor and its four walls")
	check(is_equal_approx(lowest, -TerrainMesher.TRENCH_DEPTH), "dug TRENCH_DEPTH down")


func test_wire_turns_along_its_run() -> void:
	var across: GameMap = _works_map([Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)] as Array[Vector2i], Works.Type.WIRE)
	check(is_equal_approx(Works3D.wire_angle(across, Vector2i(2, 1)), 0.0), "left-right run")
	var down: GameMap = _works_map([Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)] as Array[Vector2i], Works.Type.WIRE)
	check(is_equal_approx(Works3D.wire_angle(down, Vector2i(2, 1)), PI * 0.5), "up-down run")


func test_every_object_has_a_model() -> void:
	for id: StringName in FieldObject.ids():
		if id == &"obj_wire":
			continue  # turns into wire on the ground
		check(Works3D.OBJECT_KIND.has(id) != Objects3D.MODEL_OF.has(id), "%s has one kind of model" % id)
	for id: StringName in Objects3D.MODEL_OF:
		var mesh: Mesh = Objects3D.mesh_of(id)
		check(mesh != null, "%s is in objects.glb" % id)
		if mesh != null:
			var box: AABB = mesh.get_aabb()
			check(box.size.x < 1.6 and box.size.z < 1.6 and box.position.y > -0.5, "%s fits between two objects: %s" % [id, box])


func test_screen_steps_follow_the_turned_view() -> void:
	for deg: float in [0.0, 45.0, 90.0, 180.0, -120.0]:
		var yaw: float = deg_to_rad(deg)
		var b: Basis = Basis.from_euler(Vector3(-deg_to_rad(75.0), yaw, 0.0))
		var right: Vector2 = ViewMath3D.screen_to_ground(Vector2.RIGHT, yaw)
		check(right.is_equal_approx(Vector2(b.x.x, b.x.z)), "%s: right is the camera's right" % deg)
		var down: Vector2 = ViewMath3D.screen_to_ground(Vector2.DOWN, yaw)
		check(down.is_equal_approx(Vector2(b.z.x, b.z.z).normalized()), "%s: down is towards the camera" % deg)


func test_turned_view_shows_corners_and_stays_on_the_map() -> void:
	var fp: Vector2 = Vector2(40, 20)
	check(ViewMath3D.turned_footprint(fp, 0.0).is_equal_approx(fp), "not turned")
	check(ViewMath3D.turned_footprint(fp, PI * 0.5).is_equal_approx(Vector2(20, 40)), "quarter turn swaps the sides")
	for deg: int in range(-180, 181, 15):
		var yaw: float = deg_to_rad(deg)
		var half: Vector2 = ViewMath3D.turned_footprint(fp, yaw) * 0.5
		for corner: Vector2 in [half, Vector2(half.x, -half.y)]:
			# Ground to screen is the turn the other way.
			var s: Vector2 = ViewMath3D.screen_to_ground(corner, -yaw).abs()
			check(s.x <= 20.001 and s.y <= 10.001, "%d: a map corner stays in view: %s" % [deg, s])


func test_fit_size_covers_a_turned_map() -> void:
	var view: Vector2 = Vector2(1600, 900)
	var map: Vector2 = Vector2(384, 128)
	for deg: int in range(0, 181, 30):
		var yaw: float = deg_to_rad(deg)
		var fp: Vector2 = ViewMath3D.footprint(view, ViewMath3D.fit_size(view, ViewMath3D.turned_extent(map, yaw), 75.0), 75.0)
		for corner: Vector2 in [map * 0.5, Vector2(map.x, -map.y) * 0.5]:
			var s: Vector2 = ViewMath3D.screen_to_ground(corner, -yaw).abs()
			check(s.x <= fp.x * 0.5 + 0.01 and s.y <= fp.y * 0.5 + 0.01, "%d: whole map in view" % deg)


func test_minimap_frame_is_cut_not_squashed() -> void:
	var area: Rect2 = Rect2(0, 0, 100, 50)
	var inside: PackedVector2Array = PackedVector2Array([Vector2(50, 10), Vector2(60, 20), Vector2(50, 30), Vector2(40, 20)])
	var parts: Array[PackedVector2Array] = Minimap.clip_frame(inside, area)
	check_eq(parts.size(), 1, "one frame")
	check_eq(parts[0].size(), 4, "left alone inside the map")
	var over: PackedVector2Array = PackedVector2Array([Vector2(0, -20), Vector2(20, 0), Vector2(0, 20), Vector2(-20, 0)])
	for p: Vector2 in Minimap.clip_frame(over, area)[0]:
		check(area.grow(0.01).has_point(p) and p.x + p.y <= 20.01, "cut along the frame's own edge: %s" % p)


func test_lean_is_where_the_sight_line_lands() -> void:
	var rig: CameraRig3D = CameraRig3D.new()
	for deg: float in [0.0, 70.0, 180.0, -130.0]:
		for tilt: float in [CameraRig3D.TILT_NEAR, 60.0, CameraRig3D.TILT_FAR]:
			rig.yaw = deg_to_rad(deg)
			rig.tilt = tilt
			var look: Vector3 = -Basis.from_euler(Vector3(-deg_to_rad(tilt), rig.yaw, 0.0)).z
			var hit: Vector3 = ViewMath3D.ray_plane(Vector3(5, 2, 5), look, 0.0)
			check((Vector2(hit.x, hit.z) - Vector2(5, 5)).distance_to(rig.lean() * 2.0) < 0.001, "%s, %s: %s" % [deg, tilt, hit])
	rig.free()


func test_pitch_falls_evenly_on_the_way_in() -> void:
	var rig: CameraRig3D = CameraRig3D.new()
	check(is_equal_approx(rig.tilt_at(4.0), 90.0), "straight down from far away")
	check(is_equal_approx(rig.tilt_at(CameraRig3D.TOP_PX_PER_CELL), 90.0), "still there where it starts to fall")
	check(is_equal_approx(rig.tilt_at(CameraRig3D.LOW_PX_PER_CELL), 30.0), "30 degrees close in")
	check(is_equal_approx(rig.tilt_at(CameraRig3D.MAX_PX_PER_CELL), 30.0), "and no lower at the closest")
	var first: float = rig.tilt_at(20.0) - rig.tilt_at(20.0 * CameraRig3D.WHEEL_STEP)
	var later: float = rig.tilt_at(50.0) - rig.tilt_at(50.0 * CameraRig3D.WHEEL_STEP)
	check(first > 0.0 and is_equal_approx(first, later), "each step of the wheel the same: %s, %s" % [first, later])
	rig.free()


func test_a_figure_seen_from_low_down_covers_ground_behind_it() -> void:
	var lean: Vector2 = Vector2(0.0, -1.7)
	check(ViewMath3D.on_figure(Vector2(5.0, 4.3), Vector2(5, 5), 0.5, 0.15, lean), "a click on his head means him")
	check(not ViewMath3D.on_figure(Vector2(5.0, 3.8), Vector2(5, 5), 0.5, 0.15, lean), "one above it does not")
	check(not ViewMath3D.on_figure(Vector2(5.0, 5.4), Vector2(5, 5), 0.5, 0.15, lean), "nor one before his feet")


func test_a_hill_hides_what_is_behind_it() -> void:
	var hill: Callable = func(p: Vector2) -> float: return 2.0 if p.y >= 10.0 and p.y <= 12.0 else 0.0
	var low: Vector2 = Vector2(0.0, -1.7)
	check(ViewMath3D.behind_ground(Vector2(5, 9), 0.5, low, hill, 3.0), "right behind it")
	check(not ViewMath3D.behind_ground(Vector2(5, 4), 0.5, low, hill, 3.0), "far behind it")
	check(not ViewMath3D.behind_ground(Vector2(5, 13), 0.5, low, hill, 3.0), "in front of it")
	check(not ViewMath3D.behind_ground(Vector2(5, 9), 0.5, Vector2(0.0, -0.1), hill, 3.0), "seen from above")


## Alt and the mouse turn the view without a button; a drag that means
## something else, letting go and leaving the window all stop it.
func test_alt_and_the_mouse_turn_the_view() -> void:
	var rig: CameraRig3D = CameraRig3D.new()
	var move: Callable = func(alt: bool, mask: int) -> float:
		var mm: InputEventMouseMotion = InputEventMouseMotion.new()
		mm.relative = Vector2(100.0, 40.0)
		mm.alt_pressed = alt
		mm.button_mask = mask
		return rig.mouse_turn(mm)
	var alt: Callable = func(down: bool) -> void:
		var k: InputEventKey = InputEventKey.new()
		k.keycode = KEY_ALT
		k.pressed = down
		rig._input(k)
	check_eq(move.call(false, 0), 0.0, "the mouse alone does not turn it")
	alt.call(true)
	check(absf(move.call(true, 0) + 100.0 * CameraRig3D.DRAG_TURN) < 0.01, "Alt and the mouse do")
	check_eq(move.call(true, MOUSE_BUTTON_MASK_LEFT), 0.0, "not while a box is drawn")
	check_eq(move.call(true, MOUSE_BUTTON_MASK_RIGHT), 0.0, "nor a line")
	alt.call(false)
	check_eq(move.call(false, 0), 0.0, "Alt up ends it")
	alt.call(true)
	rig.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check_eq(move.call(true, 0), 0.0, "leaving the window too, even if Alt seems held on")
	rig.free()


func test_own_side_starts_at_the_bottom() -> void:
	for id: String in ["gaotai", "hecheng", "hecheng192", "hegu", "hewan"]:
		var map: GameMap = MapLoader.load_map("res://maps/" + id)
		var yaw: float = ViewMath3D.home_yaw_of(map)
		var mini: Transform2D = Minimap.placed(map.play_bounds_cells(GameMap.VIEW_EDGE_M), yaw, Rect2(5, 5, 100, 100))
		var at: Dictionary[int, Vector2] = {}
		for hq: CellGroup in map.hqs:
			at[hq.owner] = hq.center
		var way: Vector2 = (at[GameMap.Side.ENEMY] - at[GameMap.Side.PLAYER]).rotated(yaw)
		check(-way.y >= absf(way.x) * 0.9, "%s: the enemy is up the screen" % id)
		check((mini * at[GameMap.Side.PLAYER]).y > (mini * at[GameMap.Side.ENEMY]).y, "%s: and up the minimap" % id)
	check(is_zero_approx(ViewMath3D.home_yaw(Vector2(20, 170), Vector2(172, 21))), "a diagonal stays as drawn")
	check(is_equal_approx(ViewMath3D.home_yaw(Vector2(9, 5), Vector2(1, 5)), PI * 0.5), "own side on the right")


func test_minimap_lays_the_turned_map_over_its_area() -> void:
	var area: Rect2 = Rect2(10, 20, 50, 100)
	var place: Transform2D = Minimap.placed(Rect2(4, 0, 40, 20), -PI * 0.5, area)
	check((place * Vector2(4, 0)).distance_to(Vector2(10, 120)) < 0.01, "west edge at the bottom")
	check((place * Vector2(44, 20)).distance_to(Vector2(60, 20)) < 0.01, "east edge at the top")
	check((place.affine_inverse() * area.get_center()).distance_to(Vector2(24, 10)) < 0.01, "a click finds its cell")


func test_room_for_panels_is_past_the_screen_edges() -> void:
	var r: Rect2 = ViewMath3D.with_room(Rect2(0, 0, 40, 20), 3.0, 7.0, -PI * 0.5)
	check(r.is_equal_approx(Rect2(-7, 0, 50, 20)), "the west edge is the bottom one")


## No bank and no water of its own cells comes through a bridge's deck, and
## units stand on it.
func test_bridge_decks_clear_their_banks() -> void:
	for id: String in ["gaotai", "hecheng", "hecheng192", "hegu", "hewan"]:
		var map: GameMap = MapLoader.load_map("res://maps/" + id)
		var f: HeightField = HeightField.new(map)
		check(f.decks.size() == map.bridges.size(), "%s: a deck for each bridge" % id)
		var worst: float = INF
		var stands: bool = true
		for d: BridgeDeck in f.decks:
			for i: int in 200:
				for j: int in 9:
					var s: float = lerpf(d.joints[0], d.joints[-1], (i + 0.5) / 200.0)
					var p: Vector2 = d.mid + d.along * s + d.side * d.half * (j - 4) / 4.1
					var c: Vector2i = Vector2i(p.floor())
					if not f.has(c):
						continue
					var under: float = f.ground_at(p)
					if f.is_bridge(c):
						under = maxf(under, f.cell_height(c))
						stands = stands and is_equal_approx(f.stand_at(p), d.height(s))
					worst = minf(worst, d.height(s) - under)
		check(worst > 0.0, "%s: nothing comes through a deck (%.3f)" % [id, worst])
		check(stands, "%s: units stand on the deck" % id)


func test_every_object_goes_up_piece_by_piece() -> void:
	for id: StringName in FieldObject.ids():
		var whole: Mesh = BuildSites3D.model_of(id)
		var made: ArrayMesh = BuildSites3D.pieces_of(id)
		check(made.get_aabb().is_equal_approx(whole.get_aabb()), "%s ends up as its own model" % id)
		var turns: Dictionary[float, bool] = {}
		for surface: int in made.get_surface_count():
			var custom: PackedFloat32Array = made.surface_get_arrays(surface)[Mesh.ARRAY_CUSTOM0]
			for i: int in range(3, custom.size(), 4):
				turns[custom[i]] = true
				if custom[i] < 0.0 or custom[i] >= 1.0:
					check(false, "%s: turn %f" % [id, custom[i]])
					return
		check(turns.size() > 3, "%s has %d pieces" % [id, turns.size()])
