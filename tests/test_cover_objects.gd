extends TestCase
## Cover objects (map format v3): low walls, ruins, hedges, trenches and
## sandbags on the 5 m tactical grid, and soldiers using them.

const SquadsTest = preload("res://tests/test_squads.gd")


func test_parse_object_with_defaults() -> void:
	var errors: PackedStringArray = PackedStringArray()
	var o: CoverObject = CoverObject.from_dict({"kind": "sandbag", "x": 100, "y": 50}, errors)
	check_eq(errors, PackedStringArray(), "no errors")
	check_eq(o.kind, CoverObject.Kind.SANDBAG, "kind")
	check_eq(o.pos, Vector2(100.0, 50.0), "position in metres")
	check_eq(o.length_m, CoverObject.DEFAULT_LENGTH_M[CoverObject.Kind.SANDBAG], "default length")
	check_eq(o.depth_m, CoverObject.DEFAULT_DEPTH_M[CoverObject.Kind.SANDBAG], "default depth")
	check_eq(o.rot_deg, 0.0, "default rotation")


func test_every_kind_has_a_key_and_cover() -> void:
	for k: int in CoverObject.Kind.size():
		var errors: PackedStringArray = PackedStringArray()
		var o: CoverObject = CoverObject.from_dict({"kind": CoverObject.KEYS[k], "x": 0, "y": 0}, errors)
		check(o != null and o.kind == k, "kind %s parses" % CoverObject.KEYS[k])
		check(CoverObject.COVER[k] > 0.0 and CoverObject.COVER[k] < 1.0, "kind %s cover in (0, 1)" % CoverObject.KEYS[k])


func test_bad_objects_are_reported() -> void:
	var cases: Array[Dictionary] = [
		{"kind": "castle", "x": 0, "y": 0},
		{"x": 0, "y": 0},
		{"kind": "low_wall", "y": 0},
		{"kind": "low_wall", "x": 0, "y": 0, "length": -1},
	]
	for d: Dictionary in cases:
		var errors: PackedStringArray = PackedStringArray()
		check(CoverObject.from_dict(d, errors) == null and not errors.is_empty(), "rejected: %s" % str(d))


func test_parse_list_reports_index() -> void:
	var errors: PackedStringArray = PackedStringArray()
	var list: Array[CoverObject] = CoverObject.parse_list({"objects": [{"kind": "hedge", "x": 1, "y": 2}, {"kind": "moat", "x": 0, "y": 0}]}, errors)
	check(list.is_empty(), "a bad entry fails the whole layer")
	check(errors.size() == 1 and errors[0].contains("1"), "names the bad entry: %s" % str(errors))


func test_object_covers_tactical_cells_along_it() -> void:
	var o: CoverObject = CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(50.0, 32.5), 10.0, 0.0)
	var cells: Array[Vector2i] = o.tactical_cells(5.0)
	cells.sort()
	check_eq(cells, [Vector2i(9, 6), Vector2i(10, 6)] as Array[Vector2i], "a 10 m wall across two 5 m cells")
	var turned: CoverObject = CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(52.5, 30.0), 10.0, 90.0)
	var tc: Array[Vector2i] = turned.tactical_cells(5.0)
	tc.sort()
	check_eq(tc, [Vector2i(10, 5), Vector2i(10, 6)] as Array[Vector2i], "turned 90 degrees runs north-south")


func test_cover_field_reads_objects_on_the_fine_grid() -> void:
	var map: GameMap = map_from_rows(["......", "......", "......"])
	map.cover_objects = [CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(50.0, 32.5), 10.0, 0.0)] as Array[CoverObject]
	var c: CoverField = CoverField.new(map)
	check(is_equal_approx(c.cover_at(Vector2(48.0, 33.0)), CoverObject.COVER[CoverObject.Kind.LOW_WALL]), "at the wall")
	check_eq(c.cover_at(Vector2(48.0, 40.0)), 0.0, "5 m away in the same 20 m cell: open")
	check_eq(c.cover_at(Vector2(30.0, 33.0)), 0.0, "past the end of the wall: open")


