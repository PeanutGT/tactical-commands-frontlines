extends TestCase
## Playable-area mask (map format v3): which ground is in play, units kept
## inside it, and the camera bounds around it.

const SquadsTest = preload("res://tests/test_squads.gd")


static func _fixture() -> GameMap:
	return MapLoader.load_map("res://tests/maps/v3_mask")


## 4×2 cells of 20 m with a 5 m mask: the right half of the top row is out.
static func _masked_map() -> GameMap:
	var map: GameMap = map_from_rows(["........", "........", "........", "........"])
	var w: int = 32
	var h: int = 16
	var rgba: PackedByteArray = PackedByteArray()
	for y: int in h:
		for x: int in w:
			var out: bool = x >= 16 and y < 8
			var v: int = 0 if out else 255
			rgba.append_array(PackedByteArray([v, v, v, 255]))
	map.set_play_mask(rgba, w, h)
	return map


func test_mask_marks_cells_in_and_out_of_play() -> void:
	var map: GameMap = _fixture()
	check(not map.is_playable(Vector2i(6, 0)), "top-right corner is out")
	check(not map.is_playable(Vector2i(7, 1)), "top-right corner is out")
	check(map.is_playable(Vector2i(6, 2)), "below the corner is in")
	check(map.is_playable(Vector2i(0, 0)), "a cell half in play counts as in")
	check(map.is_playable(Vector2i(1, 3)), "bottom row half in play counts as in")
	check(not map.is_playable(Vector2i(0, 3)), "corner cell only a quarter in play is out")


func test_mask_is_finer_than_cells() -> void:
	var map: GameMap = _fixture()
	check(not map.is_playable_m(Vector2(3.0, 40.0)), "left 10 m strip is out")
	check(not map.is_playable_m(Vector2(8.0, 40.0)), "still in the strip")
	check(map.is_playable_m(Vector2(12.0, 40.0)), "past the strip")
	check(not map.is_playable_m(Vector2(50.0, 75.0)), "bottom 10 m strip is out")
	check(not map.is_playable_m(Vector2(-1.0, 40.0)), "off the map")


func test_transparent_or_black_is_out_white_is_in() -> void:
	var map: GameMap = map_from_rows(["..", ".."])
	var rgba: PackedByteArray = PackedByteArray([255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 0, 255, 200, 200, 200, 255])
	check_eq(map.set_play_mask(rgba, 2, 2), "", "same size as the terrain")
	check(map.is_playable(Vector2i(0, 0)), "white")
	check(not map.is_playable(Vector2i(1, 0)), "transparent")
	check(not map.is_playable(Vector2i(0, 1)), "black")
	check(map.is_playable(Vector2i(1, 1)), "light grey")


func test_mask_size_must_fit_the_map() -> void:
	var map: GameMap = map_from_rows(["....", "...."])
	var rgba: PackedByteArray = PackedByteArray()
	rgba.resize(3 * 2 * 4)
	check(map.set_play_mask(rgba, 3, 2) != "", "3 px across a 4-cell map")
	rgba.resize(8 * 3 * 4)
	check(map.set_play_mask(rgba, 8, 3) != "", "different scale across and down")


func test_units_cannot_stand_or_path_outside() -> void:
	var map: GameMap = _masked_map()
	check(not Movement.passable(map, Vector2i(5, 0), false), "infantry cannot stand outside")
	check(not Movement.passable(map, Vector2i(5, 0), true), "vehicles cannot stand outside")
	check(Movement.passable(map, Vector2i(5, 2), false), "inside is fine")
	var path: Array[Vector2i] = Pathfinder.new(map).find_path(Vector2i(0, 0), Vector2i(7, 0), false)
	check(not path.is_empty(), "walks towards the target")
	for c: Vector2i in path:
		check(map.is_playable(c), "path stays in play (%s)" % c)


