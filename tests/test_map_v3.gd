extends TestCase
## Map format version 3 (docs/core_redesign.md section 13): tile size,
## tactical and coarse grids, the playable-area mask and the cover-object
## layer; older maps still load as before.

const FIXTURE: String = "res://tests/maps/v3_mask"

static var _v3: GameMap


static func _fixture() -> GameMap:
	if _v3 == null:
		_v3 = MapLoader.load_map(FIXTURE)
	return _v3


func test_v3_config_reads_grids_and_files() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 3, "id": "n", "tileM": 20, "tacticalM": 5, "coarseM": 40,
		"files": {"mask": "area.png", "cover": "objects.json"}})
	check_eq(c.version, 3, "version")
	check_eq(c.tile_m, 20.0, "tile size")
	check_eq(c.meters_per_cell, 20.0, "tile size is the cell size the sim uses")
	check_eq(c.tactical_m, 5.0, "tactical grid")
	check_eq(c.coarse_m, 40.0, "coarse grid")
	check_eq(c.mask_file, "area.png", "mask file")
	check_eq(c.cover_file, "objects.json", "cover file")
	check_eq(c.errors(), PackedStringArray(), "valid")


func test_v3_config_defaults() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": 3, "id": "n", "tileM": 20})
	check_eq(c.tactical_m, 5.0, "tactical defaults to 5 m")
	check_eq(c.coarse_m, 40.0, "coarse defaults to two tiles")
	check_eq(c.mask_file, "mask.png", "default mask file")
	check_eq(c.cover_file, "cover.json", "default cover file")


func test_older_configs_have_no_mask_or_cover_and_same_grids() -> void:
	for d: Dictionary in [{"id": "v1", "metersPerCell": 20}, {"version": 2, "id": "v2", "metersPerCell": 20}]:
		var c: MapConfig = MapConfig.from_dict(d)
		check_eq(c.mask_file, "", "%s: no mask" % c.id)
		check_eq(c.cover_file, "", "%s: no cover objects" % c.id)
		check_eq(c.tile_m, 20.0, "%s: tile size from metersPerCell" % c.id)
		check_eq(c.tactical_m, 5.0, "%s: tactical grid" % c.id)
		check_eq(c.coarse_m, 40.0, "%s: coarse grid" % c.id)
		check_eq(c.errors(), PackedStringArray(), "%s: valid" % c.id)


func test_v3_config_rejects_bad_grids() -> void:
	var bad: Array[Dictionary] = [
		{"tileM": 0},
		{"tileM": 20, "tacticalM": 6},
		{"tileM": 20, "coarseM": 50},
		{"tileM": 20, "coarseM": 30},
		{"tileM": 20, "coarseM": 10},
	]
	for d: Dictionary in bad:
		d["version"] = 3
		d["id"] = "bad"
		check(not MapConfig.from_dict(d).errors().is_empty(), "rejected: %s" % str(d))


func test_v3_map_loads_with_mask_and_cover() -> void:
	var map: GameMap = _fixture()
	check(map != null, "fixture loads")
	if map == null:
		return
	check_eq(Vector2i(map.width, map.height), Vector2i(8, 4), "size from the terrain PNG")
	check_eq(map.tactical_size(), Vector2i(32, 16), "5 m tactical grid")
	check_eq(map.coarse_size(), Vector2i(4, 2), "40 m coarse grid")
	check(map.play_area != null, "has a play area")
	check_eq(map.cover_objects.size(), 3, "cover objects")
	check_eq(map.cover_objects[0].kind, CoverObject.Kind.LOW_WALL, "first is a low wall")


func test_unsupported_version_does_not_load() -> void:
	var c: MapConfig = MapConfig.from_dict({"version": MapConfig.LATEST_VERSION + 1, "id": "future"})
	check(not c.errors().is_empty(), "newer than the game knows")


func test_old_maps_still_load_whole_map_playable() -> void:
	for dir: String in ["res://maps/hecheng", "res://maps/gaotai", "res://maps/hecheng192", "res://maps/hegu"]:
		var map: GameMap = MapLoader.load_map(dir)
		check(map != null, "%s loads" % dir)
		if map == null:
			continue
		check(map.play_area == null, "%s: no mask" % dir)
		check_eq(map.playable.count(1), map.width * map.height, "%s: every cell playable" % dir)
		check(map.cover_objects.is_empty(), "%s: no cover objects" % dir)
		check_eq(map.play_bounds_m(0.0), Rect2(Vector2.ZERO, Vector2(map.width, map.height) * map.config.tile_m), "%s: bounds = whole map" % dir)
