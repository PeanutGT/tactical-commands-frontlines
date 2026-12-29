class_name MapLoader
extends RefCounted
## Reads a map folder (map.json + PNGs) into a GameMap.
## New maps need each PNG set to import as "Image" (Import dock > Import As).


static func load_map(dir: String) -> GameMap:
	var json_path: String = dir.path_join("map.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not parsed is Dictionary:
		push_error("%s: cannot read map.json" % json_path)
		return null
	var config: MapConfig = MapConfig.from_dict(parsed)
	var problems: PackedStringArray = config.errors()
	if not problems.is_empty():
		push_error("%s: %s" % [json_path, "; ".join(problems)])
		return null

	var terrain_img: Image = _read_rgba(dir.path_join(config.terrain_file))
	if terrain_img == null:
		return null
	var height_data: PackedByteArray = PackedByteArray()
	if config.height_file != "":
		var height_img: Image = _read_rgba(dir.path_join(config.height_file))
		if height_img == null:
			return null
		height_data = height_img.get_data()
	# Version 2: works.png is optional; without it the map has no works.
	var works_data: PackedByteArray = PackedByteArray()
	var works_path: String = dir.path_join(config.works_file)
	if config.works_file != "" and ResourceLoader.exists(works_path):
		var works_img: Image = _read_rgba(works_path)
		if works_img == null:
			return null
		works_data = works_img.get_data()
	var map: GameMap = GameMap.build(config, terrain_img.get_data(), terrain_img.get_width(), terrain_img.get_height(), height_data, works_data)
	if map == null:
		return null
	if map.unmatched_point_specs > 0:
		push_warning("%s: %d map.json point entries lie near no point" % [json_path, map.unmatched_point_specs])
	# Version 3: the playable-area mask and the cover objects are optional.
	var mask_path: String = dir.path_join(config.mask_file)
	if config.mask_file != "" and ResourceLoader.exists(mask_path):
		var mask_img: Image = _read_rgba(mask_path)
		if mask_img == null:
			return null
		var err: String = map.set_play_mask(mask_img.get_data(), mask_img.get_width(), mask_img.get_height())
		if err != "":
			push_error("%s: %s" % [mask_path, err])
			return null
		_warn_outside(map, dir)
	var paving_path: String = dir.path_join(config.paving_file)
	if config.paving_file != "" and ResourceLoader.exists(paving_path):
		var paving_img: Image = _read_rgba(paving_path)
		if paving_img == null:
			return null
		if paving_img.get_size() != Vector2i(map.width, map.height):
			push_error("%s: not one pixel per cell" % paving_path)
			return null
		map.set_paving(paving_img.get_data())
	var relief_path: String = dir.path_join(config.relief_file)
	if config.relief_file != "" and ResourceLoader.exists(relief_path):
		var relief_img: Image = _read_rgba(relief_path)
		if relief_img == null:
			return null
		if relief_img.get_size() != Vector2i(map.width, map.height):
			push_error("%s: not one pixel per cell" % relief_path)
			return null
		map.set_relief(relief_img.get_data())
	var cover_path: String = dir.path_join(config.cover_file)
	if config.cover_file != "" and FileAccess.file_exists(cover_path):
		var errors: PackedStringArray = PackedStringArray()
		map.cover_objects = CoverObject.parse_list(JSON.parse_string(FileAccess.get_file_as_string(cover_path)), errors)
		if not errors.is_empty():
			push_error("%s: %s" % [cover_path, "; ".join(errors)])
			return null
	for o: CoverObject in map.cover_objects:
		o.grow(config.size_scale)
	HqSite.spread(map)
	return map


## HQs, spawn zones and points of interest belong inside the playable area;
## a map that puts one outside still loads, with a warning.
static func _warn_outside(map: GameMap, dir: String) -> void:
	var groups: Array[CellGroup] = []
	groups.append_array(map.hqs)
	groups.append_array(map.pois)
	for g: CellGroup in [map.player_spawn, map.enemy_spawn]:
		if g != null:
			groups.append(g)
	for g: CellGroup in groups:
		for c: Vector2i in g.cells:
			if not map.is_playable(c):
				push_warning("%s: cell %s of a HQ, spawn zone or point is outside the playable area" % [dir, c])
				break


## Map PNGs are imported as lossless Image resources (see their .import
## files), so this works both in the editor and in an exported build.
static func _read_rgba(path: String) -> Image:
	var res: Image = load(path) as Image
	if res == null or res.is_empty():
		push_error("%s: cannot load image (is it imported as Image?)" % path)
		return null
	var img: Image = res.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	return img