func test_squad_ordered_outside_stays_inside() -> void:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(40))
	var map: GameMap = map_from_rows(rows)
	# Everything east of x = 400 m is out of play.
	var rgba: PackedByteArray = PackedByteArray()
	for y: int in 20:
		for x: int in 40:
			var v: int = 255 if x < 20 else 0
			rgba.append_array(PackedByteArray([v, v, v, 255]))
	check_eq(map.set_play_mask(rgba, 40, 20), "", "mask fits")
	var w: SoldierWorld = SoldierWorld.new(map, 3)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 9, true, false)
	w.order_move(sq, Vector2(700.0, 200.0))
	SquadsTest.run(w, 60.0)
	for s: Soldier in sq.soldiers:
		check(map.is_playable(map.cell_of_m(Vector2(s.pos.x, s.pos.y))), "soldier inside (%.0f, %.0f)" % [s.pos.x, s.pos.y])


func test_play_bounds_wrap_the_playable_ground() -> void:
	var map: GameMap = _fixture()
	check_eq(map.play_bounds_m(0.0), Rect2(10.0, 0.0, 150.0, 70.0), "tight bounds")
	check_eq(map.play_bounds_m(5.0), Rect2(5.0, 0.0, 155.0, 75.0), "plus an edge, clipped to the map")
	check_eq(map.play_bounds_m(100.0), Rect2(0.0, 0.0, 160.0, 80.0), "never past the map")
	check_eq(map.play_bounds_cells(0.0), Rect2(0.5, 0.0, 7.5, 3.5), "same in cells")


func test_camera_2d_stays_inside_a_rect() -> void:
	var rect: Rect2 = Rect2(100.0, 50.0, 1000.0, 400.0)
	var view: Vector2 = Vector2(200.0, 100.0)
	check_eq(CameraMath.clamp_position_in(Vector2(0.0, 0.0), view, 1.0, rect), Vector2(200.0, 100.0), "pushed in from the corner")
	check_eq(CameraMath.clamp_position_in(Vector2(5000.0, 5000.0), view, 1.0, rect), Vector2(1000.0, 400.0), "pushed in from the far side")
	check_eq(CameraMath.clamp_position_in(Vector2(500.0, 200.0), view, 1.0, rect), Vector2(500.0, 200.0), "inside is left alone")
	check_eq(CameraMath.clamp_position_in(Vector2(0.0, 0.0), Vector2(4000.0, 2000.0), 1.0, rect), rect.get_center(), "view wider than the rect: centred")
	check_eq(CameraMath.clamp_position(Vector2(0.0, 0.0), view, 1.0, Vector2(1000.0, 400.0)), Vector2(100.0, 50.0), "whole-map clamp unchanged")


func test_camera_3d_stays_inside_a_rect() -> void:
	var rect: Rect2 = Rect2(10.0, 20.0, 100.0, 40.0)
	var fp: Vector2 = Vector2(20.0, 10.0)
	check_eq(ViewMath3D.clamp_target_in(Vector2.ZERO, fp, rect), Vector2(20.0, 25.0), "pushed in")
	check_eq(ViewMath3D.clamp_target_in(Vector2(60.0, 40.0), fp, rect), Vector2(60.0, 40.0), "inside")
	check_eq(ViewMath3D.clamp_target_in(Vector2.ZERO, Vector2(500.0, 500.0), rect), rect.get_center(), "footprint bigger: centred")


func test_order_outside_play_is_refused_with_a_note() -> void:
	var sim: Simulation = Simulation.new(_masked_map())
	var u: SimUnit = sim.spawn(UnitType.infantry(), 0, Vector2i(1, 1))
	var layer: UnitLayer = UnitLayer.new()
	var style: StylePack = StylePack.new()
	var ctl: SelectionController = SelectionController.new()
	ctl.setup(sim, layer, style, null)
	layer.selected[u.id] = true
	var notes: Array[String] = []
	ctl.order_note.connect(func(t: String) -> void: notes.append(t))
	var px: float = float(style.cell_px)
	ctl._order_move(Vector2(6.5, 0.5) * px)
	check_eq(sim._pending.size(), 0, "no move into the cut-out corner")
	check_eq(notes, [SelectionController.OUTSIDE_NOTE] as Array[String], "player is told why")
	ctl._order_arrow(Vector2(7.5, 1.5) * px)
	check_eq(sim._pending.size(), 0, "no attack arrow there either")
	ctl._order_move(Vector2(2.5, 2.5) * px)
	check_eq(sim._pending.size(), 1, "inside the play area still works")
	ctl.free()
	layer.free()


