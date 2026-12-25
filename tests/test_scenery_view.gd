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


func test_clutter_sinks_into_the_ground_from_afar() -> void:
	var s: Scenery3D = _view(TestCase.map_from_rows(["....", "...."], ["0000", "0000"]))
	var clutter: ShaderMaterial = s.material_of(Scenery3D.Family.CLUTTER)
	s.set_zoom(60.0)
	var near: float = clutter.get_shader_parameter("mute")
	check_eq(clutter.get_shader_parameter("presence"), 1.0, "all there close up")
	s.set_zoom(14.0)
	check(clutter.get_shader_parameter("mute") > near, "closer to the ground's colour from afar")
	check(clutter.get_shader_parameter("presence") < 1.0, "thinning out from afar")
	check(s.material_of(Scenery3D.Family.SMALL).get_shader_parameter("mute") == null, "field works keep their colours")
	s.free()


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


## Every piece of hedge is drawn where, and as long and deep as, it gives
## cover.
func test_hedges_are_drawn_where_they_cover() -> void:
	for dir: String in ["res://maps/hegu", "res://maps/hewan"]:
		var map: GameMap = MapLoader.load_map(dir)
		var s: Scenery3D = _view(map)
		var mpc: float = map.config.meters_per_cell
		var big: float = map.config.size_scale
		var off: int = 0
		for k: int in map.cover_objects.size():
			var o: CoverObject = map.cover_objects[k]
			if o.kind != CoverObject.Kind.HEDGE:
				continue
			var at: PackedInt32Array = s._object_at[k]
			var b: Scenery3D.Batch = s.batches[at[0]]
			var x: Vector3 = b.basis(at[1]).x
			var model_m: float = Scenery3D.SHORT_HEDGE_MODEL_M if o.length_m <= Scenery3D.SHORT_HEDGE_M * big else 15.0
			var place: Vector3 = b.place(at[1])
			if Vector2(place.x, place.z).distance_to(o.pos / mpc) > 0.05 \
					or absf(x.length() * model_m * big - o.length_m) > 0.1 \
					or absf(b.basis(at[1]).z.length() * Scenery3D.HEDGE_MODEL_DEPTH_M * big - o.depth_m) > 0.05 \
					or absf(Vector2(x.x, x.z).normalized().cross(Vector2.from_angle(deg_to_rad(o.rot_deg)))) > 0.02:
				off += 1
		check_eq(off, 0, "%s: hedges drawn off their cover" % dir)
		s.free()


## Houses are drawn on the ground they block and beside the roads as those
## are drawn, not on them.
func test_houses_stand_beside_the_roads() -> void:
	for dir: String in ["res://maps/hegu", "res://maps/hewan"]:
		var map: GameMap = MapLoader.load_map(dir)
		var s: Scenery3D = _view(map)
		var live: Scenery = Scenery.new(map)
		var roads: Image = GroundMasks.new(map).road_image()
		var on_road: Array[Vector2i] = []
		var outside: int = 0
		var small: int = 0
		for k: int in live.buildings.size():
			var r: Rect2i = live.buildings[k].rect
			small += 1 if r.get_area() < 2 else 0
			var at: PackedInt32Array = s._building_at[k]
			var b: Scenery3D.Batch = s.batches[at[0]]
			var box: AABB = b.near.get_aabb()
			var deep: float = 0.0
			for n: int in 25:
				# Spots all over its outline and floor.
				var spot: Vector3 = Vector3(box.position.x + box.size.x * (n % 5) * 0.25, 0.0, box.position.z + box.size.z * (n / 5) * 0.25)
				var p3: Vector3 = b.place(at[1]) + b.basis(at[1]) * spot
				var p: Vector2 = Vector2(p3.x, p3.z)
				var px: Vector2i = Vector2i(p * RoadLines.FINE).clamp(Vector2i.ZERO, roads.get_size() - Vector2i.ONE)
				var c: Color = roads.get_pixelv(px)
				deep = maxf(deep, maxf(RoadLines.MAIN_WIDTH * 0.5 - c.r * RoadLines.REACH, RoadLines.LANE_WIDTH * 0.5 - c.g * RoadLines.REACH))
				if not Rect2(r).grow(0.45).has_point(p):
					outside += 1
			if deep > 0.3:
				on_road.append(r.position)
		check(on_road.is_empty(), "%s: houses on a road: %s" % [dir, on_road])
		check_eq(outside, 0, "%s: corners far off the cells they block" % dir)
		check_eq(small, 0, "%s: houses of a single cell" % dir)
		s.free()


func _count(s: Scenery3D, family: Scenery3D.Family) -> int:
	var n: int = 0
	for b: Scenery3D.Batch in s.batches:
		if b.family == family:
			n += b.count
	return n