func test_best_place_finds_a_wall_inside_an_open_cell() -> void:
	var map: GameMap = map_from_rows(["......", "......", "......"])
	map.cover_objects = [CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(50.0, 32.5), 10.0, 0.0)] as Array[CoverObject]
	var c: CoverField = CoverField.new(map)
	var p: Vector2 = c.best_against(Vector2(50.0, 45.0), 20.0, Vector2(50.0, -200.0))
	check(is_equal_approx(c.cover_at(p), CoverObject.COVER[CoverObject.Kind.LOW_WALL]), "moves behind the wall (%s)" % p)
	check(p.distance_to(Vector2(50.0, 45.0)) < 15.0, "nearest point of the wall (%s)" % p)
	check_eq(c.best_against(Vector2(110.0, 50.0), 10.0, Vector2(110.0, -200.0)), Vector2(110.0, 50.0), "nothing in reach: stay")


func test_best_place_prefers_better_cover() -> void:
	var map: GameMap = map_from_rows(["......", "......", "......"])
	map.works[map.index_of(Vector2i(4, 1))] = Works.Type.TRENCH
	map.cover_objects = [CoverObject.make(CoverObject.Kind.HEDGE, Vector2(70.0, 32.5), 10.0, 0.0)] as Array[CoverObject]
	var c: CoverField = CoverField.new(map)
	var p: Vector2 = c.best_against(Vector2(70.0, 30.0), 30.0, Vector2(70.0, -200.0))
	check_eq(map.cell_of_m(p), Vector2i(4, 1), "the trench beats the hedge")


func test_cover_outside_play_is_never_chosen() -> void:
	var map: GameMap = map_from_rows(["......", "......", "......"])
	var rgba: PackedByteArray = PackedByteArray()
	for y: int in 12:
		for x: int in 24:
			var v: int = 0 if x < 12 else 255
			rgba.append_array(PackedByteArray([v, v, v, 255]))
	check_eq(map.set_play_mask(rgba, 24, 12), "", "mask fits")
	map.cover_objects = [CoverObject.make(CoverObject.Kind.SANDBAG, Vector2(52.5, 32.5), 5.0, 0.0)] as Array[CoverObject]
	var c: CoverField = CoverField.new(map)
	check_eq(c.best_against(Vector2(62.5, 32.5), 20.0, Vector2(62.5, -200.0)), Vector2(62.5, 32.5), "the sandbags are out of play")


func test_squad_under_fire_takes_cover_behind_walls() -> void:
	var map: GameMap = SquadsTest.open_map()
	# Two low walls facing the enemy, 15 m ahead of where the squad stops.
	map.cover_objects = [
		CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(255.0, 200.0), 20.0, 90.0),
		CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(255.0, 222.0), 20.0, 90.0),
	] as Array[CoverObject]
	var w: SoldierWorld = SoldierWorld.new(map, 5)
	var a: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(240.0, 210.0), 9, true, true)
	w.add_squad(GameMap.Side.ENEMY, Vector2(480.0, 210.0), 9, true, true)
	SquadsTest.run(w, 25.0)
	var behind: int = 0
	for s: Soldier in a.soldiers:
		if s.state == Soldier.State.OK and is_equal_approx(s.cover, CoverObject.COVER[CoverObject.Kind.LOW_WALL]):
			behind += 1
	check(behind >= 4, "most of the squad behind the walls (%d)" % behind)


func test_fixture_objects_on_the_loaded_map() -> void:
	var map: GameMap = MapLoader.load_map("res://tests/maps/v3_mask")
	var c: CoverField = CoverField.new(map)
	check(is_equal_approx(c.cover_at(Vector2(48.0, 33.0)), CoverObject.COVER[CoverObject.Kind.LOW_WALL]), "loaded wall gives cover")
	check(is_equal_approx(c.cover_at(Vector2(30.0, 60.0)), CoverObject.COVER[CoverObject.Kind.RUIN]), "loaded ruin gives cover")
