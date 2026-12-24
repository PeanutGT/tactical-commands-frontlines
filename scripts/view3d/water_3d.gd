class_name Water3D
extends MeshInstance3D
## Rivers, ponds and fords of the 3D view: one flat face per cell the water can
## reach, a little below the banks (GroundMasks.WATER_DROP), with
## water_3d.gdshader. The shoreline is where the ground of Terrain3D rises
## through it. Water never changes during a match, so this is built once.

const SHADER: Shader = preload("res://shaders/water_3d.gdshader")
const RIPPLES: Texture2D = preload("res://art/ground/water.png")

var mat: ShaderMaterial = ShaderMaterial.new()


func _init() -> void:
	mat.shader = SHADER
	mat.set_shader_parameter("ripples", RIPPLES)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func build(field: HeightField, map: GameMap) -> void:
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(field.masks.water.size())
	for i: int in wet.size():
		wet[i] = 1 if map.terrain[i] in [Terrain.Type.WATER, Terrain.Type.BRIDGE, Terrain.Type.FORD] else 0
	for b: CellGroup in map.bridges:
		for c: Vector2i in b.cells:
			wet[map.index_of(c)] = 1
	mesh = _mesh(field)
	if mesh == null:
		return
	var flow: PackedVector2Array = WaterFlow.solve(wet, map.width, map.height)
	mat.set_shader_parameter("current", ImageTexture.create_from_image(WaterFlow.image(flow, field.masks.offshore(), map.width, map.height)))


static func _mesh(field: HeightField) -> ArrayMesh:
	var m: TerrainMesher = TerrainMesher.new()
	for i: int in field.masks.wet.size():
		if field.masks.wet[i] == 0:
			continue
		var c: Vector2i = Vector2i(i % field.width, i / field.width)
		var y: float = field.cell_height(c) - GroundMasks.WATER_DROP
		var p: Array[Vector3] = []
		for o: Vector2i in HeightField.CORNERS:
			p.append(Vector3(c.x + o.x, y, c.y + o.y))
		m._quad(p, TerrainMesher.Kind.GROUND)
		for k: int in 4:
			if not field.has(c + TerrainMesher.EDGE_STEP[k]) and field.masks.water[i] > 0.4:
				m._wall(p[k], p[(k + 1) % 4], y - GroundMasks.BED, y - GroundMasks.BED, TerrainMesher.EDGE_NORMAL[k], TerrainMesher.Kind.GROUND)
	if m.verts.is_empty():
		return null
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.arrays())
	return out
