class_name PointAreas3D
extends Node3D
## Edges of the points' capture areas on the ground of the 3D view: one band
## of ground per point at the real capture radius (CapturePoints.radius_cells),
## drawn by point_area.gdshader. Reads the simulation, changes nothing.
##
## - PointAreas3D (Node3D)
##   - Area_n (MeshInstance3D × points: point_area.gdshader, no shadow)

const SHADER: Shader = preload("res://shaders/point_area.gdshader")
## The band runs from this share of the radius to OUT cells past it.
const IN_SHARE: float = 0.3
const OUT: float = 1.5
const ROUND: int = 128
const DEEP: int = 14
## Above the ground, clear of its small bumps.
const LIFT: float = 0.07

var _field: HeightField
var _map: GameMap
var _radius: float = 0.0
var _areas: Array[MeshInstance3D] = []


func setup(map: GameMap, field: HeightField, radius_cells: float) -> void:
	for a: MeshInstance3D in _areas:
		a.queue_free()
	_areas.clear()
	_map = map
	_field = field
	_radius = radius_cells
	for i: int in map.pois.size():
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Area_%d" % i
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = SHADER
		mat.render_priority = 1
		mat.set_shader_parameter("radius", radius_cells)
		mat.set_shader_parameter("side_a", UiTheme.FRIEND)
		mat.set_shader_parameter("side_b", UiTheme.HOSTILE)
		mi.material_override = mat
		mi.mesh = _band(map.pois[i].center)
		add_child(mi)
		_areas.append(mi)


## Lays the bands again where the ground under them changed.
func refresh(changed: Array[Vector2i]) -> void:
	for i: int in _areas.size():
		var centre: Vector2 = _map.pois[i].center
		for c: Vector2i in changed:
			if Vector2(c).distance_to(centre) < _radius + OUT + 2.0:
				_areas[i].mesh = _band(centre)
				break


func show_state(i: int, s: PointState, look: int, camera: CameraRig3D) -> void:
	var mat: ShaderMaterial = _areas[i].material_override
	mat.set_shader_parameter("look", look)
	mat.set_shader_parameter("cells_per_px", 1.0 / camera.px_per_cell)
	mat.set_shader_parameter("up", ViewMath3D.screen_to_ground(Vector2.UP, camera.yaw))
	mat.set_shader_parameter("right", ViewMath3D.screen_to_ground(Vector2.RIGHT, camera.yaw))
	mat.set_shader_parameter("owner_color", PointState.color_of(s.owner))
	mat.set_shader_parameter("taker_color", PointState.color_of(s.taker))
	mat.set_shader_parameter("held", 1.0 if s.owner != PointState.NOBODY else 0.0)
	mat.set_shader_parameter("share", s.share)
	mat.set_shader_parameter("contested", 1.0 if s.contested else 0.0)


func _band(centre: Vector2) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var index: PackedInt32Array = PackedInt32Array()
	for r: int in DEEP + 1:
		var d: float = lerpf(_radius * IN_SHARE, _radius + OUT, float(r) / DEEP)
		for k: int in ROUND + 1:
			var p: Vector2 = Vector2.from_angle(TAU * k / ROUND) * d
			var g: Vector2 = centre + p
			verts.append(Vector3(g.x, _height(g) + LIFT, g.y))
			uvs.append(p)
			if r < DEEP and k < ROUND:
				var a: int = r * (ROUND + 1) + k
				var b: int = a + ROUND + 1
				index.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## The ground, the deck on a bridge, or the water where that is higher.
func _height(p: Vector2) -> float:
	var c: Vector2i = Vector2i(p).clamp(Vector2i.ZERO, Vector2i(_field.width - 1, _field.height - 1))
	return maxf(_field.stand_at(p), _field.cell_height(c) - GroundMasks.WATER_DROP)
