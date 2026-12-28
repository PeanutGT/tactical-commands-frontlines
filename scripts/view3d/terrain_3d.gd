class_name Terrain3D
extends Node3D
## The ground of the 3D view: one MeshInstance3D per CHUNK × CHUNK cells,
## all sharing one ShaderMaterial (terrain_3d.gdshader), with the rivers
## (Water3D) and bridges (Bridges3D) in it. When the map changes while a match
## runs (sim.map_revision), only chunks whose shape changed (heights, trenches)
## are rebuilt; the changed cells are found by comparing the map with a copy
## kept here, so the simulation needs no extra hooks.
##
## Nodes made here:
## - Terrain3D (Node3D)
##   - Chunk_x_y (MeshInstance3D × chunks: material_override = the ground's)
##   - Water (Water3D: transparent, casts no shadow)
##   - Bridges (Bridges3D)
##     - Bridge_n (MeshInstance3D: material_override = the ground's)
##   - Detail (GroundDetail3D: reeds, tufts, stones; no shadows)

const SHADER: Shader = preload("res://shaders/terrain_3d.gdshader")
## FastNoiseLite layers of the ground, drawn once at load, not per frame.
const NOISE_BROAD: NoiseTexture2D = preload("res://art/ground/noise_broad.tres")
const NOISE_GRAIN: NoiseTexture2D = preload("res://art/ground/noise_grain.tres")

var field: HeightField
## Chunk meshes, row-major (ViewMath3D.chunk_index).
var chunks: Array[MeshInstance3D] = []
## Chunks rebuilt by the last refresh (for tests and measurements).
var last_rebuilt: Array[Vector2i] = []

var _map: GameMap
var _mat: ShaderMaterial
var water: Water3D
var bridges: Bridges3D
var detail: GroundDetail3D
var _terrain_copy: PackedByteArray = PackedByteArray()
var _elevation_copy: PackedByteArray = PackedByteArray()
var _works_copy: PackedByteArray = PackedByteArray()


func build(map: GameMap, style: StylePack) -> void:
	_map = map
	field = HeightField.new(map)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("ground", TerrainLayer.texture_array(style.surface_textures))
	_mat.set_shader_parameter("level_h", ViewMath3D.LEVEL_H)
	_mat.set_shader_parameter("noise_broad", NOISE_BROAD)
	_mat.set_shader_parameter("noise_grain", NOISE_GRAIN)
	_mat.set_shader_parameter("field_turns", ImageTexture.create_from_image(field.masks.field_turns()))
	_mat.set_shader_parameter("field_patch", float(GroundMasks.FIELD_PATCH))
	if water == null:
		water = Water3D.new()
		water.name = "Water"
		add_child(water)
		bridges = Bridges3D.new()
		bridges.name = "Bridges"
		add_child(bridges)
		detail = GroundDetail3D.new()
		detail.name = "Detail"
		add_child(detail)
	water.build(field, map)
	bridges.build(field, map, _mat)
	detail.build(field, map)
	_set_both("map_size", Vector2(map.width, map.height))
	_set_both("cover_map", ImageTexture.create_from_image(field.masks.cover_image()))
	_set_both("use_map", ImageTexture.create_from_image(field.masks.use_image()))
	_mat.set_shader_parameter("road_map", ImageTexture.create_from_image(field.masks.road_image()))
	var camps: Vector4 = Vector4(-1000.0, -1000.0, -1000.0, -1000.0)
	for i: int in mini(map.hq_sites.size(), 2):
		camps[i * 2] = map.hq_sites[i].center.x
		camps[i * 2 + 1] = map.hq_sites[i].center.y
	_mat.set_shader_parameter("camps", camps)
	_mat.set_shader_parameter("road_reach", RoadLines.REACH)
	_mat.set_shader_parameter("road_half", Vector3(RoadLines.MAIN_WIDTH, RoadLines.LANE_WIDTH, RoadLines.STREET_WIDTH) * 0.5)
	_mat.set_shader_parameter("crop_map", ImageTexture.create_from_image(CropFields.new(TerrainLayer.ground_types(map), map.width, map.height).image()))
	_mat.set_shader_parameter("paving_map", ImageTexture.create_from_image(field.masks.paving_image()))
	_mat.set_shader_parameter("soil_map", ImageTexture.create_from_image(field.masks.soil_image()))
	if map.play_area != null:
		var area: Texture2D = ImageTexture.create_from_image(play_area_image(map.play_area))
		_set_both("play_area", area)
		detail.mat.set_shader_parameter("play_area", area)
		if not map.play_area.rock.is_empty():
			_mat.set_shader_parameter("rock_map", ImageTexture.create_from_image(rock_image(map.play_area)))
	for c: MeshInstance3D in chunks:
		c.queue_free()
	chunks.clear()
	var count: Vector2i = ViewMath3D.chunk_count(map.width, map.height)
	for cy: int in count.y:
		for cx: int in count.x:
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cy]
			mi.material_override = _mat
			add_child(mi)
			chunks.append(mi)
			_build_chunk(Vector2i(cx, cy))
	_keep_copy()


