extends TestCase
## Fields of standing crops as turned rectangles (CropFields).


func test_a_field_is_drawn_inside_its_hedge() -> void:
	for dir: String in ["res://maps/hegu", "res://maps/hewan"]:
		var map: GameMap = MapLoader.load_map(dir)
		var crops: CropFields = CropFields.new(TerrainLayer.ground_types(map), map.width, map.height)
		check(crops.middles.size() > 20, "%s: %d fields" % [dir, crops.middles.size()])
		var spilt: int = 0
		var rows: int = 0
		for o: CoverObject in map.cover_objects:
			if o.kind != CoverObject.Kind.HEDGE:
				continue
			var p: Vector2 = o.pos / map.config.meters_per_cell
			for f: int in crops.middles.size():
				if crops.depth(f, p) > -0.6:
					rows += 1
					spilt += 1 if crops.depth(f, p) > 0.1 else 0
		check(rows > 100, "%s: %d pieces of hedge along fields" % [dir, rows])
		check(spilt * 50 < rows, "%s: grain past %d of %d pieces" % [dir, spilt, rows])


func test_every_crop_cell_belongs_to_a_field() -> void:
	var ground: PackedInt32Array = PackedInt32Array()
	for y: int in 12:
		for x: int in 20:
			ground.append(Terrain.Type.CROPS if x >= 4 and x < 14 and y >= 3 and y < 9 else Terrain.Type.PLAIN)
	var crops: CropFields = CropFields.new(ground, 20, 12)
	check_eq(crops.middles.size(), 1, "one field")
	check(crops.middles[0].distance_to(Vector2(9, 6)) < 0.01, "its middle")
	check(crops.depth(0, Vector2(9, 6)) > 2.0, "deep inside")
	check(crops.depth(0, Vector2(4.05, 6)) < 0.0, "bare along the hedge")
	check_eq(crops.field_at[0], -1, "grass belongs to none")