func test_nearest_playable_cell() -> void:
	var map: GameMap = _masked_map()
	check_eq(map.nearest_playable(Vector2i(1, 1)), Vector2i(1, 1), "a cell in play is its own answer")
	check_eq(map.nearest_playable(Vector2i(6, 0)), Vector2i(6, 2), "straight down out of the cut-out corner")
	check_eq(map.nearest_playable(Vector2i(4, 1)), Vector2i(3, 1), "west edge of the corner goes west")
	var plain: GameMap = map_from_rows(["....", "...."])
	check_eq(plain.nearest_playable(Vector2i(9, -3)), Vector2i(3, 0), "no mask: clamped to the map")


func test_path_to_a_goal_outside_play_stops_at_its_edge() -> void:
	var map: GameMap = _masked_map()
	var path: Array[Vector2i] = Pathfinder.new(map).find_path(Vector2i(0, 3), Vector2i(7, 0), false)
	check(not path.is_empty(), "the unit still moves")
	check_eq(path[-1], Vector2i(7, 2), "ends at the in-play cell nearest the goal")
	for c: Vector2i in path:
		check(map.is_playable(c), "path stays in play at %s" % c)


class Rig extends CameraRig3D:
	func _view() -> Vector2:
		return Vector2(1600, 900)


class Flat extends CameraController:
	func _view() -> Vector2:
		return Vector2(1600, 900)


func test_any_edge_of_the_map_comes_to_the_middle_of_the_view() -> void:
	var rect: Rect2 = Rect2(10.0, 20.0, 100.0, 40.0)
	var rig: Rig = Rig.new()
	rig.setup(Vector2(120.0, 80.0), 0.0, 16, rect)
	var flat: Flat = Flat.new()
	flat.setup(Vector2(1920.0, 1280.0), Rect2(rect.position * 16.0, rect.size * 16.0))
	for yaw: float in [0.0, 0.8, PI * 0.5, -2.5] as Array[float]:
		rig.set_yaw(yaw)
		flat.set_home(yaw)
		for ppc: float in [rig.min_px_per_cell(), 24.0, 128.0] as Array[float]:
			rig._apply(ppc, rig.target)
			flat.zoom_at(ppc / 16.0, Vector2.ZERO)
			for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)] as Array[Vector2]:
				rig.center_on(corner)
				flat.center_on(corner * 16.0)
				check(rig.target.is_equal_approx(corner), "3D %s, %s: %s" % [yaw, ppc, rig.target])
				check(flat.position.is_equal_approx(corner * 16.0), "2D %s, %s: %s" % [yaw, ppc, flat.position])
	rig.center_on(Vector2(-500.0, 500.0))
	check_eq(rig.target, Vector2(10.0, 60.0), "and no further")
	rig.free()
	flat.free()


func test_zooming_out_settles_over_the_map() -> void:
	check_eq(CameraMath.settle_share(1.0, 2.0, 0.5), 0.0, "not on the way in")
	check_eq(CameraMath.settle_share(2.0, 0.5, 0.5), 1.0, "all the way at the furthest")
	check_eq(CameraMath.settle_share(0.5, 0.5, 0.5), 0.0, "already there: left where the player put it")
	var once: float = 1.0 - CameraMath.settle_share(8.0, 2.0, 0.5)
	var twice: float = (1.0 - CameraMath.settle_share(8.0, 4.0, 0.5)) * (1.0 - CameraMath.settle_share(4.0, 2.0, 0.5))
	check(is_equal_approx(once, twice), "the same however many steps: %s, %s" % [once, twice])