## Sets a parameter that ground and water share (surface.gdshaderinc).
func _set_both(param: StringName, value: Variant) -> void:
	_mat.set_shader_parameter(param, value)
	water.mat.set_shader_parameter(param, value)


## One luminance texel per mask pixel: 1 in play or on a mountain, 0 out.
static func play_area_image(area: PlayArea) -> Image:
	return _bits_image(area, area.bits, area.rock)


## The mountains of a mask that has some, 1 on them.
static func rock_image(area: PlayArea) -> Image:
	return _bits_image(area, area.rock, PackedByteArray())


## `on`, and `more` where it is not empty.
static func _bits_image(area: PlayArea, on: PackedByteArray, more: PackedByteArray) -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(area.bits.size())
	for i: int in area.bits.size():
		data[i] = 255 if on[i] == 1 or (not more.is_empty() and more[i] == 1) else 0
	return Image.create_from_data(area.width, area.height, false, Image.FORMAT_L8, data)


## Fog of war to draw (FogLayer's texture; null = none).
func set_fog(tex: Texture2D, style: StylePack) -> void:
	FogLayer.set_uniforms(_mat, tex, style)
	FogLayer.set_uniforms(water.mat, tex, style)
	FogLayer.set_uniforms(detail.mat, tex, style)


## Supply range texture (one texel per cell, 1 = in supply) and how strongly
## to tint the ground with it (0 hides the overlay).
func set_supply(tex: Texture2D, strength: float) -> void:
	_set_both("supply", tex)
	_set_both("supply_overlay", strength)


## Where the shown side may build (ZoneImage), to draw its border; null hides
## it.
func set_zone(tex: Texture2D) -> void:
	_set_both("zone", tex)
	_set_both("zone_shown", tex != null)


## Map decals drawn over the ground (premultiplied alpha), or null for none.
func set_decals(tex: Texture2D) -> void:
	_set_both("decals", tex)
	_set_both("has_decals", tex != null)


## Where on the ground they lie: cells to 0..1 across the picture.
func set_decal_window(uv: Transform2D) -> void:
	_set_both("decal_u", Vector3(uv.x.x, uv.y.x, uv.origin.x))
	_set_both("decal_v", Vector3(uv.x.y, uv.y.y, uv.origin.y))


## The map changed under us: redraw what it touched. Returns the cells found
## changed.
func refresh() -> Array[Vector2i]:
	var painted: Array[Vector2i] = ViewMath3D.changed_cells(_terrain_copy, _map.terrain, _map.width)
	var raised: Array[Vector2i] = ViewMath3D.changed_cells(_elevation_copy, _map.elevation, _map.width)
	var works_changed: Array[Vector2i] = ViewMath3D.changed_cells(_works_copy, _map.works, _map.width)
	if not raised.is_empty():
		var lo: Vector2i = raised[0]
		var hi: Vector2i = raised[0]
		for c: Vector2i in raised:
			lo = lo.min(c)
			hi = hi.max(c)
		field.refresh(Rect2i(lo - Vector2i.ONE, hi - lo + Vector2i(3, 3)))
	bridges.refresh()
	last_rebuilt = ViewMath3D.dirty_chunks(raised, _map.width, _map.height)
	for k: Vector2i in _works_chunks(works_changed):
		if not last_rebuilt.has(k):
			last_rebuilt.append(k)
	for k: Vector2i in last_rebuilt:
		_build_chunk(k)
	var changed: Array[Vector2i] = painted
	changed.append_array(raised)
	changed.append_array(works_changed)
	if not changed.is_empty():
		_keep_copy()
	return changed


## Chunks to rebuild for works-only changes: those of cells where a trench
## was dug or filled in, and
## of neighbouring trench cells whose groove now runs on (or stops) towards them.
func _works_chunks(cells: Array[Vector2i]) -> Array[Vector2i]:
	var count: Vector2i = ViewMath3D.chunk_count(_map.width, _map.height)
	var seen: Dictionary[int, Vector2i] = {}
	for c: Vector2i in cells:
		# Wire is drawn by Works3D, not the ground mesh.
		var i: int = _map.index_of(c)
		if _works_copy[i] != Works.Type.TRENCH and _map.works[i] != Works.Type.TRENCH:
			continue
		for d: Vector2i in [Vector2i.ZERO] + Pathfinder.DIRS:
			var n: Vector2i = c + d
			if d == Vector2i.ZERO or (field.has(n) and field.is_trench(n)):
				var k: Vector2i = ViewMath3D.chunk_of(n)
				seen[ViewMath3D.chunk_index(k, count)] = k
	var keys: Array[int] = seen.keys()
	keys.sort()
	var out: Array[Vector2i] = []
	for i: int in keys:
		out.append(seen[i])
	return out


func _build_chunk(k: Vector2i) -> void:
	var rect: Rect2i = ViewMath3D.chunk_rect(k, _map.width, _map.height)
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, TerrainMesher.build(field, rect))
	chunks[ViewMath3D.chunk_index(k, ViewMath3D.chunk_count(_map.width, _map.height))].mesh = mesh


func _keep_copy() -> void:
	_terrain_copy = _map.terrain.duplicate()
	_elevation_copy = _map.elevation.duplicate()
	_works_copy = _map.works.duplicate()

