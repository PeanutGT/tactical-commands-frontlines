extends TestCase
## The 3D scenery (Scenery3D): every model it asks for is in the file, and
## what stands on the map is what is drawn, before and after it falls.


func _view(map: GameMap) -> Scenery3D:
	var s: Scenery3D = Scenery3D.new()
	s.setup(map, HeightField.new(map))
	return s


func test_every_model_exists() -> void:
	var names: Array[String] = []
	for list: Array[String] in [Scenery3D.TREES_NEEDLE, Scenery3D.TREES_LEAF, Scenery3D.BUILDINGS_1, Scenery3D.BUILDINGS_2, Scenery3D.BUILDINGS_4]:
		names.append_array(list)
	check_eq(Scenery3D.OBJECTS.size(), CoverObject.Kind.size(), "a row for every kind of object")
	check_eq(CoverObjectsLayer.FILL.size(), CoverObject.Kind.size(), "a 2D colour for every kind")
	for row: Array in Scenery3D.OBJECTS:
		names.append_array(row[0])
		names.append(row[1])
	names.append_array(Scenery3D.SHORT_HEDGES)
	for n: String in names:
		var mesh: Mesh = Scenery3D.mesh_of(n)
		check(mesh != null, "model %s" % n)
		if mesh == null:
			continue
		var paint: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var lit: bool = false
		for c: Color in paint:
			lit = lit or c.get_luminance() > 0.05
		check(lit, "model %s is painted" % n)


func test_draws_every_building_and_tree() -> void:
	var map: GameMap = TestCase.map_from_rows(["....##..", "..f.##..", "..f....#", "........"], ["00000000", "00000000", "00000000", "00000000"])
	var s: Scenery3D = _view(map)
	var trees: int = 0
	var buildings: int = 0
	for b: Scenery3D.Batch in s.batches:
		if b.family == Scenery3D.Family.TREE:
			trees += b.count
		elif b.family == Scenery3D.Family.BUILDING:
			buildings += b.count
		check_eq(b.mm.instance_count, b.count, "uploaded")
		check_eq(b.buf.size(), b.count * Scenery3D.STRIDE, "buffer")
	check(trees >= 2 * Scenery3D.TREES_MIN, "trees on both wood cells (%d)" % trees)
	check_eq(buildings, Scenery.new(map).buildings.size(), "one model a building")
	s.free()


func test_fallen_building_and_broken_object_change_model() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu")
	var s: Scenery3D = _view(map)
	var live: Scenery = Scenery.new(map)
	s.start_match(live)
	var rubble: int = _count(s, Scenery3D.Family.RUBBLE)
	live.damage_object(0, 100000.0)
	live.damage_cell(live.buildings[0].rect.position, 100000.0)
	s._process(0.1)
	check(map.cover_objects[0].broken, "object broke")
	check(_count(s, Scenery3D.Family.RUBBLE) > rubble, "rubble where the building stood")
	s.free()


## A hedge bends by being many short pieces: each is drawn where, and as long
## and deep as, it gives cover.
func test_hedges_are_drawn_where_they_cover() -> void:
	for dir: String in ["res://maps/hegu", "res://maps/hewan"]:
		var map: GameMap = MapLoader.load_map(dir)
		var s: Scenery3D = _view(map)
		var mpc: float = map.config.meters_per_cell
		var turns: Dictionary[int, bool] = {}
		var off: int = 0
		for k: int in map.cover_objects.size():
			var o: CoverObject = map.cover_objects[k]
			if o.kind != CoverObject.Kind.HEDGE:
				continue
			turns[roundi(o.rot_deg)] = true
			var at: PackedInt32Array = s._object_at[k]
			var b: Scenery3D.Batch = s.batches[at[0]]
			var x: Vector3 = b.basis(at[1]).x
			var model_m: float = Scenery3D.SHORT_HEDGE_MODEL_M if o.length_m <= Scenery3D.SHORT_HEDGE_M else 15.0
			var place: Vector3 = b.place(at[1])
			if Vector2(place.x, place.z).distance_to(o.pos / mpc) > 0.05 \
					or absf(x.length() * model_m - o.length_m) > 0.1 \
					or absf(b.basis(at[1]).z.length() * Scenery3D.HEDGE_MODEL_DEPTH_M - o.depth_m) > 0.05 \
					or absf(Vector2(x.x, x.z).normalized().cross(Vector2.from_angle(deg_to_rad(o.rot_deg)))) > 0.02:
				off += 1
		check_eq(off, 0, "%s: hedges drawn off their cover" % dir)
		check(turns.size() > 90, "%s: hedges run every way (%d)" % [dir, turns.size()])
		s.free()


func _count(s: Scenery3D, family: Scenery3D.Family) -> int:
	var n: int = 0
	for b: Scenery3D.Batch in s.batches:
		if b.family == family:
			n += b.count
	return n
