class_name Terrain3D
extends Node3D
## The ground of the 3D view: one MeshInstance3D per CHUNK × CHUNK cells,
## all sharing one ShaderMaterial (terrain_3d.gdshader). When the map
## changes while a match runs (sim.map_revision), only the chunks around the
## changed cells are rebuilt; the changed cells are found by comparing the
## map with a copy kept here, so the simulation needs no extra hooks.

const SHADER: Shader = preload("res://shaders/terrain_3d.gdshader")

var field: HeightField
## Chunk meshes, row-major (ViewMath3D.chunk_index).
var chunks: Array[MeshInstance3D] = []
## Chunks rebuilt by the last refresh (for tests and measurements).
var last_rebuilt: Array[Vector2i] = []

var _map: GameMap
var _mat: ShaderMaterial
var _cells_tex: ImageTexture
var _terrain_copy: PackedByteArray = PackedByteArray()
var _elevation_copy: PackedByteArray = PackedByteArray()
var _works_copy: PackedByteArray = PackedByteArray()


func build(map: GameMap, style: StylePack) -> void:
	_map = map
	field = HeightField.new(map)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	TerrainLayer.set_style_uniforms(_mat, style, TerrainLayer.ground_array(style))
	_mat.set_shader_parameter("map_size", Vector2(map.width, map.height))
	_mat.set_shader_parameter("level_h", ViewMath3D.LEVEL_H)
	_cells_tex = ImageTexture.create_from_image(TerrainLayer.cell_image(map))
	_mat.set_shader_parameter("cells", _cells_tex)
	_mat.set_shader_parameter("fog", _clear_fog(map))
	if map.play_area != null:
		_mat.set_shader_parameter("play_area", ImageTexture.create_from_image(play_area_image(map.play_area)))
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


## One luminance texel per mask pixel: 1 in play, 0 out.
static func play_area_image(area: PlayArea) -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(area.bits.size())
	for i: int in area.bits.size():
		data[i] = 255 if area.bits[i] == 1 else 0
	return Image.create_from_data(area.width, area.height, false, Image.FORMAT_L8, data)


## Fog of war to draw (FogLayer's texture: alpha = how dark per cell).
func set_fog(tex: Texture2D) -> void:
	_mat.set_shader_parameter("fog", tex)


## Supply range texture (one texel per cell, 1 = in supply) and how strongly
## to tint the ground with it (0 hides the overlay).
func set_supply(tex: Texture2D, strength: float) -> void:
	_mat.set_shader_parameter("supply", tex)
	_mat.set_shader_parameter("supply_overlay", strength)


## Map decals drawn over the ground (premultiplied alpha), or null for none.
func set_decals(tex: Texture2D) -> void:
	_mat.set_shader_parameter("decals", tex)
	_mat.set_shader_parameter("has_decals", tex != null)


## The map changed under us: rebuild what it touched. Returns the cells found
## changed.
func refresh() -> Array[Vector2i]:
	var changed: Array[Vector2i] = ViewMath3D.changed_cells(_terrain_copy, _map.terrain, _map.width)
	changed.append_array(ViewMath3D.changed_cells(_elevation_copy, _map.elevation, _map.width))
	# Works (trenches, wire) change only the mesh: no corner heights or ground
	# texture to redo, which keeps a dug cell to one chunk rebuild.
	var ground_changed: bool = not changed.is_empty()
	var works_changed: Array[Vector2i] = ViewMath3D.changed_cells(_works_copy, _map.works, _map.width)
	if ground_changed:
		changed.append_array(works_changed)
		last_rebuilt = ViewMath3D.dirty_chunks(changed, _map.width, _map.height)
	else:
		changed = works_changed
		last_rebuilt = _works_chunks(works_changed)
	if changed.is_empty():
		return changed
	if ground_changed:
		var lo: Vector2i = changed[0]
		var hi: Vector2i = changed[0]
		for c: Vector2i in changed:
			lo = lo.min(c)
			hi = hi.max(c)
		field.refresh(Rect2i(lo - Vector2i.ONE, hi - lo + Vector2i(3, 3)))
		_cells_tex.update(TerrainLayer.cell_image(_map))
	for k: Vector2i in last_rebuilt:
		_build_chunk(k)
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


static func _clear_fog(map: GameMap) -> ImageTexture:
	var img: Image = Image.create_empty(map.width, map.height, false, Image.FORMAT_LA8)
	return ImageTexture.create_from_image(img)
